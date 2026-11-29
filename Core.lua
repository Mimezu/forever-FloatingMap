-- FloatingMap: the M map as a clean floating card. Blizzard's own map frame, with all that
-- OpenMap, Questie and the rest draw on it, loses its border, title bar, nav bar, buttons and
-- quest list, and sits in a rounded rectangle with a soft shadow, in the flight line's manner
-- (GamepadCompanion/Passage.lua): a thin brass rim, dark inside, the zone's name above it as in
-- an old book, and under it, on hover or pad focus, two thin gold lines: opacity, and how much
-- of it stays while you move. Drag the name to move it, any edge or corner to size it. With the
-- pad: D-pad up picks a line, L1 / R1 move it.
--
-- Only the plain windowed map floats. L (the quest log beside it), full screen and
-- battlegrounds are Blizzard's map exactly as it was: everything changed for the card is put
-- back as it leaves (and every time the map closes), and the windows' own addons (Forever
-- Windows, OpenMap) lay it out again. They leave the card alone (FloatingMapAPI.OwnsWindow).
-- Other addons' buttons over the map (OpenMap's tabs, favourites, coordinates; Mastercraft's
-- Nodes button) are set aside while it's a card: only what they draw on the map stays.
-- M opens it floating: while on, the map is kept windowed with no log (the CVars miniWorldMap
-- and questLogOpen, set back when it's turned off).
-- In a fight the map holds a protected pin, so it isn't placed, sized or changed then: what
-- waited is done as the fight ends.
local ADDON, ns = ...
local P = ns.P

local API = {}
FloatingMapAPI = API
-- (other addons' controls to keep off the card: they add frames here, loaded before or after us)
_G.FloatingMapControls = _G.FloatingMapControls or {}

local MEDIA = "Interface\\AddOns\\FloatingMap\\Media\\"
local DISC, CORNER, SHADOW = MEDIA .. "disc", MEDIA .. "corner", MEDIA .. "shadow"
local TITLE_FONT = "Fonts\\MORPHEUS.TTF"
local BODY_FONT = "Fonts\\FRIZQT__.TTF"
-- (Passage.lua's colours)
local PARCHMENT = { 0.93, 0.86, 0.68 }
local MIST = { 0.66, 0.74, 0.72 }
local WISE = { 0.96, 0.80, 0.42 }
local BRASS = { 0.62, 0.50, 0.30 }
local DARK = { 0.04, 0.08, 0.11 }

local PAD, TOP, BARS = P.PAD, P.TOP, P.BARS
local R = 12          -- the box's corner radius
local RIM = 1.5       -- the brass rim
local INSET = 5       -- the map inside the box (its corners must sit inside the rounding: >= 0.3 R)
local SHADOW_OUT, SHADOW_DOWN, SHADOW_A = 14, 3, 0.55
local LABEL_W, LINE_W = 56, 150
local STEP = 0.05     -- a wheel notch, an L1 / R1 press

local db
local map, sc                 -- WorldMapFrame, its ScrollContainer
local card, top, box          -- under the map (shadow, rim), over it (corners, name, lines), the box
local vault                   -- a hidden frame: other addons' controls wait in it while it's a card
local active = false          -- floating now
local placing = false         -- placing it ourselves (our own hooks keep still)
local pending = false         -- something waited out a fight
local settingAlpha = false
local alpha = 1               -- the map's alpha now (ours, while floating)
local barsAlpha = 0
local was                     -- the map as it was before it floated: given back exactly
local hid = {}                -- Blizzard's frames we hid (to show again)
local footerAlpha             -- Blizzard's pad footer: faded, never hidden (its bindings stay)
local aside = {}              -- controls set aside: frame -> { parent, level }
local dragging                -- the line being dragged
local moving, sizing = false, false   -- the card being dragged or sized
local lines = {}
local chosen = 1              -- the line the pad moves
local catcher                 -- takes the pad's buttons while the card has pad focus

local function Fighting() return InCombatLockdown and InCombatLockdown() end
local function Locked() return Fighting() and map and map:IsProtected() end

local function InPvP()
    if not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return inside and (kind == "pvp" or kind == "arena") or false
end
local function Maximized() return map and map.IsMaximized and map:IsMaximized() end
local function LogShown() return map and map.QuestLog and map.QuestLog:IsShown() end

-- A card now, or will be as it opens: OpenMap and Forever Windows read this and leave the
-- window alone
function API.OwnsWindow()
    return (db and db.on and map and not Maximized() and not LogShown() and not InPvP()) and true or false
end
function API.IsActive() return active end

---------------------------------------------------------------------------
-- Drawing bits
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Drawing bits
---------------------------------------------------------------------------
local function Tex(parent, layer, sub, file, c, a)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    if file then
        t:SetTexture(file)
        t:SetVertexColor(c[1], c[2], c[3], a or 1)
    else
        t:SetColorTexture(c[1], c[2], c[3], a or 1)
    end
    return t
end

local QUARTERS = {
    TOPLEFT = { 0, 0.5, 0, 0.5 }, TOPRIGHT = { 0.5, 1, 0, 0.5 },
    BOTTOMLEFT = { 0, 0.5, 0.5, 1 }, BOTTOMRIGHT = { 0.5, 1, 0.5, 1 },
}
local SIGN = { TOPLEFT = { 1, -1 }, TOPRIGHT = { -1, -1 }, BOTTOMLEFT = { 1, 1 }, BOTTOMRIGHT = { -1, 1 } }

-- A filled rounded rectangle over rel, inset by d, radius r: four quarter discs and three bands
-- (none overlapping, so a see-through colour stays even)
local function RoundRect(parent, rel, layer, sub, d, r, c, a)
    for corner, tc in pairs(QUARTERS) do
        local t = Tex(parent, layer, sub, DISC, c, a)
        t:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        t:SetSize(r, r)
        t:SetPoint(corner, rel, corner, SIGN[corner][1] * d, SIGN[corner][2] * d)
    end
    local mid = Tex(parent, layer, sub, nil, c, a)
    mid:SetPoint("TOPLEFT", rel, "TOPLEFT", d, -d - r)
    mid:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", -d, d + r)
    local up = Tex(parent, layer, sub, nil, c, a)
    up:SetPoint("TOPLEFT", rel, "TOPLEFT", d + r, -d)
    up:SetPoint("BOTTOMRIGHT", rel, "TOPRIGHT", -d - r, -d - r)
    local down = Tex(parent, layer, sub, nil, c, a)
    down:SetPoint("TOPLEFT", rel, "BOTTOMLEFT", d + r, d + r)
    down:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", -d - r, d)
end

-- The soft shadow under the box: a blurred disc cut in nine
local function Shadow(parent, rel)
    local k = SHADOW_OUT * 2
    local function Piece(l, r, t, b)
        local x = Tex(parent, "BACKGROUND", -8, SHADOW, { 0, 0, 0 }, SHADOW_A)
        x:SetTexCoord(l, r, t, b)
        return x
    end
    local o, dn = SHADOW_OUT, SHADOW_DOWN
    local tl = Piece(0, 0.5, 0, 0.5); tl:SetSize(k, k); tl:SetPoint("TOPLEFT", rel, "TOPLEFT", -o, o - dn)
    local tr = Piece(0.5, 1, 0, 0.5); tr:SetSize(k, k); tr:SetPoint("TOPRIGHT", rel, "TOPRIGHT", o, o - dn)
    local bl = Piece(0, 0.5, 0.5, 1); bl:SetSize(k, k); bl:SetPoint("BOTTOMLEFT", rel, "BOTTOMLEFT", -o, -o - dn)
    local br = Piece(0.5, 1, 0.5, 1); br:SetSize(k, k); br:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", o, -o - dn)
    local t = Piece(0.49, 0.51, 0, 0.5); t:SetPoint("TOPLEFT", tl, "TOPRIGHT"); t:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    local b = Piece(0.49, 0.51, 0.5, 1); b:SetPoint("TOPLEFT", bl, "TOPRIGHT"); b:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    local l = Piece(0, 0.5, 0.49, 0.51); l:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); l:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    local r = Piece(0.5, 1, 0.49, 0.51); r:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); r:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    local m = Piece(0.49, 0.51, 0.49, 0.51); m:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT"); m:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
end

local function Ink(fs, font, size, c)
    fs:SetFont(font, size, "")
    fs:SetShadowColor(0, 0, 0, 0.9)
    fs:SetShadowOffset(1, -1)
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
end

---------------------------------------------------------------------------
-- The lines under the map: opacity, and the share kept while moving
---------------------------------------------------------------------------
local padOn = false           -- the card has pad focus (the lines say which one the pad moves)

-- a pad button's name as the game shows it, else ours
local function Key(key, fallback)
    local ok, text = pcall(GetBindingText, key)
    if ok and type(text) == "string" and text ~= "" and text ~= key then return text end
    return fallback
end

local function DrawLine(row)
    local v = db[row.key]
    local f = P.Frac(v, row.lo, row.hi)
    row.flown:SetWidth(math.max(1, LINE_W * f))
    row.bead:ClearAllPoints()
    row.bead:SetPoint("CENTER", row, "LEFT", LABEL_W + LINE_W * f, 0)
    row.value:SetText(P.Percent(v))
    local lit = padOn and row.index == chosen
    local c = lit and WISE or MIST
    row.label:SetTextColor(c[1], c[2], c[3])
    row.hint:SetText(padOn and (lit and (Key("PADLSHOULDER", "L1") .. "  " .. Key("PADRSHOULDER", "R1"))
        or Key("PADDUP", "Up")) or "")
end
local function DrawLines() for _, row in ipairs(lines) do DrawLine(row) end end

local function SetValue(row, v)
    db[row.key] = P.Clamp(v, row.lo, row.hi)
    DrawLine(row)
end

local function Line(key, label, range, y)
    local row = CreateFrame("Frame", nil, top)
    row:SetSize(LABEL_W + LINE_W + 44, 16)
    row:SetPoint("TOPLEFT", box, "BOTTOMLEFT", R - 2, y)
    row.key, row.lo, row.hi = key, range[1], range[2]
    row.label = row:CreateFontString(nil, "OVERLAY")
    Ink(row.label, BODY_FONT, 10, MIST)
    row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.label:SetText(label)
    row.way = Tex(row, "ARTWORK", 0, nil, MIST, 0.30)
    row.way:SetSize(LINE_W, 1)
    row.way:SetPoint("LEFT", row, "LEFT", LABEL_W, 0)
    row.flown = Tex(row, "ARTWORK", 1, nil, WISE, 0.80)
    row.flown:SetSize(1, 2)
    row.flown:SetPoint("LEFT", row, "LEFT", LABEL_W, 0)
    -- the ends: small rings, as a flight's stops
    for i, at in ipairs({ 0, 1 }) do
        local ring = Tex(row, "ARTWORK", 2, DISC, MIST, 0.9)
        ring:SetSize(i == 2 and 8 or 6, i == 2 and 8 or 6)
        ring:SetPoint("CENTER", row, "LEFT", LABEL_W + LINE_W * at, 0)
        local hole = Tex(row, "ARTWORK", 3, DISC, DARK, 1)
        hole:SetSize(i == 2 and 4 or 3, i == 2 and 4 or 3)
        hole:SetPoint("CENTER", ring, "CENTER")
    end
    row.glow = Tex(row, "ARTWORK", 5, DISC, WISE, 0.35)
    row.glow:SetBlendMode("ADD")
    row.bead = Tex(row, "ARTWORK", 7, DISC, WISE, 1)
    row.bead:SetSize(6, 6)
    row.glow:SetPoint("CENTER", row.bead, "CENTER")
    row.value = row:CreateFontString(nil, "OVERLAY")
    Ink(row.value, TITLE_FONT, 12, PARCHMENT)
    row.value:SetPoint("LEFT", row, "LEFT", LABEL_W + LINE_W + 10, 0)
    row.hint = row:CreateFontString(nil, "OVERLAY")
    Ink(row.hint, BODY_FONT, 10, MIST)
    row.hint:SetPoint("LEFT", row.value, "RIGHT", 12, 0)
    row:EnableMouse(true)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then dragging = self end
    end)
    row:SetScript("OnMouseUp", function() dragging = nil end)
    row:SetScript("OnHide", function(self) if dragging == self then dragging = nil end end)
    row:SetScript("OnMouseWheel", function(self, delta) SetValue(self, db[self.key] + delta * STEP) end)
    lines[#lines + 1] = row
    row.index = #lines
    DrawLine(row)
    return row
end

local function DragLine(row)
    local x = GetCursorPosition() / row:GetEffectiveScale() - (row:GetLeft() or 0) - LABEL_W
    SetValue(row, P.ValueAt(x, LINE_W, row.lo, row.hi))
end

---------------------------------------------------------------------------
-- The pad: D-pad up picks a line, L1 / R1 move it. Only while the card has the pad's focus,
-- out of a fight; every other press passes on to the game (as MimezuPad's catcher)
---------------------------------------------------------------------------
local catching = false
local function Catch(on, force)
    if not catcher or on == catching then return end
    if Fighting() and not force then return end
    catching = on
    if on then catcher:SetPropagateKeyboardInput(true) end
    catcher:EnableGamePadButton(on)
end

-- (this press stops here; from the next frame on, presses pass again)
local function StopPress()
    catcher:SetPropagateKeyboardInput(false)
    C_Timer.After(0, function() if not Fighting() and catcher then catcher:SetPropagateKeyboardInput(true) end end)
end

local function PadPress(button)
    if not (active and padOn) or Fighting() then return end
    if button == "PADDUP" then
        chosen = chosen % #lines + 1
        DrawLines()
        StopPress()
    elseif button == "PADLSHOULDER" or button == "PADRSHOULDER" then
        local row = lines[chosen]
        SetValue(row, db[row.key] + (button == "PADRSHOULDER" and STEP or -STEP))
        StopPress()
    end
end
ns.PadPress = PadPress   -- (tests)

---------------------------------------------------------------------------
-- Moving and sizing
---------------------------------------------------------------------------
local function Refit()
    if sc and sc.OnCanvasSizeChanged then sc:OnCanvasSizeChanged() end
end

local function Save()
    local point, _, relPoint, x, y = map:GetPoint(1)
    if point then db.place = { point, relPoint, x, y } end
    local w, h = P.BoxSize(map:GetWidth(), map:GetHeight())
    db.w, db.h = math.floor(w + 0.5), math.floor(h + 0.5)
end

local function Clamp()
    local w, h = map:GetSize()
    local side = math.max(0, w - 140)
    map:SetClampRectInsets(side, -side, 0, math.max(0, h - TOP - 60))
end

-- the card where and as big as it's kept
local function Place()
    if not active or Locked() then return end
    placing = true
    local cw, ch = P.CardSize(db.w, db.h)
    local sized = false
    if math.abs(map:GetWidth() - cw) > 0.5 or math.abs(map:GetHeight() - ch) > 0.5 then
        map:SetSize(cw, ch)
        sized = true
    end
    if math.abs((map:GetScale() or 1) - 1) > 0.001 then map:SetScale(1) end
    local p = db.place or { "CENTER", "CENTER", 0, 40 }
    local point, rel, relPoint, x, y = map:GetPoint(1)
    if map:GetNumPoints() ~= 1 or point ~= p[1] or rel ~= UIParent or relPoint ~= p[2]
        or math.abs((x or 0) - p[3]) > 0.5 or math.abs((y or 0) - p[4]) > 0.5 then
        map:ClearAllPoints()
        map:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
    Clamp()
    placing = false
    if sized then Refit() end
end

local function StartMove()
    if not active or Locked() then return end
    map:SetMovable(true)
    map:StartMoving()
    moving = true
end

local function StopMove()
    if not moving then return end
    moving = false
    map:StopMovingOrSizing()
    map:SetUserPlaced(false)          -- (ours to remember, not the layout cache's)
    Save()
end

local function SetBounds()
    local cw, ch = P.CardSize(P.MIN_W, P.MIN_H)
    local mw, mh = UIParent:GetWidth() + 2 * PAD, UIParent:GetHeight() + TOP + BARS
    if map.SetResizeBounds then map:SetResizeBounds(cw, ch, mw, mh)
    elseif map.SetMinResize then map:SetMinResize(cw, ch) map:SetMaxResize(mw, mh) end
end

local function StartSize(point)
    if not active or Locked() then return end
    map:SetResizable(true)
    SetBounds()
    map:StartSizing(point)
    sizing = true
end

local function StopSize()
    if not sizing then return end
    sizing = false
    map:StopMovingOrSizing()
    map:SetUserPlaced(false)
    Save()
    Refit()
end

local function Cursor(on)
    if on then pcall(SetCursor, "UI_RESIZE_CURSOR") else pcall(ResetCursor) end
end

-- the edges and corners that size the card: a thin catch along each, mostly outside the box
local GRIPS = {
    { "BOTTOMRIGHT", 18, 18 }, { "BOTTOMLEFT", 18, 18 }, { "TOPRIGHT", 18, 18 }, { "TOPLEFT", 18, 18 },
    { "RIGHT", 8, 0 }, { "LEFT", 8, 0 }, { "BOTTOM", 0, 8 },
}
local function Grips()
    for _, g in ipairs(GRIPS) do
        local point, w, h = g[1], g[2], g[3]
        local f = CreateFrame("Frame", nil, top)
        f:SetFrameLevel(top:GetFrameLevel() + 2)
        local sx = point:find("LEFT") and -1 or point:find("RIGHT") and 1 or 0
        local sy = point:find("TOP") and 1 or point:find("BOTTOM") and -1 or 0
        if w > 0 and h > 0 then
            f:SetSize(w, h)
            f:SetPoint("CENTER", box, point, sx * 4, sy * 4)
        elseif w > 0 then      -- a side
            f:SetWidth(w)
            f:SetPoint("TOP", box, "TOP" .. point, sx * 3, -R)
            f:SetPoint("BOTTOM", box, "BOTTOM" .. point, sx * 3, R)
        else                   -- the bottom
            f:SetHeight(h)
            f:SetPoint("LEFT", box, "BOTTOMLEFT", R, sy * 3)
            f:SetPoint("RIGHT", box, "BOTTOMRIGHT", -R, sy * 3)
        end
        f:EnableMouse(true)
        f:SetScript("OnEnter", function() Cursor(true) end)
        f:SetScript("OnLeave", function() if not sizing then Cursor(false) end end)
        f:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then StartSize(point) end end)
        f:SetScript("OnMouseUp", function() StopSize() Cursor(false) end)
        f:SetScript("OnHide", function() StopSize() end)
    end
end

---------------------------------------------------------------------------
-- The card
---------------------------------------------------------------------------
local function UpdateTitle()
    if not top then return end
    local id = map.GetMapID and map:GetMapID()
    local info = id and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
    top.title:SetText(info and info.name or "")
end

local function SetMapAlpha(a)
    settingAlpha = true
    map:SetAlpha(a)
    settingAlpha = false
end

local function IsMoving()
    if IsPlayerMoving then return IsPlayerMoving() end
    return GetUnitSpeed and (GetUnitSpeed("player") or 0) > 0
end

local function PadFocus()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
        and map.IsMapFocused and map:IsMapFocused() and true or false
end

local clock = 0
local function Tick(_, dt)
    if not active then return end
    clock = clock + dt
    if dragging then
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then dragging = nil
        else DragLine(dragging) end
    end
    local pad = PadFocus()
    if pad ~= padOn then padOn = pad DrawLines() end
    Catch(pad and not Fighting())
    local hovered = map:IsMouseOver() or dragging ~= nil
    alpha = P.Step(alpha, P.Target(db.opacity, db.moving, IsMoving(), hovered or pad), dt, 5)
    SetMapAlpha(alpha)
    local show = hovered or pad or sizing or moving
    barsAlpha = P.Step(barsAlpha, show and 1 or 0, dt, show and 10 or 4)
    local breath = 0.5 + 0.5 * math.sin(clock * 2.6)
    for _, row in ipairs(lines) do
        row:SetAlpha(barsAlpha)
        row.glow:SetSize(12 + 5 * breath, 12 + 5 * breath)
        row.glow:SetAlpha(0.20 + 0.25 * breath)
    end
end

local function Build()
    sc = map.ScrollContainer
    local level = sc:GetFrameLevel()
    vault = CreateFrame("Frame", nil, map)
    vault:Hide()
    -- under the map: the shadow, the brass rim, the dark box
    card = CreateFrame("Frame", nil, map)
    card:SetAllPoints(map)
    card:SetFrameLevel(math.max(0, level - 1))
    box = CreateFrame("Frame", nil, card)
    box:SetPoint("TOPLEFT", map, "TOPLEFT", PAD, -TOP)
    box:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", -PAD, PAD + BARS)
    Shadow(card, box)
    RoundRect(card, box, "BACKGROUND", 0, 0, R, BRASS, 0.95)
    RoundRect(card, box, "BACKGROUND", 1, RIM, R - RIM, DARK, 1)
    card:Hide()
    -- over the map: its corners rounded, the name, the lines, the grips
    top = CreateFrame("Frame", nil, map)
    top:SetAllPoints(map)
    top:SetFrameLevel(math.min(level + 9600, 9900))
    local r = R - INSET
    for corner, s in pairs(SIGN) do
        local t = Tex(top, "OVERLAY", 7, CORNER, DARK, 1)
        local l, rr, tt, b = 0, 1, 0, 1
        if s[1] < 0 then l, rr = 1, 0 end
        if s[2] > 0 then tt, b = 1, 0 end
        t:SetTexCoord(l, rr, tt, b)
        t:SetSize(r, r)
        t:SetPoint(corner, box, corner, s[1] * INSET, s[2] * INSET)
    end
    top.title = top:CreateFontString(nil, "OVERLAY")
    Ink(top.title, TITLE_FONT, 18, PARCHMENT)
    top.title:SetPoint("BOTTOMLEFT", box, "TOPLEFT", R - 2, 7)
    top.title:SetPoint("RIGHT", box, "TOPRIGHT", -R, 0)
    -- the name's band moves the card
    local handle = CreateFrame("Frame", nil, top)
    handle:SetPoint("TOPLEFT", map, "TOPLEFT", PAD, 0)
    handle:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -R, 2)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", StartMove)
    handle:SetScript("OnDragStop", StopMove)
    handle:SetScript("OnHide", StopMove)
    Line("opacity", "Opacity", P.OPACITY, -6)
    Line("moving", "Moving", P.MOVING, -22)
    for _, row in ipairs(lines) do row:SetAlpha(0) end
    Grips()
    catcher = CreateFrame("Frame", nil, top)
    catcher:SetAllPoints(top)
    catcher:EnableMouse(false)
    catcher:SetScript("OnGamePadButtonDown", function(_, button) PadPress(button) end)
    top:SetScript("OnUpdate", Tick)
    top:Hide()
end

---------------------------------------------------------------------------
-- Blizzard's frames: hidden while it's a card (kept hidden if anything shows them), shown again
-- as it stops. The pad's footer is only faded: hiding it would drop the map's pad bindings
---------------------------------------------------------------------------
local hooked = {}
local function ChromeList()
    local list = { map.BorderFrame, map.BorderFrame and map.BorderFrame.Bg, map.NavBar, map.SidePanelToggle }
    for _, f in ipairs(map.overlayFrames or {}) do list[#list + 1] = f end
    return list
end

local function HideChrome()
    for _, f in ipairs(ChromeList()) do
        if type(f) == "table" and type(f.Hide) == "function" then
            if not hooked[f] and type(f.HookScript) == "function" then
                hooked[f] = true
                f:HookScript("OnShow", function(self)
                    if active then hid[self] = true self:Hide() end
                end)
            end
            if f:IsShown() then hid[f] = true f:Hide() end
        end
    end
    local footer = map.worldMapFooter
    if type(footer) == "table" and type(footer.SetAlpha) == "function" then
        footerAlpha = footer:GetAlpha()
        footer:SetAlpha(0)
    end
end

local function ShowChrome()
    -- (each on its own: one that fails must not keep the rest hidden)
    for f in pairs(hid) do pcall(f.Show, f) end
    wipe(hid)
    local footer = map.worldMapFooter
    if footerAlpha and type(footer) == "table" then pcall(footer.SetAlpha, footer, footerAlpha) end
    footerAlpha = nil
    if map.RefreshOverlayFrames then pcall(map.RefreshOverlayFrames, map) end
end

---------------------------------------------------------------------------
-- Other addons' controls over the map: set aside in the vault while it's a card, given back
-- to their own parents as it stops (their own shown / hidden choice untouched)
---------------------------------------------------------------------------
local function Controls()
    local list = {}
    for _, f in ipairs(_G.FloatingMapControls) do list[#list + 1] = f end
    -- Mastercraft's Nodes button (its buttons' labels shrink to fit them: label.mcFitTo)
    for _, parent in ipairs({ sc, map }) do
        for _, f in ipairs({ parent:GetChildren() }) do
            if type(f.label) == "table" and f.label.mcFitTo == f then list[#list + 1] = f end
        end
    end
    return list
end

local function SetAside()
    for _, f in ipairs(Controls()) do
        if type(f) == "table" and type(f.SetParent) == "function" and not aside[f]
            and (not f.IsProtected or not f:IsProtected()) then
            aside[f] = { parent = f:GetParent(), level = f:GetFrameLevel() }
            f:SetParent(vault)
        end
    end
end

local function GiveBack()
    for f, rec in pairs(aside) do
        pcall(f.SetParent, f, rec.parent)
        pcall(f.SetFrameLevel, f, rec.level)
    end
    wipe(aside)
end

---------------------------------------------------------------------------
-- A card, and back: everything changed is given back exactly
---------------------------------------------------------------------------
local function Snapshot()
    was = { points = {}, sc = {}, w = map:GetWidth(), h = map:GetHeight(), scale = map:GetScale(),
        clamped = map:IsClampedToScreen(), insets = { map:GetClampRectInsets() },
        movable = map:IsMovable(), resizable = map:IsResizable() }
    for i = 1, map:GetNumPoints() do was.points[i] = { map:GetPoint(i) } end
    for i = 1, sc:GetNumPoints() do was.sc[i] = { sc:GetPoint(i) } end
end

local function Activate()
    if Locked() then pending = true return end
    if not active then
        if not card then Build() end
        Snapshot()
        active = true
        HideChrome()
        SetAside()
        placing = true
        sc:ClearAllPoints()
        sc:SetPoint("TOPLEFT", map, "TOPLEFT", PAD + INSET, -(TOP + INSET))
        sc:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", -(PAD + INSET), PAD + BARS + INSET)
        map:SetClampedToScreen(true)
        placing = false
        alpha = db.opacity
        card:Show()
        top:Show()
        UpdateTitle()
        DrawLines()
    end
    Place()
    Refit()
end

local function Deactivate()
    if not active then return end
    if Locked() then pending = true return end
    active = false
    dragging = nil
    StopMove()
    StopSize()
    Catch(false, true)
    padOn = false
    card:Hide()
    top:Hide()
    placing = true
    local ok, err = pcall(function()
        sc:ClearAllPoints()
        for _, p in ipairs(was.sc) do sc:SetPoint(unpack(p)) end
        map:SetClampRectInsets(unpack(was.insets))
        map:SetClampedToScreen(was.clamped and true or false)
        map:SetMovable(was.movable and true or false)
        map:SetResizable(was.resizable and true or false)
        if math.abs((map:GetScale() or 1) - (was.scale or 1)) > 0.001 then map:SetScale(was.scale or 1) end
        -- (its size before; wider by the log if the log came: Blizzard widened it as it opened)
        if not Maximized() then
            map:SetSize(was.w + (LogShown() and (map.questLogWidth or 0) or 0), was.h)
        end
        if #was.points > 0 then
            map:ClearAllPoints()
            for _, p in ipairs(was.points) do map:SetPoint(unpack(p)) end
        end
    end)
    placing = false
    ShowChrome()
    GiveBack()
    SetMapAlpha(1)
    pcall(Refit)
    if not ok and geterrorhandler then geterrorhandler()(err) end
end

local function Refresh()
    if not map then return end
    if map:IsShown() and API.OwnsWindow() then Activate() else Deactivate() end
end

-- M opens it floating: the map windowed, no log (Blizzard reads these as it opens)
local function KeepCVars()
    if not db.on then return end
    if GetCVar("miniWorldMap") ~= "1" then SetCVar("miniWorldMap", "1") end
    if GetCVar("questLogOpen") ~= "0" then SetCVar("questLogOpen", "0") end
end

local function Hook()
    map:HookScript("OnShow", Refresh)
    map:HookScript("OnHide", function()
        Refresh()             -- (closed: back to Blizzard's map, as it was)
        KeepCVars()
    end)
    if map.QuestLog then
        map.QuestLog:HookScript("OnShow", Refresh)
        map.QuestLog:HookScript("OnHide", Refresh)
    end
    if map.Maximize then hooksecurefunc(map, "Maximize", Refresh) end
    if map.Minimize then hooksecurefunc(map, "Minimize", Refresh) end
    -- Blizzard's layout, or anything else, placing or sizing the card: put back
    local function Hold()
        if active and not placing and not moving and not sizing and map:IsShown() then Place() end
    end
    hooksecurefunc("ShowUIPanel", function(frame) if frame == map then Refresh() end end)
    hooksecurefunc("UpdateUIPanelPositions", function() if map:IsShown() then Hold() end end)
    for _, m in ipairs({ "SetSize", "SetWidth", "SetHeight", "SetScale", "SetPoint" }) do
        if map[m] then hooksecurefunc(map, m, Hold) end
    end
    hooksecurefunc(map, "SetAlpha", function()
        if active and not settingAlpha then SetMapAlpha(alpha) end
    end)
    if map.OnMapChanged then hooksecurefunc(map, "OnMapChanged", function() if active then UpdateTitle() end end) end
end

---------------------------------------------------------------------------
-- On and off
---------------------------------------------------------------------------
function API.SetOn(on)
    on = on and true or false
    if db.on == on then return end
    if on then
        db.cvars = { miniWorldMap = GetCVar("miniWorldMap"), questLogOpen = GetCVar("questLogOpen") }
        db.on = true
        KeepCVars()
    else
        db.on = false
        if type(db.cvars) == "table" then
            for k, v in pairs(db.cvars) do if v then SetCVar(k, v) end end
        end
        db.cvars = nil
    end
    -- the open map shown again, as the game opens it
    if map and map:IsShown() then
        if Fighting() then pending = true
        else
            HideUIPanel(map)
            if ToggleWorldMap then ToggleWorldMap() else ShowUIPanel(map) end
        end
    end
    print(("|cfff5cc6bFloating Map|r %s"):format(on and "on" or "off"))
end

function FloatingMap_Toggle() API.SetOn(not db.on) end

BINDING_HEADER_FLOATINGMAP = "Floating Map"
_G["BINDING_NAME_FLOATINGMAP_TOGGLE"] = "Floating map"

SLASH_FLOATINGMAP1 = "/fmap"
SLASH_FLOATINGMAP2 = "/floatingmap"
SlashCmdList.FLOATINGMAP = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "reset" then
        db.w, db.h, db.place = P.DEFAULTS.w, P.DEFAULTS.h, false
        db.opacity, db.moving = P.DEFAULTS.opacity, P.DEFAULTS.moving
        if top then DrawLines() end
        if active then Place() Refit() end
        print("|cfff5cc6bFloating Map|r reset")
    elseif msg == "on" then API.SetOn(true)
    elseif msg == "off" then API.SetOn(false)
    else FloatingMap_Toggle() end
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
local function Setup()
    if map or not WorldMapFrame or not WorldMapFrame.ScrollContainer then return end
    map = WorldMapFrame
    sc = map.ScrollContainer
    Hook()
    -- (the game's own choice before floating, to give back when it's turned off)
    if db.on and type(db.cvars) ~= "table" then
        db.cvars = { miniWorldMap = GetCVar("miniWorldMap"), questLogOpen = GetCVar("questLogOpen") }
    end
    KeepCVars()
    Refresh()
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name == ADDON then
            FloatingMapDB = P.Fill(FloatingMapDB)
            db = FloatingMapDB
        end
        if db and (name == ADDON or name == "Blizzard_WorldMap") then Setup() end
    elseif event == "PLAYER_LOGIN" then
        Setup()
    elseif event == "PLAYER_REGEN_DISABLED" then
        Catch(false, true)    -- (still out of lockdown here: the last moment to let go of the pad)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then
            pending = false
            if map and not map:IsShown() then KeepCVars() end
            Refresh()
        end
    elseif map and not Fighting() then
        Refresh()          -- (into or out of a battleground)
    end
end)
