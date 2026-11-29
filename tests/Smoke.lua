-- lua5.1 tests/Smoke.lua (from the addon's folder): Core.lua run against a mock world map, start to
-- finish: a card on open, the map with quests exactly as it was, other addons' buttons set aside
-- and given back, the lines by mouse and pad, on and off
local frames = {}
local Frame = {}
local function New(kind, name, parent)
    local f = setmetatable({ kind = kind, name = name, parent = parent, shown = true, scripts = {}, hooks = {},
        w = 100, h = 100, points = {}, alpha = 1, level = parent and (parent.level or 0) + 1 or 1, scale = 1,
        children = {}, insets = { 0, 0, 0, 0 }, padButtons = false, propagate = false, clamped = false,
        movable = false, resizable = false }, Frame)
    if parent and parent.children then table.insert(parent.children, f) end
    frames[#frames + 1] = f
    return f
end
Frame.__index = function(t, k)
    local m = rawget(Frame, k)
    if m then return m end
    return function() end      -- every other method: nothing
end
local function Visible(f) while f do if not f.shown then return false end f = f.parent end return true end
function Frame:Show() if not self.shown then self.shown = true self:Fire("OnShow") end end
function Frame:Hide() if self.shown then self.shown = false self:Fire("OnHide") end end
function Frame:SetShown(on) if on then self:Show() else self:Hide() end end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() return Visible(self) end
function Frame:SetScript(n, fn) self.scripts[n] = fn end
function Frame:GetScript(n) return self.scripts[n] end
function Frame:HookScript(n, fn) self.hooks[n] = self.hooks[n] or {} table.insert(self.hooks[n], fn) end
function Frame:Fire(n, ...)
    if self.scripts[n] then self.scripts[n](self, ...) end
    for _, fn in ipairs(self.hooks[n] or {}) do fn(self, ...) end
end
function Frame:CreateTexture() return New("Texture", nil, self) end
function Frame:CreateFontString() local fs = New("FontString", nil, self) fs.SetText = function(s, t) s.text = t end return fs end
function Frame:SetSize(w, h) self.w, self.h = w, h end
function Frame:SetWidth(w) self.w = w end
function Frame:SetHeight(h) self.h = h end
function Frame:GetWidth() return self.w end
function Frame:GetHeight() return self.h end
function Frame:GetSize() return self.w, self.h end
function Frame:SetPoint(...) table.insert(self.points, { ... }) end
function Frame:ClearAllPoints() self.points = {} end
function Frame:GetNumPoints() return #self.points end
function Frame:GetPoint(i) local p = self.points[i or 1] if p then return unpack(p) end end
function Frame:SetAlpha(a) self.alpha = a end
function Frame:GetAlpha() return self.alpha end
function Frame:GetFrameLevel() return self.level end
function Frame:SetFrameLevel(l) self.level = l end
function Frame:GetScale() return self.scale end
function Frame:SetScale(s) self.scale = s end
function Frame:GetEffectiveScale() return 1 end
function Frame:GetLeft() return 100 end
function Frame:IsMouseOver() return MOUSE_OVER end
function Frame:IsProtected() return false end
function Frame:IsClampedToScreen() return self.clamped or false end
function Frame:SetClampedToScreen(on) self.clamped = on end
function Frame:GetClampRectInsets() return unpack(self.insets) end
function Frame:SetClampRectInsets(...) self.insets = { ... } end
function Frame:IsMovable() return self.movable or false end
function Frame:SetMovable(on) self.movable = on end
function Frame:IsResizable() return self.resizable or false end
function Frame:SetResizable(on) self.resizable = on end
function Frame:GetParent() return self.parent end
function Frame:SetParent(p)
    if self.parent and self.parent.children then
        for i, c in ipairs(self.parent.children) do if c == self then table.remove(self.parent.children, i) break end end
    end
    self.parent = p
    if p and p.children then table.insert(p.children, self) end
    self.level = (p and p.level or 0) + 1
end
function Frame:GetChildren() return unpack(self.children) end
function Frame:EnableGamePadButton(on) self.padButtons = on end
function Frame:SetPropagateKeyboardInput(on) self.propagate = on end

local function hooksecurefunc(a, b, c)
    local t, name, fn = a, b, c
    if type(a) == "string" then t, name, fn = _G, a, b end
    local orig = t[name]
    t[name] = function(...) local r = { orig(...) } fn(...) return unpack(r) end
end
_G.hooksecurefunc = hooksecurefunc
_G.CreateFrame = function(kind, name, parent) return New(kind, name, parent) end
_G.InCombatLockdown = function() return false end
_G.IsInInstance = function() return false end
local cvars = { miniWorldMap = "0", questLogOpen = "1" }
_G.GetCVar = function(k) return cvars[k] end
_G.SetCVar = function(k, v) cvars[k] = tostring(v) end
_G.GetCursorPosition = function() return 100 + 56 + 75, 0 end   -- the middle of a line
_G.IsMouseButtonDown = function() return true end
_G.IsPlayerMoving = function() return MOVING end
_G.GetBindingText = function(k) return ({ PADLSHOULDER = "L1", PADRSHOULDER = "R1", PADDUP = "Up" })[k] end
_G.C_Map = { GetMapInfo = function(id) return { name = "Hillsbrad Foothills" } end }
_G.C_Timer = { After = function(_, fn) fn() end }
_G.InputUtil = { IsGamepadUIEnabled = function() return PAD_UI end }
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.UIParent = New("Frame", "UIParent") UIParent.w, UIParent.h = 1920, 1080
_G.SlashCmdList = {}
_G.print = function() end

-- the world map, as Blizzard builds it
local map = New("Frame", "WorldMapFrame", UIParent)
map.shown = false
map.minimizedWidth, map.minimizedHeight, map.questLogWidth = 702, 534, 333
map.w, map.h = 702, 534
map:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 24, -116)     -- (Forever Windows' place for it)
map.ScrollContainer = New("ScrollFrame", nil, map)
map.ScrollContainer:SetPoint("TOPLEFT", "spacer", "BOTTOMLEFT", 0, 0)
map.ScrollContainer.OnCanvasSizeChanged = function() REFITS = (REFITS or 0) + 1 end
map.BorderFrame = New("Frame", nil, map)
map.BorderFrame.Bg = New("Texture", nil, map)
map.NavBar = New("Frame", nil, map)
map.SidePanelToggle = New("Button", nil, map)
map.overlayFrames = { New("Frame", nil, map), map.NavBar, map.SidePanelToggle }
map.worldMapFooter = New("Frame", nil, map)
map.QuestLog = New("Frame", nil, map) map.QuestLog.shown = false
map.IsMaximized = function() return false end
map.GetMapID = function() return 1424 end
map.OnMapChanged = function() end
map.RefreshOverlayFrames = function() end
map.UpdateSpacerFrameAnchoring = function() end
map.Maximize = function() end
map.Minimize = function() end
local focused = false
map.IsMapFocused = function() return focused end
_G.WorldMapFrame = map
_G.ShowUIPanel = function(f) f:Show() end
_G.HideUIPanel = function(f) f:Hide() end
_G.UpdateUIPanelPositions = function() end
_G.ToggleWorldMap = function() if map:IsShown() then map:Hide() else map:Show() end end
-- L: Blizzard widens the window, then shows the log
local function OpenLog() map:SetWidth(map.minimizedWidth + map.questLogWidth) map.QuestLog:Show() end
local function CloseLog() map:SetWidth(map.minimizedWidth) map.QuestLog:Hide() end

-- other addons' buttons over the map: OpenMap's tabs (registered), Mastercraft's Nodes button
local rail = New("Frame", nil, map)
_G.FloatingMapControls = { rail }
local nodes = New("Button", nil, map.ScrollContainer)
nodes.label = New("FontString", nil, nodes) nodes.label.mcFitTo = nodes
nodes.level = 2005
local nodesLevel = nodes.level

local ns = {}
assert(loadfile("Pure.lua"))("FloatingMap", ns)
assert(loadfile("Core.lua"))("FloatingMap", ns)
local events
for _, f in ipairs(frames) do if f.scripts.OnEvent then events = f end end
events:Fire("OnEvent", "ADDON_LOADED", "FloatingMap")
events:Fire("OnEvent", "PLAYER_LOGIN")
assert(cvars.miniWorldMap == "1" and cvars.questLogOpen == "0", "M opens it windowed, no log")
assert(FloatingMapDB.cvars.questLogOpen == "1", "the old choice kept")

local function Pristine(what, w)
    assert(map.BorderFrame:IsShown() and map.NavBar:IsShown() and map.SidePanelToggle:IsShown(), what .. ": chrome")
    assert(map.BorderFrame.Bg:IsShown(), what .. ": bg")
    assert(map.worldMapFooter.alpha == 1 and map.worldMapFooter:IsShown(), what .. ": footer")
    assert(map.ScrollContainer.points[1][2] == "spacer", what .. ": content anchors")
    assert(map.points[1][4] == 24 and map.points[1][5] == -116, what .. ": place")
    assert(map.w == w and map.h == 534, what .. ": size " .. map.w .. "x" .. map.h)
    assert(map.scale == 1 and not map.clamped and not map.movable, what .. ": scale, clamp, movable")
    assert(rail.parent == map and nodes.parent == map.ScrollContainer, what .. ": buttons back")
    assert(nodes.level == nodesLevel, what .. ": button level")
    assert(map.alpha == 1, what .. ": alpha")
end

-- open: a card
ShowUIPanel(map)
assert(FloatingMapAPI.IsActive(), "floats on open")
assert(not map.BorderFrame:IsShown() and not map.NavBar:IsShown(), "chrome hidden")
assert(map.worldMapFooter:IsShown() and map.worldMapFooter.alpha == 0, "footer faded, never hidden")
assert(not rail:IsVisible() and not nodes:IsVisible(), "other addons' buttons set aside")
assert(rail:IsShown(), "their own choice untouched")
local P = ns.P
local cw, ch = P.CardSize(760, 500)
assert(map.w == cw and map.h == ch, "card size " .. map.w .. "x" .. map.h)
assert(map.ScrollContainer.points[1][2] == map, "map content inside the card")
local top
for _, f in ipairs(frames) do if f.parent == map and f.scripts.OnUpdate then top = f end end
assert(top and top.title.text == "Hillsbrad Foothills", "zone name")
MOUSE_OVER = false MOVING = true
for _ = 1, 120 do top.scripts.OnUpdate(top, 1 / 60) end
assert(math.abs(map.alpha - 0.6) < 0.02, "faded while moving: " .. map.alpha)
map:SetAlpha(0.5)      -- Blizzard's own fade: put back
assert(math.abs(map.alpha - 0.6) < 0.02, "Blizzard's fade overruled")
MOUSE_OVER = true
for _ = 1, 120 do top.scripts.OnUpdate(top, 1 / 60) end
assert(map.alpha > 0.98, "mouse on it: full")
-- the mouse on the lines
local rows = {}
for _, f in ipairs(frames) do if f.key then rows[f.key] = f end end
rows.opacity.scripts.OnMouseDown(rows.opacity, "LeftButton")
top.scripts.OnUpdate(top, 1 / 60)
assert(math.abs(FloatingMapDB.opacity - 0.6) < 0.01, "opacity dragged: " .. FloatingMapDB.opacity)
rows.opacity.scripts.OnMouseUp(rows.opacity)
rows.opacity.scripts.OnMouseWheel(rows.opacity, 1)
assert(math.abs(FloatingMapDB.opacity - 0.65) < 0.01, "wheel")
-- the pad
local catcher
for _, f in ipairs(frames) do if f.scripts.OnGamePadButtonDown then catcher = f end end
MOUSE_OVER = false
top.scripts.OnUpdate(top, 1 / 60)
assert(not catcher.padButtons, "no pad focus: the pad is the game's")
PAD_UI, focused = true, true
top.scripts.OnUpdate(top, 1 / 60)
assert(catcher.padButtons and catcher.propagate, "pad focus: taken, presses pass by default")
assert(rows.opacity.hint.text == "L1  R1" and rows.moving.hint.text == "Up", "hints")
catcher.scripts.OnGamePadButtonDown(catcher, "PADRSHOULDER")
assert(math.abs(FloatingMapDB.opacity - 0.7) < 0.01, "R1 raises the opacity")
catcher.scripts.OnGamePadButtonDown(catcher, "PADDUP")
catcher.scripts.OnGamePadButtonDown(catcher, "PADLSHOULDER")
assert(math.abs(FloatingMapDB.moving - 0.55) < 0.01, "D-pad up, L1: moving lowered")
assert(catcher.propagate, "presses pass again after")
events:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
assert(not catcher.padButtons, "a fight: the pad let go")
PAD_UI, focused = false, false
top.scripts.OnUpdate(top, 1 / 60)
-- Blizzard re-sizing it: put back
map:SetSize(702, 534)
assert(map.w == cw, "size held")

-- L: the map with quests, exactly as it was
OpenLog()
assert(not FloatingMapAPI.IsActive(), "log: not a card")
Pristine("with the log", 702 + 333)
CloseLog()
assert(FloatingMapAPI.IsActive(), "log gone: a card again")

-- closed: Blizzard's map as it was, until it opens again
HideUIPanel(map)
assert(not FloatingMapAPI.IsActive(), "closed: not a card")
Pristine("closed", 702)
ShowUIPanel(map)
assert(FloatingMapAPI.IsActive(), "a card again")
-- opened with L straight away
HideUIPanel(map)
ShowUIPanel(map) OpenLog()
Pristine("opened with L", 702 + 333)
CloseLog() HideUIPanel(map)

-- off and on
ShowUIPanel(map)
FloatingMap_Toggle()
assert(not FloatingMapAPI.IsActive() and map:IsShown(), "off: plain map, open")
assert(cvars.questLogOpen == "1", "old choice back")
Pristine("off", 702)
assert(not FloatingMapAPI.OwnsWindow(), "off: the window is Forever Windows' and OpenMap's")
FloatingMap_Toggle()
assert(FloatingMapAPI.IsActive(), "on again")
SlashCmdList.FLOATINGMAP("reset")
assert(FloatingMapDB.opacity == 1, "reset")
io.write("FloatingMap smoke: ok\n")
