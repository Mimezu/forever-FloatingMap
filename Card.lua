-- FloatingMap: a floating map card of its own. A window of this addon's, drawn by its own code
-- from the game's map data: the zone's art and the parts you've explored, your quests' areas and
-- marks, you and your party, in a rounded rectangle with a soft shadow, in the flight line's manner
-- (GamepadCompanion/Passage.lua): a thin brass rim, dark inside, the zone's name above it as in an
-- old book, and under it, on hover, two thin gold lines: opacity, and how much of it stays while
-- you move. Drag it anywhere to move it, any edge or corner to size it, the wheel to zoom.
-- With a map addon installed, small circles at the map's top left pick where the map comes from:
-- Blizzard's own art, OpenMap's map, and in a dungeon DungeonMap's minimap or DungeonNav's plan.
--
-- Blizzard's world map (M, L) is never touched: none of its frames, settings or code, nor
-- Blizzard's map canvas code (its gamepad cursor code ran on a canvas an addon made taints the
-- pad). Only the game's map data is read (C_Map, C_MapExplorationInfo, C_QuestLog), and the
-- quest areas are drawn by a QuestPOIFrame of our own. Its own frames only, so it shows and hides
-- in combat too. The pad: its cursor (point at a line, A) as the mouse; or, asked for (Focus UI,
-- its "pad" binding, /fmap pad), MimezuPad's ring on the circles and the lines, the sticks on a reticle
-- and the zoom (R3: the route to here). Opening the card never takes the pad.
-- Open it: its key binding, /fmap, or Gamepad Companion's Choose > Windows > Floating map.
-- Frame Gambit fades it as a whole: its target is FloatingMapFade, an empty frame over the card whose
-- alpha Frame Gambit sets; the card's own alpha is its Opacity (and Moving) times that, on the card
-- itself, drawn whole first (a frame buffer: no layer of the map shows through another at a low
-- opacity), so a rule at 0% hides all of it and one at 50% halves what it shows.
local ADDON, ns = ...
local P = ns.P

local API = {}
FloatingMapAPI = API

local MEDIA = "Interface\\AddOns\\FloatingMap\\Media\\"
local DISC, CORNER, SHADOW = MEDIA .. "disc", MEDIA .. "corner", MEDIA .. "shadow"
local TITLE_FONT = "Fonts\\MORPHEUS.TTF"
local BODY_FONT = "Fonts\\FRIZQT__.TTF"
local ARROW = "Interface\\Minimap\\MinimapArrow"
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
local STEP = 0.05     -- a wheel notch on a line
local ZOOM_STEP = 1.2 -- a wheel notch on the map

local db
local card, body                    -- the card (its alpha: ours times Frame Gambit's), all of it inside
local fade                          -- Frame Gambit's target: its alpha read, nothing drawn on it
local shownAlpha                    -- the card's alpha last set (set again only when it changes)
local box, view, art, marks         -- its box, the clipped view, the zone's art, the marks over it
local blob                          -- our QuestPOIFrame (nil: the client has none)
local arrow
local lines = {}
local dragging                      -- the line being dragged
local moving, sizing = false, false
local alpha, barsAlpha = 1, 0
local mapID, artW, artH             -- the zone shown, its art's size
local tiles, overlays, questMarks, partyDots, placeMarks = {}, {}, {}, {}, {}
local dirty = { map = true, quests = true, places = true, rares = true, zone = false, blobs = false }
local label                         -- the name of what's under the cursor
local corners                       -- the box's rounded corners, over the map
local grip, hint, gripOver           -- the corner that sizes the card, its beads, the cursor on it
local levels                        -- art, marks and corners' own frame levels
local lentTop                       -- OpenMap's map lent to the card: the top frame level it took
local worldRect                     -- the zone on OpenMap's world: { u0, v0, u1, v1 }
local lentView = {}                 -- the view OpenMap's map was last put at
local pan, panDrag                  -- the centre dragged to (zone 0..1); the drag under way
local idle = 0                      -- seconds the cursor's been off the card since a pan
local clock = 0                     -- seconds the card's been open
local source = "blizzard"           -- where the map comes from now: a key of SOURCES (below)
-- the source circles: their row (frame), a button each (list), the one under the cursor (over), the
-- one the pad's ring is on (tip); their look
local dots = { list = {} }
local DOTS = { size = 18, gap = 6, x = 6, y = 6, quiet = 0.55 }
-- DungeonNav's plan of this instance (map, id), the level you're on (level; nil: all), its tiles
local plan = { tiles = {}, bosses = {}, bossN = 0 }
-- A dungeon's own map, floor by floor: Blizzard's art (DungeonArt.lua) or OpenMap's dungeon maps. The
-- floors shown (list), the one on the card (i), the sub-zone last seen (sub)
local floors = { i = 1 }
-- DungeonMap's minimap on the card: the frame level it was given (held), the view's size it was last
-- fitted to, why not (/fmap why)
local mini = { w = 0, h = 0, why = "not tried yet" }
local padFrame, pad                 -- pad mode: the frame MimezuPad holds while it's on; its handle
-- The route to here (Route.lua): its lines on the art (lines, n used; head: you to the way), its stops
-- and destination with the marks, what they were drawn from (sig); the pad's reticle (rx, ry in view
-- px) and the sticks (sx, sy: the left; zy: the right)
local route = { lines = {}, n = 0, head = {}, stops = {}, stopAt = {}, sig = {}, sx = 0, sy = 0, zy = 0,
    youAt = {}, onAt = {} }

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

-- textures from a list, made as needed; the rest hidden
local function Take(list, i, parent, layer, sub)
    local t = list[i]
    if not t then
        t = parent:CreateTexture(nil, layer, nil, sub)
        list[i] = t
    end
    t:Show()
    return t
end
local function HideFrom(list, i) for k = i, #list do list[k]:Hide() end end

local function Call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b, c, d, e = pcall(f, ...)
    if ok then return a, b, c, d, e end
    return nil
end
local function Fighting() return InCombatLockdown and InCombatLockdown() or false end

local function HasArt(id)
    local layers = id and C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(id)
    local l = layers and layers[1]
    if not (l and (l.layerWidth or 0) > 0 and (l.layerHeight or 0) > 0 and (l.tileWidth or 0) > 0
        and (l.tileHeight or 0) > 0) then return nil end
    return l
end

-- the player's zone, or the nearest map up from it with art
local function PlayerMap()
    local id = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    for _ = 1, 6 do
        if not id or HasArt(id) then return id end
        local info = C_Map.GetMapInfo(id)
        id = info and info.parentMapID ~= 0 and info.parentMapID or nil
    end
    return nil
end

---------------------------------------------------------------------------
-- Where the map comes from. Blizzard: the zone's own art, drawn here from the game's map data.
-- OpenMap: its map, lent to the card (OpenMapLend.lua). In a dungeon or raid: DungeonMap's
-- live minimap, lent the same way (its DungeonMapAPI), and DungeonNav's plan of the dungeon, drawn
-- here from its data (DungeonNavData), you on it from its locator (DungeonNavLocator: your
-- position found from the flight masters' distances). A circle each at the map's top left picks
-- one; db.source is the choice outdoors, db.sourceIn inside. A choice whose addon can't draw here
-- (out of the dungeon again, DungeonNav without a plan of this one) falls back to the outdoor
-- choice, then to Blizzard's art, and is kept for next time (P.Source).
-- A dungeon source draws you itself: the card's own quests, places and party stay off it.
---------------------------------------------------------------------------
local SOURCES = {
    blizzard = { name = "Blizzard" },
    openmap = { name = "OpenMap", addon = "OpenMap", icon = "Interface\\Icons\\INV_Misc_Map_01" },
    dungeonmap = { name = "DungeonMap", addon = "DungeonMap", icon = "Interface\\Icons\\INV_Misc_Map08", marks = false },
    dungeonnav = { name = "DungeonNav", addon = "DungeonNav", icon = "Interface\\Icons\\INV_Misc_Map03", marks = false },
}

-- OpenMap's map lent to the card: ours (OpenMapLend.lua, from what OpenMap shows other addons), else
-- OpenMap's own lending, should it ever have one (nil: neither; ns.OMLend.Why() says why)
local function OM()
    local own = ns.OMLend and ns.OMLend.Get()
    if own then return own end
    local api = rawget(_G, "OpenMapAPI")
    return type(api) == "table" and type(api.LendArt) == "function" and api or nil
end
local function DM()
    local api = rawget(_G, "DungeonMapAPI")
    return type(api) == "table" and type(api.LendMinimap) == "function" and api or nil
end
local function Inside()
    if not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return (inside and (kind == "party" or kind == "raid")) and true or false
end
-- DungeonNav's plan of this instance, and the instance's id (nil: none, or a stub without rooms)
local function Plan()
    local data = rawget(_G, "DungeonNavData")
    local id = GetInstanceInfo and select(8, GetInstanceInfo())
    local map = type(data) == "table" and id and data[id] or nil
    if not (map and not map.stub and type(map.w2p) == "table" and type(map.groups) == "table") then return nil end
    return map, id
end
-- where the zone sits on OpenMap's world: u0, v0, u1, v1 (nil: not on it; then why, on an error)
local function OnOMWorld(id)
    local om = OM()
    if not (id and om and om.WorldFromMap) then return nil end
    local ok0, u0, v0 = pcall(om.WorldFromMap, id, 0, 0)
    local ok1, u1, v1 = pcall(om.WorldFromMap, id, 1, 1)
    if not (ok0 and ok1) then return nil, nil, nil, nil, "OpenMap error: " .. tostring(ok0 and u1 or u0) end
    if u0 and v0 and u1 and v1 and u1 > u0 and v1 > v0 then return u0, v0, u1, v1 end
    return nil
end
-- inside, the game's own map of the instance (a C_Map map with art): most dungeons have none
function floors.Game() return HasArt(C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")) ~= nil end
-- A dungeon's floors from a source, inside one (nil: none of this one). Blizzard's: its art, which
-- the game has the files of but no map entry for (DungeonArt.lua). OpenMap's: its dungeon maps in its
-- own order (the ones built from the minimap first if its option says so; Blizzard's; one drawn for
-- Forever's own dungeons; built from the minimap), read from its data
function floors.Of(key)
    if not Inside() then return nil end
    local id = GetInstanceInfo and select(8, GetInstanceInfo())
    if not id then return nil end
    local list
    if key == "blizzard" then
        list = ns.DungeonArt and ns.DungeonArt[id]
    elseif key == "openmap" then
        local om = rawget(_G, "OpenMap")
        if type(om) ~= "table" then return nil end
        local mini, drawn, art = om.MapDungeonMinimap, om.MapDungeonDrawn, om.MapDungeonMaps
        local m = type(mini) == "table" and mini[id] or nil
        local mod = type(om.GetModule) == "function" and Call(om.GetModule, om, "worldmap", true)
        if m and type(mod) == "table" and type(mod.db) == "table" and mod.db.dungeonMinimap then
            list = m
        else
            list = (type(art) == "table" and art[id]) or (type(drawn) == "table" and drawn[id]) or m
        end
    end
    return type(list) == "table" and #list > 0 and list or nil
end

-- a map can draw here: Blizzard's, a zone map of where you are, or inside, the instance's own map or
-- its art; OpenMap's, its map round the zone, or inside, its dungeon maps; DungeonMap and DungeonNav,
-- an instance
local function Available(key)
    if key == "blizzard" then
        -- (inside: the instance's map, not the continent above it, with no you on it)
        if Inside() then return floors.Game() or floors.Of("blizzard") ~= nil end
        return PlayerMap() ~= nil
    end
    if key == "openmap" then
        if floors.Of("openmap") then return true end
        local om = OM()
        return (om and om.LendArt and OnOMWorld(PlayerMap())) and true or false
    end
    if not Inside() then return false end
    if key == "dungeonmap" then return DM() ~= nil end
    if key == "dungeonnav" then return rawget(_G, "DungeonNavLocator") ~= nil and Plan() ~= nil end
    return false
end
-- our own marks (quests, places, party) belong on the map now (a dungeon source draws its own)
local function OwnMarks() return SOURCES[source].marks ~= false end

-- The level of the plan you're on: the smallest room (group) you're in by its box and height, as
-- DungeonNav's RoomAt finds it; a room on several levels, or none: by the plan's height cuts
local function LevelAt(map, px, py, z)
    local best, bestSize
    for _, g in ipairs(map.groups) do
        local range, box = g.z, g.box
        if range and box and z >= range[1] - 3 and z <= range[2] + 3 then
            local hw, hh = box[3] / 2, box[4] / 2
            local dx, dy = px - (box[1] + hw), py - (box[2] + hh)
            if g.r then
                local a = math.rad(g.r)
                local c, s = math.cos(a), math.sin(a)
                dx, dy = dx * c + dy * s, dy * c - dx * s
            end
            if math.abs(dx) <= hw + 6 and math.abs(dy) <= hh + 6 then
                local size = (box[3] + 1) * (box[4] + 1) * (range[2] - range[1] + 1)
                if not best or size < bestSize then best, bestSize = g, size end
            end
        end
    end
    if best and #best.levels == 1 then return best.levels[1] end
    local cuts = map.cuts
    if not (type(cuts) == "table" and #cuts > 0) then return best and best.levels[1] or nil end
    local lvl = 1
    for _, cut in ipairs(cuts) do if z >= cut then lvl = lvl + 1 end end
    if not best then return lvl end
    local found, gap = best.levels[1], math.huge
    for _, l in ipairs(best.levels) do
        if math.abs(l - lvl) < gap then found, gap = l, math.abs(l - lvl) end
    end
    return found
end

-- You on the plan: 0..1 across and down it, and your level. From the game where it tells (it doesn't
-- in instances), else from DungeonNav's locator while its fix is fresh. (Positions can be secret on
-- this client: called through pcall.)
local FIX_AGE = 2
local function PlanPos()
    local map = plan.map
    if not map then return nil end
    -- (your heading from the locator too: the game gives no facing in a dungeon; as DungeonNav's own
    -- arrow, GetPlayerFacing() or the heading)
    local loc = rawget(_G, "DungeonNavLocator")
    local lx, ly, lz, heading, age = Call(loc and loc.Get)
    plan.heading = heading
    local x, y, z = UnitPosition and UnitPosition("player")
    if not x then
        x, y, z = lx, ly, lz
        if not (x and y and z and age and age <= FIX_AGE) then return nil end
    end
    local t = map.w2p
    local px, py = t[1] * x + t[2] * y + t[3], t[4] * x + t[5] * y + t[6]
    return px / map.w, py / map.h, LevelAt(map, px, py, z)
end

-- DungeonNav's locator, started while its plan is on the card (its own window keeps it going too)
-- Paused while a tooltip or the loot is up, and 0.75 s after: each pin it switches to makes the game
-- redraw what shows the tracked pin, and tooltips blink (Zul'Farrak, Dalaran: up to 18 switches a
-- second). Checked every frame. Not while DungeonNav's own window keeps it going.
local function Locate(on)
    local loc = rawget(_G, "DungeonNavLocator")
    if not (type(loc) == "table" and plan.id) then return end
    local theirs = rawget(_G, "DungeonNavFrame")
    local own = theirs and theirs:IsShown()
    if on and not own then
        plan.tips = plan.tips or { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "LootFrame",
            "GroupLootFrame1", "GroupLootFrame2", "GroupLootFrame3", "GroupLootFrame4" }
        for _, name in ipairs(plan.tips) do
            local f = rawget(_G, name)
            if f and Call(f.IsShown, f) then plan.quietAt, on = GetTime(), false break end
        end
        if on and GetTime() - (plan.quietAt or 0) < 0.75 then return end
    end
    if on then
        if card and card:IsShown() and not Call(loc.IsRunning) then Call(loc.Start, plan.id) end
    elseif Call(loc.IsRunning) then
        if not own then Call(loc.Stop) end
    end
end

-- A tile of the plan on the art: at its corner, its size; the whole plan's quarter turns (q) in the
-- texture's corners, a room's own angle in its vertices, as DungeonNav lays them (its RotatedCoords
-- and LayoutQuad)
local OTHER_LEVEL = 0.28            -- (DungeonNav's alpha for the rooms off your level)
-- (DungeonNav's boss pins: the portrait in a ring of the portrait mask, gold, a rare's silver; its
-- raid-mark icons where a boss has no model)
local BOSS = {
    size = 22, ring = "Interface\\CharacterFrame\\TempPortraitAlphaMask",
    gold = { 1, 0.78, 0.1 }, silver = { 0.78, 0.8, 0.9 },
    icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", rareIcon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1",
}
local CORNERS = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, 1 } }
local function PlanTile(n, file, x, y, w, h, alpha, q, angle)
    local t = Take(plan.tiles, n, art, "BACKGROUND", -7)
    t:SetTexture(file, nil, nil, "TRILINEAR")
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", art, "TOPLEFT", x, -y)
    t:SetSize(w, h)
    local function corner(i) local c = CORNERS[(i - (q or 0)) % 4 + 1] return c[1], c[2] end
    local ulx, uly = corner(0)
    local urx, ury = corner(1)
    local lrx, lry = corner(2)
    local llx, lly = corner(3)
    t:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
    t:SetAlpha(alpha)
    t:SetDesaturated(alpha < 1)
    if angle or t.turned then
        t.turned = angle ~= nil
        local a = math.rad(angle or 0)
        local c, s = math.cos(a), math.sin(a)
        local hw, hh = w / 2, h / 2
        for v = 1, 4 do
            local dx = v <= 2 and -hw or hw
            local dy = v % 2 == 1 and -hh or hh
            if angle then t:SetVertexOffset(v, dx * c - dy * s - dx, dy - (dx * s + dy * c))
            else t:SetVertexOffset(v, 0, 0) end
        end
    end
end

-- The plan: its ground, then the rooms off your level dim, then your level's over them (no level
-- known: every room full), the same files DungeonNav shows
local function DrawPlan()
    local map = plan.map
    artW, artH = map.w, map.h
    art:SetSize(artW, artH)
    HideFrom(tiles, 1) HideFrom(overlays, 1)
    local n = 0
    local theirs = rawget(_G, "DungeonNavDB")
    if type(map.terrain) == "table" and (map.ground == true or not (type(theirs) == "table" and theirs.terrain == false)) then
        for _, tile in ipairs(map.terrain) do
            n = n + 1
            PlanTile(n, tile[1], tile[2], tile[3], tile[4] + 0.6, tile[4] + 0.6, 1, 0, nil)
        end
    end
    for pass = 1, 2 do
        for _, g in ipairs(map.groups) do
            local on = not plan.level or P.Has(g.levels or {}, plan.level)
            if on == (pass == 2) then
                for _, tile in ipairs(g.tiles or {}) do
                    n = n + 1
                    PlanTile(n, tile[1], tile[2], tile[3], tile[4], tile[5], on and 1 or OTHER_LEVEL, map.q, g.r)
                end
            end
        end
    end
    HideFrom(plan.tiles, n + 1)
    -- its bosses and rares on your level (no level known: all), as DungeonNav shows them: the
    -- creature's portrait in a gold ring, a rare's silver; placed with the marks (Layout)
    local all = rawget(_G, "DungeonNavEncounters")
    local list = type(all) == "table" and all[plan.id] and all[plan.id].list or {}
    local k = 0
    for _, boss in ipairs(list) do
        local lv = boss.levels
        if boss.x and boss.y and (not plan.level or not lv or #lv == 0 or P.Has(lv, plan.level)) then
            k = k + 1
            local m = plan.bosses[k]
            if not m then
                m = { ring = marks:CreateTexture(nil, "ARTWORK", nil, 4), icon = marks:CreateTexture(nil, "ARTWORK", nil, 5) }
                m.ring:SetTexture(BOSS.ring)
                m.ring:SetSize(BOSS.size + 4, BOSS.size + 4)
                m.icon:SetSize(BOSS.size, BOSS.size)
                plan.bosses[k] = m
            end
            m.x, m.y, m.name = boss.x / map.w, boss.y / map.h, boss.name
            local c = boss.rare and BOSS.silver or BOSS.gold
            m.ring:SetVertexColor(c[1], c[2], c[3])
            if boss.display and SetPortraitTextureFromCreatureDisplayID then
                SetPortraitTextureFromCreatureDisplayID(m.icon, boss.display)
            else
                m.icon:SetTexture(boss.rare and BOSS.rareIcon or BOSS.icon)
            end
            m.icon:SetTexCoord(0, 1, 0, 1)
        end
    end
    plan.bossN = k
end

---------------------------------------------------------------------------
-- The map: which zone, its art, the parts explored, the quests
---------------------------------------------------------------------------
local Resolve                       -- (below: the source wanted now, applied if it changed)

-- The floors the card shows now: Blizzard's art where the game has no map of the instance, or
-- OpenMap's dungeon maps (nil: a map of the game's or OpenMap's world map instead)
function floors.Want()
    if source == "blizzard" then return not floors.Game() and floors.Of("blizzard") or nil end
    if source == "openmap" then return floors.Of("openmap") end
    return nil
end
-- the floor that names the sub-zone you're in (its sub-zones, its name or its wing), or nil
function floors.Key(s)
    if type(s) ~= "string" or (issecretvalue and issecretvalue(s)) or s == "" then return nil end
    return (s:lower():gsub("^the ", ""))
end
function floors.Here(list)
    local a, b = floors.Key(Call(GetSubZoneText)), floors.Key(Call(GetMinimapZoneText))
    if not (a or b) then return nil end
    local function Is(s) local k = floors.Key(s) return k ~= nil and (k == a or k == b) end
    for i, f in ipairs(list) do
        for _, s in ipairs(f.subzones or {}) do if Is(s) then return i end end
        if Is(f.name) or Is(f.wing) then return i end
    end
    return nil
end
-- The floors for now: another dungeon or source starts on the floor of the sub-zone you're in (else
-- the first); a new sub-zone moves to its floor if one names it; else the floor stays (a pick kept).
-- -> true when what's shown changed
function floors.Update()
    local list = floors.Want()
    local sub = Call(GetSubZoneText)
    if type(sub) ~= "string" or (issecretvalue and issecretvalue(sub)) then sub = nil end
    local changed = list ~= floors.list
    floors.list = list
    if not list then floors.sub = sub return changed end
    if changed then
        floors.i, floors.sub = floors.Here(list) or 1, sub
    elseif sub ~= floors.sub then
        floors.sub = sub
        local here = floors.Here(list)
        if here and here ~= floors.i then floors.i, changed = here, true end
    end
    if floors.i > #list then floors.i, changed = 1, true end
    return changed
end
-- the next floor (dir 1 / -1), round; false with one floor or none
function floors.Step(dir)
    local n = floors.list and #floors.list or 0
    if n < 2 then return false end
    floors.i = (floors.i - 1 + (dir or 1)) % n + 1
    dirty.map = true
    return true
end
-- "Dining Hall 2 / 7"; nil with one floor
function floors.Name()
    local n = floors.list and #floors.list or 0
    if n < 2 then return nil end
    local f = floors.list[floors.i]
    local name = f and (f.name or f.wing)
    return (name and name .. "  " or "") .. floors.i .. " / " .. n
end
-- a floor's picture: 4 x 3 tiles of 256, the picture 1002 x 668 of their 1024 x 768
floors.PIC = { w = 1002, h = 668, tile = 256 }
function floors.Draw(f)
    local PIC_W, PIC_H, PIC_TILE = floors.PIC.w, floors.PIC.h, floors.PIC.tile
    artW, artH = PIC_W, PIC_H
    art:SetSize(artW, artH)
    HideFrom(overlays, 1)
    for k = 1, 12 do
        local col, row = (k - 1) % 4, math.floor((k - 1) / 4)
        local tw, th = math.min(PIC_TILE, PIC_W - col * PIC_TILE), math.min(PIC_TILE, PIC_H - row * PIC_TILE)
        local t = Take(tiles, k, art, "BACKGROUND", -7)
        t:SetTexture(f.tiles[k], nil, nil, "TRILINEAR")
        t:SetSize(tw, th)
        t:SetTexCoord(0, tw / PIC_TILE, 0, th / PIC_TILE)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", art, "TOPLEFT", (col) * PIC_TILE, -row * PIC_TILE)
    end
    HideFrom(tiles, 13)
end

local function DrawArt()
    HideFrom(plan.tiles, 1)
    if source == "dungeonnav" and plan.map then DrawPlan() return end
    local f = floors.list and floors.list[floors.i]
    if f and type(f.tiles) == "table" then floors.Draw(f) return end
    if source == "dungeonmap" then
        -- (the minimap, a frame of its own in the view: no art of ours under it)
        artW, artH = nil, nil
        HideFrom(tiles, 1) HideFrom(overlays, 1)
        return
    end
    local layer = HasArt(mapID)
    if not layer then
        artW, artH = nil, nil
        HideFrom(tiles, 1) HideFrom(overlays, 1)
        return
    end
    artW, artH = layer.layerWidth, layer.layerHeight
    art:SetSize(artW, artH)
    if lentTop then HideFrom(tiles, 1) HideFrom(overlays, 1) return end
    local tw, th = layer.tileWidth, layer.tileHeight
    local cols, rows = math.ceil(artW / tw), math.ceil(artH / th)
    local files = C_Map.GetMapArtLayerTextures(mapID, 1) or {}
    local n = 0
    for row = 1, rows do
        for col = 1, cols do
            n = n + 1
            local t = Take(tiles, n, art, "BACKGROUND", -7)
            t:SetTexture(files[(row - 1) * cols + col], nil, nil, "TRILINEAR")
            t:SetSize(tw, th)
            t:SetTexCoord(0, 1, 0, 1)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", art, "TOPLEFT", (col - 1) * tw, -(row - 1) * th)
        end
    end
    HideFrom(tiles, n + 1)
    -- the parts explored, over it
    local explored = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
        and C_MapExplorationInfo.GetExploredMapTextures(mapID) or {}
    n = 0
    for _, info in ipairs(explored) do
        if not info.isShownByMouseOver then
            local wide, tall = math.ceil(info.textureWidth / tw), math.ceil(info.textureHeight / th)
            for j = 1, tall do
                local ph, fh = P.Tile(j, tall, info.textureHeight, th)
                for k = 1, wide do
                    local pw, fw = P.Tile(k, wide, info.textureWidth, tw)
                    n = n + 1
                    local t = Take(overlays, n, art, "BACKGROUND", -6)
                    t:SetDrawLayer("BACKGROUND", info.isDrawOnTopLayer and -5 or -6)
                    t:SetTexture(info.fileDataIDs[(j - 1) * wide + k], nil, nil, "TRILINEAR")
                    t:SetSize(pw, ph)
                    t:SetTexCoord(0, fw, 0, fh)
                    t:ClearAllPoints()
                    t:SetPoint("TOPLEFT", art, "TOPLEFT", info.offsetX + tw * (k - 1), -(info.offsetY + th * (j - 1)))
                end
            end
        end
    end
    HideFrom(overlays, n + 1)
end

local function QuestsShown() return not GetCVarBool or GetCVarBool("questPOI") ~= false end

-- your quests here: their areas (the game draws them) and a mark each
local questsHere = {}
local function GatherQuests()
    wipe(questsHere)
    if not (mapID and artW and QuestsShown() and OwnMarks()) then return end
    local list = C_QuestLog.GetQuestsOnMap and C_QuestLog.GetQuestsOnMap(mapID) or {}
    for _, q in ipairs(list) do
        if q.questID and q.x and q.y and not q.isMapIndicatorQuest
            and (not HaveQuestData or HaveQuestData(q.questID)) then
            local done = C_QuestLog.IsComplete and C_QuestLog.IsComplete(q.questID) or false
            local name = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(q.questID)
            questsHere[#questsHere + 1] = { id = q.questID, x = q.x, y = q.y, done = done, name = name }
        end
    end
end

local function DrawBlobs()
    if not blob then return end
    pcall(blob.DrawNone, blob)
    if not (mapID and artW and QuestsShown() and OwnMarks()) then return end
    pcall(blob.SetMapID, blob, mapID)
    for _, q in ipairs(questsHere) do
        if not q.done then pcall(blob.DrawBlob, blob, q.id, true) end
    end
end

---------------------------------------------------------------------------
-- What else Blizzard's map shows, from the same game data: flight masters, dungeon entrances,
-- points of interest, ways to other maps, quests to pick up, rares and treasures, your map pin,
-- your corpse. Blizzard's own icons, and Blizzard's own map settings (CVars) where it has them.
-- Every call guarded: a client without one of these simply shows nothing for it.
---------------------------------------------------------------------------
local placesHere, raresHere = {}, {}

local function CVarOn(name)
    if not GetCVarBool then return true end
    local ok, on = pcall(GetCVarBool, name)
    return not ok or on ~= false
end

-- a map position (a vector) -> x, y inside the map, or nil
local function XY(pos)
    if pos == nil or (type(pos) ~= "table" and type(pos) ~= "userdata") then return nil end
    local ok, x, y = pcall(pos.GetXY, pos)
    if ok and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
    return nil
end

-- an atlas this client has, else nil
local function Has(n)
    if not (C_Texture and C_Texture.GetAtlasInfo) then return n end
    return C_Texture.GetAtlasInfo(n) and n or nil
end
local function Atlas(name, kit)
    if type(name) ~= "string" or name == "" then return nil end
    if type(kit) == "string" and kit ~= "" then return Has(kit .. "-" .. name) or Has(name) end
    return Has(name)
end

local function Add(list, x, y, look)
    if not (x and y and (look.atlas or look.file)) then return end
    look.x, look.y = x, y
    list[#list + 1] = look
end

local function GatherPlaces()
    wipe(placesHere)
    if not (mapID and artW and OwnMarks()) then return end
    -- flight masters: yours and neutral ones, dim where not found yet
    if C_TaxiMap and Call(C_TaxiMap.ShouldMapShowTaxiNodes, mapID) ~= false then
        local faction = UnitFactionGroup and UnitFactionGroup("player")
        local F = Enum and Enum.FlightPathFaction
        for _, n in ipairs(Call(C_TaxiMap.GetTaxiNodesForMap, mapID) or {}) do
            local theirs = F and ((n.faction == F.Horde and faction ~= "Horde") or (n.faction == F.Alliance and faction ~= "Alliance"))
            if not theirs then
                local x, y = XY(n.position)
                Add(placesHere, x, y, { kind = "flight", atlas = Atlas(n.atlasName, n.textureKit) or Atlas("TaxiNode_Neutral"),
                    size = 15, name = n.name, dim = n.isUndiscovered })
            end
        end
    end
    -- dungeon entrances
    if C_EncounterJournal and CVarOn("showDungeonEntrancesOnMap") then
        for _, d in ipairs(Call(C_EncounterJournal.GetDungeonEntrancesForMap, mapID) or {}) do
            local x, y = XY(d.position)
            Add(placesHere, x, y, { kind = "dungeons", atlas = Atlas(d.atlasName) or Atlas("Dungeon"), size = 18, name = d.name })
        end
    end
    -- points of interest
    if C_AreaPoiInfo then
        for _, id in ipairs(Call(C_AreaPoiInfo.GetAreaPOIForMap, mapID) or {}) do
            local info = Call(C_AreaPoiInfo.GetAreaPOIInfo, mapID, id)
            if info then
                local x, y = XY(info.position)
                local look = { atlas = Atlas(info.atlasName, info.textureKit), size = 16, name = info.name }
                if not look.atlas and info.textureIndex and C_Minimap and C_Minimap.GetPOITextureCoords then
                    local ok, l, r, t, b = pcall(C_Minimap.GetPOITextureCoords, info.textureIndex)
                    if ok and l then look.file, look.coords = "Interface\\Minimap\\POIIcons", { l, r, t, b } end
                end
                Add(placesHere, x, y, look)
            end
        end
    end
    -- ways to other maps
    for _, link in ipairs(Call(C_Map.GetMapLinksForMap, mapID) or {}) do
        local x, y = XY(link.position)
        Add(placesHere, x, y, { atlas = Atlas(link.atlasName), size = 16, name = link.name })
    end
    -- quests to pick up
    if C_QuestLine and CVarOn("questPOILocalStory") then
        for _, q in ipairs(Call(C_QuestLine.GetAvailableQuestLines, mapID) or {}) do
            if q.x and q.y and not q.isHidden then
                local atlas = q.isLegendary and Atlas("UI-QuestPoiLegendary-QuestBang") or Atlas("QuestNormal")
                Add(placesHere, q.x, q.y, { kind = "questoffers", atlas = atlas, file = not atlas and "Interface\\GossipFrame\\AvailableQuestIcon" or nil,
                    size = 16, name = q.questName })
            end
        end
    end
    -- your map pin
    if C_Map.GetUserWaypointPositionForMap then
        local x, y = XY(Call(C_Map.GetUserWaypointPositionForMap, mapID))
        local tracked = C_SuperTrack and Call(C_SuperTrack.IsSuperTrackingUserWaypoint)
        Add(placesHere, x, y, { kind = "waypoint", atlas = Atlas(tracked and "Waypoint-MapPin-Tracked" or "Waypoint-MapPin-Untracked"),
            size = 22, name = _G.MAP_PIN or "Map pin", top = true })
    end
    -- your corpse
    if C_DeathInfo then
        local x, y = XY(Call(C_DeathInfo.GetCorpseMapPosition, mapID))
        Add(placesHere, x, y, { file = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull", size = 16,
            name = _G.CORPSE or "Corpse", top = true })
    end
end

-- rares and treasures: they move and come and go, so read again each second
local function GatherRares()
    wipe(raresHere)
    if not (mapID and artW and C_VignetteInfo and OwnMarks()) then return end
    for _, guid in ipairs(Call(C_VignetteInfo.GetVignettes) or {}) do
        local info = Call(C_VignetteInfo.GetVignetteInfo, guid)
        if info and info.onWorldMap ~= false and not info.isDead then
            local x, y = XY(Call(C_VignetteInfo.GetVignettePosition, guid, mapID))
            Add(raresHere, x, y, { atlas = Atlas(info.atlasName), size = 16, name = info.name })
        end
    end
end

local artID                         -- the art shown (a phase can change a zone's art)
local rectWhy                       -- (/fmap why: OpenMap's error placing the zone, if any)
local function ArtID(id) return id and C_Map.GetMapArtID and Call(C_Map.GetMapArtID, id) or nil end

local function Refresh()
    Resolve()
    -- (a move inside the zone: drawn again only if the map or its art changed)
    if dirty.zone then
        dirty.zone = false
        local id = PlayerMap()
        if id ~= mapID or ArtID(id) ~= artID or floors.Update() then dirty.map = true end
    end
    if dirty.map then
        dirty.map = false
        local id = PlayerMap()
        local changed = id ~= mapID
        mapID = id
        artID = ArtID(id)
        local u0, v0, u1, v1
        u0, v0, u1, v1, rectWhy = OnOMWorld(id)
        worldRect = u0 and { u0, v0, u1, v1 } or nil
        lentView.s = nil
        floors.Update()
        -- (inside, the dungeon's name, whatever map is on the card)
        local info = id and C_Map.GetMapInfo(id)
        local name = Inside() and GetInstanceInfo and (GetInstanceInfo()) or info and info.name
        card.title:SetText(type(name) == "string" and name or "")
        DrawArt()
        if blob then blob:SetSize(artW or 1, artH or 1) end
        if changed then
            dirty.quests, dirty.places, dirty.rares = true, true, true
            if mapID and C_QuestLine then Call(C_QuestLine.RequestQuestLinesForMap, mapID) end
        end
    end
    if dirty.quests then
        dirty.quests, dirty.blobs = false, false
        GatherQuests()
        DrawBlobs()
    elseif dirty.blobs then
        dirty.blobs = false
        DrawBlobs()
    end
    if dirty.places then
        dirty.places = false
        GatherPlaces()
    end
    if dirty.rares then
        dirty.rares = false
        GatherRares()
    end
end

---------------------------------------------------------------------------
-- The view, every frame: the art placed, the marks, you, your party
---------------------------------------------------------------------------
local function PlayerAt(unit)
    if not mapID then return nil end
    local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, unit)
    if not pos then return nil end
    local x, y = pos:GetXY()
    if not x or (x == 0 and y == 0) then return nil end
    return x, y
end
-- you, on the map shown (the zone, or DungeonNav's plan)
local function You()
    if source ~= "dungeonnav" then return PlayerAt("player") end
    local ok, x, y, lvl = pcall(PlanPos)
    if not (ok and x) then return nil end
    -- (a level change holds for a moment before the plan is drawn again: no flicker at a stair)
    if lvl ~= plan.want then plan.want, plan.since = lvl, clock end
    if lvl ~= plan.level and clock - plan.since > 0.4 then plan.level = lvl dirty.map = true end
    return x, y
end

-- the view now: the art's scale and top left in the view, the view's size (no table, no closure
-- made each frame)
local vS, vL, vT, vW, vH = 1, 0, 0, 0, 0
local function At(x, y) return vL + x * artW * vS, vT + y * artH * vS end

-- the cursor over the map (the mouse, or the pad's cursor in gamepad mode): the nearest mark is named
local HOVER = 12 * 12
local cx, cy, best, bestName, bestX, bestY
local function Near(vx, vy, name)
    if not (cx and name) then return end
    local d = (vx - cx) * (vx - cx) + (vy - cy) * (vy - cy)
    if d < best then best, bestName, bestX, bestY = d, name, vx, vy end
end

-- the name of what's under the cursor, above it; a circle's (under the cursor, or under the pad's
-- ring), under the row
local function PlaceLabel()
    local b = dots.over or dots.tip
    if b and b:IsShown() and b.name then
        local floor = b.key == source and floors.Name()
        bestName, bestX, bestY = floor and b.name .. "  \194\183  " .. floor or b.name, b.cx, DOTS.y + DOTS.size + 26
    end
    if bestName then
        if label.text ~= bestName then label.text = bestName label:SetText(bestName) end
        label:ClearAllPoints()
        local half = (label:GetStringWidth() or 0) / 2
        local x = math.max(half + 4, math.min(vW - half - 4, bestX))
        label:SetPoint("BOTTOM", view, "TOPLEFT", x, -(bestY - 12))
        label:Show()
    else
        label:Hide()
    end
end

local function Mark(t, vx, vy)
    if vx < -8 or vy < -8 or vx > vW + 8 or vy > vH + 8 then t:Hide() return false end
    if t.fmX ~= vx or t.fmY ~= vy then
        t.fmX, t.fmY = vx, vy
        t:ClearAllPoints()
        t:SetPoint("CENTER", view, "TOPLEFT", vx, -vy)
    end
    t:Show()
    return true
end

-- a place's icon: Blizzard's atlas (its own shape, the longer side `size`) or a file
local function Look(t, p)
    if t.look == p then return end
    t.look = p
    local w, h = p.size, p.size
    if p.atlas then
        t:SetAtlas(p.atlas, false)
        local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(p.atlas)
        if info and info.width and info.height and info.width > 0 and info.height > 0 then
            local k = p.size / math.max(info.width, info.height)
            w, h = info.width * k, info.height * k
        end
    else
        t:SetTexture(p.file)
        if p.coords then t:SetTexCoord(p.coords[1], p.coords[2], p.coords[3], p.coords[4]) else t:SetTexCoord(0, 1, 0, 1) end
    end
    t:SetSize(w, h)
    t:SetAlpha(p.dim and 0.45 or 1)
    t:SetDrawLayer("ARTWORK", p.sub or (p.top and 4 or 0))
end

-- Blizzard's own looks for your quests and party, as its map (and OpenMap's) draws them: its round quest
-- badge with a "?" (done) or "..." (still to do) in it, and its party blips in the class's colour
local function Pick(atlas, file, size, sub)
    local a = Atlas(atlas)
    return { atlas = a, file = not a and file or nil, size = size, sub = sub }
end
local LOOKS = {
    badge = Pick("UI-QuestPoi-QuestNumber", "Interface\\GossipFrame\\ActiveQuestIcon", 22, 5),
    todo = Pick("Quest-In-Progress-Icon-yellow", "Interface\\GossipFrame\\IncompleteQuestIcon", 13, 6),
    done = Pick("UI-QuestPoi-QuestBangTurnIn", "Interface\\GossipFrame\\ActiveQuestIcon", 13, 6),
    party = Pick("WhiteCircle-RaidBlips", "Interface\\Minimap\\PartyRaidBlips", 12, 3),
    -- (the route's stops and destination, as OpenMap On Gamepad draws them)
    stop = Pick("WhiteCircle-RaidBlips", "Interface\\Minimap\\PartyRaidBlips", 9, 6),
    goal = Pick("Waypoint-MapPin-Untracked", "Interface\\Minimap\\Ping\\ping5", 26, 7),
}
local function ClassRGB(unit)
    local _, class = UnitClass and UnitClass(unit)
    local colors = rawget(_G, "CUSTOM_CLASS_COLORS") or rawget(_G, "RAID_CLASS_COLORS")
    local c = class and colors and colors[class]
    if c then return c.r, c.g, c.b end
    return MIST[1], MIST[2], MIST[3]
end

-- the kinds OpenMap's own map shows itself while it's on the card (its quests, quest starts, flight
-- masters, dungeons, map pin, your group's dots): ours left out, never two icons for one thing. OpenMap
-- keeps them up while its map is on the card (OpenMapLend.lua). Read again each second
local omHas = {}
local NO_QUESTS = {}
local OM_KINDS = { "quests", "questoffers", "flight", "dungeons", "waypoint", "group" }
local function ReadOMKinds()
    local om = OM()
    for _, k in ipairs(OM_KINDS) do
        omHas[k] = (lentTop and om and om.LentShows and Call(om.LentShows, k)) and true or false
    end
    omHas.arrow = (lentTop and om and om.LentArrow and Call(om.LentArrow)) and true or false
end

local function DrawPlaces(list, n)
    for _, p in ipairs(list) do
        if not (p.kind and omHas[p.kind]) then
        n = n + 1
        local t = placeMarks[n]
        if not t then
            t = marks:CreateTexture(nil, "ARTWORK", nil, 0)
            placeMarks[n] = t
        end
        Look(t, p)
        local vx, vy = At(p.x, p.y)
        if Mark(t, vx, vy) then Near(vx, vy, p.name) end
        end
    end
    return n
end

---------------------------------------------------------------------------
-- OpenMap's map on the card (with OpenMap installed): lent by OpenMap while its world map is closed
-- (OpenMapLend.lua: only OpenMap's own frames move; the world map opening takes them back). Our own
-- zone art is put away under it; the quest areas, marks and corners go over it.
---------------------------------------------------------------------------
local function SetLevels(top)
    art:SetFrameLevel(top and top + 1 or levels.art)
    route.layer:SetFrameLevel(top and top + 2 or levels.art + 2)
    marks:SetFrameLevel(top and top + 3 or levels.marks)
    route.reticle:SetFrameLevel((top and top + 3 or levels.marks) + 4)
    corners:SetFrameLevel(top and top + 6 or levels.corners)
    grip:SetFrameLevel(top and top + 9 or levels.grip)
end

local why = "not tried yet"          -- (/fmap why: why OpenMap's map isn't on the card)
local function Lend()
    local om = OM()
    if lentTop then return end
    if source ~= "openmap" then
        -- (OpenMap's chosen but can't be lent: the card fell back to Blizzard's; why)
        why = (db and db.source == "openmap" and (ns.OMLend and ns.OMLend.Why())) or (SOURCES[source].name .. " chosen on the card")
        return
    end
    if floors.Of("openmap") then why = "its dungeon map on the card" return end
    if not (om and om.LendArt) then why = (ns.OMLend and ns.OMLend.Why()) or "OpenMap not loaded" return end
    if not artW then why = "no map here" return end
    if not worldRect then why = rectWhy or "this zone isn't on OpenMap's world" return end
    local ok, top, reason = pcall(om.LendArt, view, levels.art + 1)
    if not ok then why = "OpenMap error: " .. tostring(top) return end
    if type(top) ~= "number" then
        why = reason == "not built yet" and "its map isn't built yet: open M once"
            or reason == "off in the Gamepad UI" and "off in gamepad mode: turn on its controller view, then open M once"
            or (reason or "refused")
        return
    end
    why = "lent"
    ReadOMKinds()
    lentTop = top
    SetLevels(top)
    HideFrom(tiles, 1) HideFrom(overlays, 1)
    lentView.s = nil
end

-- giveBack: ours to hand back (the card closing); else OpenMap took it (its world map opened)
local function Unlend(giveBack)
    if not lentTop then return end
    lentTop = nil
    local om = OM()
    if giveBack and om and om.IsLent and Call(om.IsLent) then Call(om.ReturnArt) end
    SetLevels(nil)
    ReadOMKinds()             -- (our own marks again)
    -- (borrowed again at once if it can be: our own zone art only if not, so no flash of it)
    Lend()
    if not lentTop then dirty.map = true end
end

---------------------------------------------------------------------------
-- DungeonMap's minimap on the card (in a dungeon, with DungeonMap): lent by its DungeonMapAPI while
-- its own M map is closed, into our view, square, fitted to it; its M map opening takes it back (seen
-- in Layout), the card closing or another source hands it back. Refused in a fight: asked again after.
---------------------------------------------------------------------------
local function BorrowMinimap()
    if mini.held or source ~= "dungeonmap" or not (card and card:IsShown()) then return end
    local dm = DM()
    if not dm then mini.why = "DungeonMap not loaded" return end
    local level = levels.art + 1
    local ok, held, reason = pcall(dm.LendMinimap, view, level)
    if not ok then mini.why = "DungeonMap error: " .. tostring(held) return end
    if not held then mini.why = reason or "refused" return end
    mini.why = "lent"
    mini.held = level
    mini.w, mini.h = view:GetWidth() or 0, view:GetHeight() or 0
    SetLevels(level)
end
local function ReturnMinimap()
    if not mini.held then return end
    mini.held = nil
    local dm = DM()
    if dm and Call(dm.IsLent) then Call(dm.ReturnMinimap) end
    SetLevels(nil)
end

-- The source wanted now (P.Source), applied if it changed: the old map off the card, the new one on
-- it. Every second, at a zone change, at a pick.
Resolve = function()
    local want = P.Source(db, Inside(), Available)
    if want ~= source then
        local was = source
        source = want
        if was == "openmap" then Unlend(true)
        elseif was == "dungeonmap" then ReturnMinimap()
        elseif was == "dungeonnav" then Locate(false) end
        plan.map, plan.id, plan.level, plan.want = nil, nil, nil, nil
        if want == "dungeonnav" then
            plan.map, plan.id = Plan()
            Locate(true)
        elseif want == "openmap" then Lend()
        elseif want == "dungeonmap" then BorrowMinimap() end
        pan = nil
        dirty.map, dirty.quests, dirty.places, dirty.rares = true, true, true, true
        ReadOMKinds()
    end
    dots.Draw()                      -- (the circles: drawn again only if the row changed)
end

local function LentView()
    local om = OM()
    if not (lentTop and om and worldRect) then return end
    if lentView.s == vS and lentView.l == vL and lentView.t == vT and lentView.w == vW and lentView.h == vH then return end
    lentView.s, lentView.l, lentView.t, lentView.w, lentView.h = vS, vL, vT, vW, vH
    local WW = Call(om.WorldSize)
    if not WW then return end
    local zx, zy = P.Centre(vW, vH, artW, artH, vS, vL, vT)
    local u, v, k = P.WorldView(worldRect, zx, zy, artW, vS, WW)
    Call(om.LentView, u, v, k)
end

-- the bosses on the plan, placed (none off DungeonNav's plan)
local function DrawBosses()
    local n = (source == "dungeonnav" and plan.map) and plan.bossN or 0
    for i = 1, n do
        local m = plan.bosses[i]
        local vx, vy = At(m.x, m.y)
        if Mark(m.ring, vx, vy) then
            Mark(m.icon, vx, vy)
            Near(vx, vy, m.name)
        else
            m.icon:Hide()
        end
    end
    for i = n + 1, #plan.bosses do plan.bosses[i].ring:Hide() plan.bosses[i].icon:Hide() end
end

---------------------------------------------------------------------------
-- The route to here (Route.lua), drawn on the card: its lines on the art in art pixels (they move
-- and scale with it: set again only when the route or the map changes), the stretch from you to
-- the way each frame, a dot where a step starts, the destination. Outdoors on the zone's art or
-- OpenMap's map, in a dungeon on DungeonNav's plan (whose corridors are learned here as you walk them:
-- Travel/Corridors.lua). Set by a right-click, R3 on the pad's reticle, or pasted coordinates (Ctrl+V);
-- a right-click or R3 on it clears it.
---------------------------------------------------------------------------
route.LINE = { edge = 3.4, core = 1.8, dark = { 0.12, 0.08, 0.03 } }   -- px (OpenMap On Gamepad's look)
route.GOAL_HIT = 16                  -- px: a click this near the destination clears it
function route.Pad() return padFrame ~= nil and padFrame:IsShown() end

-- where the game puts (u, v) of map `m` in the world: its continent, { x, y } yards; nil: nowhere
function route.WorldAt(m, u, v)
    if not (C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local cont, pos = Call(C_Map.GetWorldPosFromMapPos, m, CreateVector2D(u, v))
    if not pos then return nil end
    local x, y = Call(pos.GetXY, pos)
    if type(x) == "number" and type(y) == "number" then return cont, { x, y } end
end
-- the zone in the world (Pure: P.Affine), from where the game puts three of its points; per zone
function route.Frame()
    if route.fmap ~= mapID then
        route.fmap, route.f, route.cont = mapID, nil, nil
        if mapID then
            local cont, o = route.WorldAt(mapID, 0, 0)
            local _, r = route.WorldAt(mapID, 1, 0)
            local _, d = route.WorldAt(mapID, 0, 1)
            route.f = Call(P.Affine, o, r, d)
            route.cont = route.f and cont or nil
        end
    end
    return route.f
end

-- where a route can be set and drawn: "world" (a zone outdoors), "plan" (DungeonNav's), or nil
function route.Space()
    if source == "dungeonnav" then return plan.map and "plan" or nil end
    if source == "dungeonmap" or Inside() then return nil end
    return mapID and route.Frame() and "world" or nil
end

-- a line from (x1, y1) to (x2, y2) on the art (art px): a dark edge under a coloured core
function route.Paint(l, w, x1, y1, x2, y2, r, g, b, a)
    l.w = w
    l:SetThickness(w / vS)
    l:SetColorTexture(r, g, b, a)
    l:SetStartPoint("TOPLEFT", art, x1, -y1)
    l:SetEndPoint("TOPLEFT", art, x2, -y2)
    l:Show()
end
function route.Seg(p, q, c)
    local L = route.LINE
    for k = 1, 2 do
        route.n = route.n + 1
        local l = route.lines[route.n]
        if not l then
            l = route.layer:CreateLine(nil, "ARTWORK")
            if not l then return end
            route.lines[route.n] = l
        end
        l:SetDrawLayer("ARTWORK", k)
        if k == 1 then route.Paint(l, L.edge, p[1], p[2], q[1], q[2], L.dark[1], L.dark[2], L.dark[3], 0.75)
        else route.Paint(l, L.core, p[1], p[2], q[1], q[2], c[1], c[2], c[3], 0.95) end
    end
end
-- the stretch from you, every frame: two lines (edge, core) a piece, set only when they moved
function route.Head(i, p, q, c)
    local L = route.LINE
    for k = 1, 2 do
        local l = route.head[2 * (i - 1) + k]
        if not l then
            l = route.layer:CreateLine(nil, "ARTWORK")
            if not l then return end
            route.head[2 * (i - 1) + k] = l
            l:SetDrawLayer("ARTWORK", k)
        end
        if not p then l:Hide()
        elseif l.x1 ~= p[1] or l.y1 ~= p[2] or l.x2 ~= q[1] or l.y2 ~= q[2] or l.s ~= vS or not l:IsShown() then
            l.x1, l.y1, l.x2, l.y2, l.s = p[1], p[2], q[1], q[2], vS
            if k == 1 then route.Paint(l, L.edge, p[1], p[2], q[1], q[2], L.dark[1], L.dark[2], L.dark[3], 0.75)
            else route.Paint(l, L.core, p[1], p[2], q[1], q[2], c[1], c[2], c[3], 0.95) end
        end
    end
end

-- the route's lines, stops and destination, on the art shown (art px; the stops and destination 0..1):
-- outdoors its points in world yards (the zone's sum: P.ToMap), on DungeonNav's plan already 0..1
function route.Build(cur, space)
    route.n = 0
    wipe(route.stopAt)
    route.goalU, route.goalV, route.next, route.headC = nil, nil, nil, nil
    local COLORS = ns.Route.COLORS
    local f, cont, world = route.f, route.cont, cur.world
    local function Map(x, y) if world then return P.ToMap(f, x, y) end return x, y end
    for i = cur.index, #cur.legs do
        local leg = cur.legs[i]
        local geom = (not world or (leg.from and leg.from.cont == cont)) and ns.Route.Geometry(leg) or nil
        local c = COLORS[leg.kind] or COLORS.walk
        if geom and #geom >= 2 then
            local start = 1
            if i == cur.index and leg.kind == "walk" then
                -- (from where you are on it: the part walked is gone)
                local j = cur.proj and cur.proj.j
                if j and j < #geom then start = j + 1 end
            end
            local pts = {}
            for k = start, #geom do
                local u, v = Map(geom[k].x, geom[k].y)
                pts[#pts + 1] = { u * artW, v * artH }
            end
            if i == cur.index and leg.kind == "walk" then route.next, route.headC = pts[1], c end
            pts = P.Thin(pts, 2)
            for k = 2, #pts do route.Seg(pts[k - 1], pts[k], c) end
        end
        -- (a dot where the next step starts, in its colour)
        local to = leg.to
        if i < #cur.legs and to and (not world or to.cont == cont) then
            local u, v = Map(to.x, to.y)
            route.stopAt[#route.stopAt + 1] = { u, v, COLORS[cur.legs[i + 1].kind] or COLORS.walk }
        end
    end
    local g = cur.goal
    if g and (not world or g.cont == cont) then route.goalU, route.goalV = Map(g.x, g.y) end
    for i = route.n + 1, #route.lines do route.lines[i]:Hide() end
end

route.NONE = {}
function route.Hide()
    if route.n == 0 and not route.shown then return end
    route.shown = false
    route.n = 0
    for _, l in ipairs(route.lines) do l:Hide() end
    for _, l in ipairs(route.head) do l:Hide() end
    for _, t in ipairs(route.stops) do t:Hide() end
    if route.goal then route.goal:Hide() end
    route.sig.plan, route.sig.goal = nil, nil
end

-- every frame, from Layout (px, py: you, 0..1 on the art; nil: not known)
function route.Draw(px, py)
    local space = route.Space()
    local cur = space and ns.Route.Current(space, plan.id) or nil
    route.cur, route.space = cur, space
    if not cur then route.goalU = nil route.Hide() return end
    route.shown = true
    local sig, j = route.sig, cur.proj and cur.proj.j
    if route.dirty or sig.plan ~= (cur.plan or route.NONE) or sig.goal ~= cur.goal or sig.index ~= cur.index or sig.j ~= j
        or sig.map ~= mapID or sig.space ~= space or sig.w ~= artW then
        route.dirty = false
        sig.plan, sig.goal, sig.index, sig.j, sig.map, sig.space, sig.w = cur.plan or route.NONE, cur.goal, cur.index, j, mapID, space, artW
        route.Build(cur, space)
        route.vS = vS
    end
    -- (the zoom changed: the lines kept as thick on the screen)
    if route.vS ~= vS then
        route.vS = vS
        for i = 1, route.n do local l = route.lines[i] l:SetThickness(l.w / vS) end
    end
    -- from you to the way: to where you are on the walk, then on to it (two points kept: nothing made
    -- per frame)
    local you, onIt = px and route.youAt or nil, nil
    if you then you[1], you[2] = px * artW, py * artH end
    local p = cur.proj
    if you and p and route.next and p.x and (not cur.world or route.f) then
        local u, v = p.x, p.y
        if cur.world then u, v = P.ToMap(route.f, p.x, p.y) end
        onIt = route.onAt
        onIt[1], onIt[2] = u * artW, v * artH
    end
    local c = route.headC
    if you and route.next then
        route.Head(1, you, onIt or route.next, c)
        route.Head(2, onIt, route.next, c)
    else
        route.Head(1, nil) route.Head(2, nil)
    end
    -- the stops, the destination
    for i, s in ipairs(route.stopAt) do
        local t = Take(route.stops, i, marks, "ARTWORK", 6)
        if t.look ~= LOOKS.stop then Look(t, LOOKS.stop) end
        t:SetVertexColor(s[3][1], s[3][2], s[3][3])
        Mark(t, At(s[1], s[2]))
    end
    HideFrom(route.stops, #route.stopAt + 1)
    if route.goalU then
        local vx, vy = At(route.goalU, route.goalV)
        Mark(route.goal, vx, vy)
        Near(vx, vy, route.label)
    else
        route.goal:Hide()
    end
end

-- each second: the destination's words (its name, the time or the way left); on DungeonNav's plan the
-- way followed (Route.PlanTick: there, or planned again off it)
function route.Second()
    local cur, space = route.cur, route.space
    if not cur then route.label = nil return end
    local yd
    if space == "plan" then
        local u, v, f = route.Here()
        yd = ns.Route.PlanTick(plan.map, plan.id, u and { x = u, y = v, f = f } or nil, clock)
    end
    local remaining = ns.Route.Remaining(cur)
    local left = remaining and P.Clock(remaining) or yd and P.Yards(yd)
    local name = ns.Route.GoalName(cur) or "Destination"
    route.label = left and name .. "  \194\183  " .. left or name
end

-- you on DungeonNav's plan: 0..1, your floor (nil: no fresh fix)
function route.Here()
    local ok, u, v, f = pcall(PlanPos)
    if ok and u then return u, v, f or plan.level or 1 end
end
-- four times a second while the plan is on the card: where you walk, learned (Travel/Corridors.lua)
function route.Learn()
    local C, map = ns.Corridors, plan.map
    if not (C and map and source == "dungeonnav") then return end
    local loc = rawget(_G, "DungeonNavLocator")
    local _, _, _, _, age = Call(loc and loc.Get)
    if not (age and age <= 0.6) then return end
    local u, v, f = route.Here()
    if u then C.Learn(map, plan.id, u * map.w, v * map.h, f) end
end

-- A right-click or R3 at (vx, vy) on the view: on the destination, cleared; on a mark, a route to
-- it (its name); elsewhere, to that spot
function route.At(vx, vy)
    local space = route.Space()
    if not (space and artW and vS > 0) then return end
    if route.goalU then
        local gx, gy = At(route.goalU, route.goalV)
        if (gx - vx) ^ 2 + (gy - vy) ^ 2 <= route.GOAL_HIT ^ 2 then
            ns.Route.Clear(space)
            route.dirty, route.label = true, nil
            return
        end
    end
    local name
    if route.hit and route.hitX and route.hit ~= route.label then vx, vy, name = route.hitX, route.hitY, route.hit end
    route.To((vx - vL) / (artW * vS), (vy - vT) / (artH * vS), name)
end
-- The route to (u, v) of the map shown (0..1), named `name` (nil: the planner names it): a right-click's,
-- R3's and pasted coordinates'. `other`: a zone's map, not the one shown (pasted "/way Feralas 73 63";
-- outdoors only). True: set.
function route.To(u, v, name, other)
    local space = route.Space()
    if not (space and artW and vS > 0) then return false end
    if other == mapID then other = nil end
    if other and space ~= "world" then return false end
    local goal
    local ctx
    if other then
        local cont, w = route.WorldAt(other, u, v)
        if not w then return false end
        goal = { space = "world", cont = cont, x = w[1], y = w[2], name = name, map = other, mx = u, my = v }
    elseif space == "plan" then
        -- (its floor: the one shown, if its floor is drawn there; else one drawn there; else the one shown)
        local shown = plan.level or 1
        local C = ns.Corridors
        local f = C and C.FloorAt(plan.map, plan.id, u * plan.map.w, v * plan.map.h, shown)
        goal = { space = "plan", id = plan.id, x = u, y = v, f = f or shown, name = name }
        local hu, hv, hf = route.Here()
        if not hu then return false end                -- (you aren't found on the plan yet)
        ctx = { map = plan.map, here = { x = hu, y = hv, f = hf }, now = clock }
    else
        local x, y = P.ToWorld(route.f, u, v)
        goal = { space = "world", cont = route.cont, x = x, y = y, name = name }
        if u >= 0 and u <= 1 and v >= 0 and v <= 1 then goal.map, goal.mx, goal.my = mapID, u, v end
    end
    if ns.Route.Go(goal, ctx) then route.dirty = true route.label = name return true end
    return false
end
-- a zone's map by its name (pasted "/way Feralas 73 63"), among the maps of the world the shown one is
-- in; nil: no such zone (then the words are a name)
function route.ZoneNamed(words)
    if type(words) ~= "string" or not (mapID and C_Map and C_Map.GetMapInfo) then return nil end
    local want = words:lower()
    local info = Call(C_Map.GetMapInfo, mapID)
    if info and type(info.name) == "string" and info.name:lower() == want then return mapID end
    if not C_Map.GetMapChildrenInfo then return nil end
    local top, hops = mapID, 0
    while info and (info.parentMapID or 0) > 0 and hops < 8 do
        top, hops = info.parentMapID, hops + 1
        info = Call(C_Map.GetMapInfo, top)
    end
    local best
    for _, m in ipairs(Call(C_Map.GetMapChildrenInfo, top, nil, true) or {}) do
        if type(m.name) == "string" and m.name:lower() == want then
            if m.mapType == 3 then return m.mapID end          -- (a zone first: Enum.UIMapType.Zone)
            best = best or m.mapID
        end
    end
    return best
end
-- the pad's reticle on its destination (R3 clears it)
function route.OnGoal()
    if not (route.rx and route.goalU and route.space) then return false end
    local gx, gy = At(route.goalU, route.goalV)
    return (gx - route.rx) ^ 2 + (gy - route.ry) ^ 2 <= route.GOAL_HIT ^ 2
end

-- The pad's reticle, as Blizzard's gamepad map: the left stick moves it at the game's map speed
-- (GamepadMapScrollSpeed), the map sliding under it at an edge; the right stick zooms round it
-- (GamepadMapZoomSpeed); it starts in the middle. Every frame while the pad is on the card.
function route.CVar(name, default)
    local v = GetCVar and tonumber((Call(GetCVar, name)))
    return v and v > 0 and v or default
end
function route.Move(dt)
    if source == "dungeonmap" then
        -- (DungeonMap's minimap: no art of ours, no reticle; the right stick zooms it in notches)
        local _, zy = P.Stick(0, route.zy)
        if zy ~= 0 then
            route.notch = (route.notch or 0) + dt
            local dm = DM()
            if route.notch > 0.3 and dm then route.notch = 0 Call(dm.Zoom, zy > 0 and 1 or -1) end
        end
        return
    end
    if not (artW and vW > 0 and vS > 0) then return end
    if not route.rx then
        route.rx, route.ry = vW / 2, vH / 2
        route.speed = route.CVar("GamepadMapScrollSpeed", 400)
        route.zoomRate = route.CVar("GamepadMapZoomSpeed", 1) * 0.9
        route.edge = math.max(14, route.CVar("GamepadMapEdgePanDistance", 24))
    end
    route.rx, route.ry = P.Clamp(route.rx, route.edge, math.max(route.edge, vW - route.edge)),
        P.Clamp(route.ry, route.edge, math.max(route.edge, vH - route.edge))
    local sx, sy = P.Stick(route.sx, route.sy)
    if sx ~= 0 or sy ~= 0 then
        local rx, ry, slideX, slideY = P.Reticle(route.rx, route.ry, sx, sy, route.speed, dt, vW, vH, route.edge)
        route.rx, route.ry = rx, ry
        if slideX ~= 0 or slideY ~= 0 then
            local zx, zy = P.Centre(vW, vH, artW, artH, vS, vL, vT)
            pan = pan or {}
            pan.x, pan.y = zx + slideX / (artW * vS), zy + slideY / (artH * vS)
        end
    end
    local _, zy = P.Stick(0, route.zy)
    if zy ~= 0 then route.ZoomBy(math.exp(zy * route.zoomRate * dt), route.rx, route.ry) end
end
function route.Reticle()
    local r = route.reticle
    if not r then return end
    if not (route.Pad() and route.rx and artW) then
        if r:IsShown() then r:Hide() end
        return
    end
    if r.x ~= route.rx or r.y ~= route.ry then
        r.x, r.y = route.rx, route.ry
        r:ClearAllPoints()
        r:SetPoint("CENTER", view, "TOPLEFT", route.rx, -route.ry)
    end
    if not r:IsShown() then r:Show() end
    -- (R3's word in the legend: Route, or Clear on the destination)
    local on = route.OnGoal()
    if on ~= route.wasOn then
        route.wasOn = on
        if pad and pad.Refresh then Call(pad.Refresh, pad) end
    end
end

local function Layout()
    vW, vH = view:GetWidth() or 0, view:GetHeight() or 0
    -- (OpenMap took its map back: its world map opened)
    if lentTop then
        local om = OM()
        if not (om and om.IsLent and Call(om.IsLent)) or not worldRect then Unlend(true) end
    end
    -- (DungeonMap took its minimap back: its M map opened; else kept to the view's size)
    if mini.held then
        local dm = DM()
        if not (dm and Call(dm.IsLent)) then
            mini.held = nil
            SetLevels(nil)
        elseif mini.w ~= vW or mini.h ~= vH then
            mini.w, mini.h = vW, vH
            Call(dm.Fit)
        end
    end
    if not artW or vW <= 0 or vH <= 0 then
        art:Hide() marks:Hide()
        cx, best, bestName = nil, HOVER, nil
        PlaceLabel()
        return
    end
    art:Show() marks:Show()
    local px, py = You()
    -- (OpenMap's map round the zone: past its edges, out to the whole world, in to the streets)
    local free = lentTop ~= nil
    local zoom = db.zoom
    if free then
        zoom = P.Clamp(zoom, P.WorldZoom(vW, vH, artW, artH, worldRect), P.ZOOM_FREE[2])
    else
        zoom = P.Clamp(zoom, P.ZOOM[1], P.ZOOM[2])
    end
    if pan then
        vS, vL, vT = P.View(vW, vH, artW, artH, zoom, pan.x, pan.y, free)
        -- (kept to where the view could go: a slide back starts at once)
        if not panDrag then pan.x, pan.y = P.Centre(vW, vH, artW, artH, vS, vL, vT) end
    else
        vS, vL, vT = P.View(vW, vH, artW, artH, zoom, px, py, free)
    end
    if vS ~= art.vS then
        art.vS = vS
        art:SetScale(vS)
        dirty.blobs = true
    end
    if art.vL ~= vL or art.vT ~= vT then
        art.vL, art.vT = vL, vT
        art:ClearAllPoints()
        art:SetPoint("TOPLEFT", view, "TOPLEFT", vL / vS, -vT / vS)
    end
    LentView()
    cx, best, bestName = nil, HOVER, nil
    if view:IsMouseOver() and GetCursorPosition then
        local x, y = GetCursorPosition()
        local es = view:GetEffectiveScale()
        cx, cy = x / es - (view:GetLeft() or 0), (view:GetTop() or 0) - y / es
    elseif route.Pad() and route.rx then
        cx, cy = route.rx, route.ry                   -- (the pad's reticle)
    end
    -- the places, then rares, under the quests (none of ours on a dungeon source's map)
    local own = OwnMarks()
    local n = own and DrawPlaces(raresHere, DrawPlaces(placesHere, 0)) or 0
    for i = n + 1, #placeMarks do placeMarks[i]:Hide() end
    DrawBosses()
    -- the quests, as Blizzard's map (and OpenMap's) shows them: its round badge, its "?" where one's done,
    -- its "..." where it's still to do (none while OpenMap's map on the card shows them itself)
    local quests = (omHas.quests or not own) and NO_QUESTS or questsHere
    for i, q in ipairs(quests) do
        local m = questMarks[i]
        if not m then
            m = { badge = marks:CreateTexture(nil, "ARTWORK", nil, 1), state = marks:CreateTexture(nil, "ARTWORK", nil, 2) }
            Look(m.badge, LOOKS.badge)
            questMarks[i] = m
        end
        Look(m.state, q.done and LOOKS.done or LOOKS.todo)
        local vx, vy = At(q.x, q.y)
        if Mark(m.badge, vx, vy) then
            Mark(m.state, vx, vy)
            Near(vx, vy, q.name)
        else
            m.state:Hide()
        end
    end
    for i = #quests + 1, #questMarks do
        local m = questMarks[i]
        m.badge:Hide() m.state:Hide()
    end
    -- your party: quiet dots (none while OpenMap's map on the card shows its own)
    n = 0
    for i = 1, (omHas.group or not own) and 0 or 4 do
        local unit = "party" .. i
        local x, y
        if UnitExists and UnitExists(unit) then x, y = PlayerAt(unit) end
        if x then
            n = n + 1
            local d = partyDots[n]
            if not d then
                d = marks:CreateTexture(nil, "ARTWORK", nil, 3)
                Look(d, LOOKS.party)
                partyDots[n] = d
            end
            d:SetVertexColor(ClassRGB(unit))
            local vx, vy = At(x, y)
            if Mark(d, vx, vy) then Near(vx, vy, UnitName and UnitName(unit)) end
        end
    end
    for i = n + 1, #partyDots do partyDots[i]:Hide() end
    -- you (OpenMap's own arrow instead while its map on the card shows it)
    if px and not omHas.arrow then
        local vx, vy = At(px, py)
        Mark(arrow, vx, vy)
        local facing = GetPlayerFacing and GetPlayerFacing()
        if not facing and source == "dungeonnav" then facing = plan.heading end
        if facing then arrow:SetRotation(facing) end
    else
        arrow:Hide()
    end
    route.Draw(px, py)
    route.Reticle()
    -- (what a right-click or R3 lands on: the mark named, before a circle's name takes the label)
    route.hit, route.hitX, route.hitY = bestName, bestX, bestY
    PlaceLabel()
end

---------------------------------------------------------------------------
-- The lines under the map: opacity, and the share kept while moving
---------------------------------------------------------------------------
local function DrawLine(row)
    local v = db[row.key]
    local f = P.Frac(v, row.lo, row.hi)
    row.flown:SetWidth(math.max(1, LINE_W * f))
    row.bead:ClearAllPoints()
    row.bead:SetPoint("CENTER", row, "LEFT", LABEL_W + LINE_W * f, 0)
    row.value:SetText(P.Percent(v))
end
local function DrawLines() for _, row in ipairs(lines) do DrawLine(row) end end

local function SetValue(row, v)
    db[row.key] = P.Clamp(v, row.lo, row.hi)
    DrawLine(row)
end

local DragLine
local function Line(key, label, range, y)
    local row = CreateFrame("Frame", nil, body)
    row:SetSize(LABEL_W + LINE_W + 44, 16)
    row:SetPoint("TOPLEFT", box, "BOTTOMLEFT", R - 2, y)
    row.key, row.lo, row.hi = key, range[1], range[2]
    -- (pad mode: the line is one stop of the ring, left / right move its bead)
    row.padNudge = function(dir) SetValue(row, db[row.key] + dir * STEP) end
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
    row:EnableMouse(true)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then dragging = self DragLine(self) end
    end)
    row:SetScript("OnMouseUp", function() dragging = nil end)
    row:SetScript("OnHide", function(self) if dragging == self then dragging = nil end end)
    row:SetScript("OnMouseWheel", function(self, delta) SetValue(self, db[self.key] + delta * STEP) end)
    lines[#lines + 1] = row
    DrawLine(row)
    return row
end

DragLine = function(row)
    local x = GetCursorPosition() / row:GetEffectiveScale() - (row:GetLeft() or 0) - LABEL_W
    SetValue(row, P.ValueAt(x, LINE_W, row.lo, row.hi))
end

---------------------------------------------------------------------------
-- Moving and sizing
---------------------------------------------------------------------------
local function Save()
    local point, rel, relPoint, x, y = card:GetPoint(1)
    if point and (rel == nil or rel == UIParent) then
        db.place = { point, relPoint, x, y }
    elseif card:GetLeft() and card:GetTop() then
        local k = card:GetEffectiveScale() / UIParent:GetEffectiveScale()
        db.place = { "TOPLEFT", "BOTTOMLEFT", card:GetLeft() * k, card:GetTop() * k }
    end
    local w, h = P.BoxSize(card:GetWidth(), card:GetHeight())
    db.w, db.h = math.floor(w + 0.5), math.floor(h + 0.5)
end

-- at least the name's band and 140 px of it stay on the screen
local function Clamp()
    local cw, ch = card:GetWidth() or 0, card:GetHeight() or 0
    local side = math.max(0, cw - 140)
    card:SetClampRectInsets(side, -side, 0, math.max(0, ch - TOP - 60))
end

local function Place()
    local cw, ch = P.CardSize(db.w, db.h)
    card:SetSize(cw, ch)
    local p = db.place or { "TOPRIGHT", "TOPRIGHT", -200, -120 }
    card:ClearAllPoints()
    card:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    Clamp()
end

local function StartMove()
    card:StartMoving()
    moving = true
end
local function StopMove()
    if not moving then return end
    moving = false
    card:StopMovingOrSizing()
    Save()
end

local function StartSize(point)
    local cw, ch = P.CardSize(P.MIN_W, P.MIN_H)
    local mw, mh = UIParent:GetWidth() + 2 * PAD, UIParent:GetHeight() + TOP + BARS
    if card.SetResizeBounds then card:SetResizeBounds(cw, ch, mw, mh)
    elseif card.SetMinResize then card:SetMinResize(cw, ch) card:SetMaxResize(mw, mh) end
    card:StartSizing(point)
    sizing = true
end
local function StopSize()
    if not sizing then return end
    sizing = false
    card:StopMovingOrSizing()
    Save()
    Clamp()
end

local function Cursor(on)
    if on then pcall(SetCursor, "UI_RESIZE_CURSOR") else pcall(ResetCursor) end
end

-- One grip sizes the card, both ways: the lower right corner, its catch over the corner (half on the
-- map, half past it). A small triangle of gold beads shows it while the cursor is on the map, as a
-- flight's stops (Passage.lua), brighter while the grip's under the cursor.
local GRIP = 26
local BEADS = { { 1, 1 }, { 2, 1 }, { 1, 2 }, { 3, 1 }, { 2, 2 }, { 1, 3 } }   -- (from the corner inward)
local function Grips()
    grip = CreateFrame("Frame", nil, body)
    grip:SetFrameLevel(body:GetFrameLevel() + 20)
    grip:SetSize(GRIP, GRIP)
    grip:SetPoint("CENTER", box, "BOTTOMRIGHT", -3, 3)
    grip:EnableMouse(true)
    grip:SetScript("OnEnter", function() gripOver = true Cursor(true) end)
    grip:SetScript("OnLeave", function() gripOver = false if not sizing then Cursor(false) end end)
    grip:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then StartSize("BOTTOMRIGHT") end end)
    grip:SetScript("OnMouseUp", function() StopSize() if not gripOver then Cursor(false) end end)
    grip:SetScript("OnHide", function() gripOver = false StopSize() Cursor(false) end)
    hint = CreateFrame("Frame", nil, corners)
    hint:SetAllPoints(box)
    hint:SetAlpha(0)
    for _, b in ipairs(BEADS) do
        local x, y = -(INSET + 4 + (b[1] - 1) * 5), INSET + 4 + (b[2] - 1) * 5
        local under = Tex(hint, "OVERLAY", 5, DISC, DARK, 0.75)
        under:SetSize(6, 6)
        under:SetPoint("CENTER", box, "BOTTOMRIGHT", x, y)
        local bead = Tex(hint, "OVERLAY", 6, DISC, WISE, 1)
        bead:SetSize(3, 3)
        bead:SetPoint("CENTER", box, "BOTTOMRIGHT", x, y)
    end
end

---------------------------------------------------------------------------
-- The source circles: a small round button each at the map's top left, under the zone's name,
-- Blizzard first (the game's WoW mark), then each map addon that can draw here (its own icon),
-- in a row; none when no addon can. The one on the card has a thick gold ring, the others a thin
-- brass one. Quiet, brighter while the cursor's on the card; hover one: its name, under the row.
---------------------------------------------------------------------------
function dots.Circle(i)
    local b = dots.list[i]
    if b then return b end
    local D = DOTS.size
    b = CreateFrame("Button", nil, dots.frame)
    b:SetSize(D, D)
    b:SetPoint("TOPLEFT", dots.frame, "TOPLEFT", (i - 1) * (D + DOTS.gap), 0)
    b.cx = DOTS.x + (i - 1) * (D + DOTS.gap) + D / 2            -- (its centre in the view, for its name)
    b.ring = Tex(b, "ARTWORK", 0, DISC, BRASS, 1)
    b.ring:SetAllPoints(b)
    b.fill = Tex(b, "ARTWORK", 1, DISC, DARK, 1)
    b.fill:SetPoint("CENTER")
    b.icon = b:CreateTexture(nil, "ARTWORK", nil, 2)
    b.icon:SetSize(D - 6, D - 6)
    b.icon:SetPoint("CENTER")
    -- (a square icon cut round)
    local mask = b.CreateMaskTexture and b:CreateMaskTexture()
    if mask and mask.SetTexture then
        mask:SetTexture(DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(b.icon)
        pcall(b.icon.AddMaskTexture, b.icon, mask)
    end
    b.letter = b:CreateFontString(nil, "OVERLAY")
    Ink(b.letter, TITLE_FONT, 12, PARCHMENT)
    b.letter:SetJustifyH("CENTER")
    b.letter:SetPoint("CENTER", 0, 0)
    b:SetScript("OnEnter", function(self) dots.over = self end)
    b:SetScript("OnLeave", function(self) if dots.over == self then dots.over = nil end end)
    b:SetScript("OnHide", function(self) if dots.over == self then dots.over = nil end end)
    -- (the one on the card again: its next floor)
    b:SetScript("OnClick", function(self)
        if self.key == source and floors.Step(1) then return end
        API.SetSource(self.key)
    end)
    b.padTip = function(self, shown) dots.tip = shown and self or nil end     -- (the ring on it: its name)
    dots.list[i] = b
    return b
end

-- Blizzard's: the game's WoW mark (its Battle.net client icon); an addon's: its own icon (its TOC)
function dots.Icon(b, key)
    local s = SOURCES[key]
    b.letter:SetText("")
    b.icon:Show()
    if key == "blizzard" then
        local atlas = Atlas("Battlenet-ClientIcon-WoW") or Atlas("UI-ChatIcon-WoW")
        if atlas then b.icon:SetAtlas(atlas) b.icon:SetTexCoord(0, 1, 0, 1)
        else b.icon:Hide() b.letter:SetText("W") end
        return
    end
    local file = C_AddOns and C_AddOns.GetAddOnMetadata and Call(C_AddOns.GetAddOnMetadata, s.addon, "IconTexture")
    b.icon:SetTexture(file or s.icon)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

function dots.Ring(b, active)
    local c = active and WISE or BRASS
    b.ring:SetVertexColor(c[1], c[2], c[3], active and 1 or 0.7)
    local inner = active and DOTS.size - 4 or DOTS.size - 2     -- (the ring: 2 px gold, or 1 px brass)
    b.fill:SetSize(inner, inner)
end

-- The row as it should be now (P.Shown): drawn again only when it changes
function dots.Draw()
    local keys = P.Shown(Available)
    local sig = table.concat(keys, " ") .. ">" .. source
    if dots.sig == sig then return end
    dots.sig = sig
    for i, key in ipairs(keys) do
        local b = dots.Circle(i)
        if b.key ~= key then
            b.key, b.name = key, SOURCES[key].name
            dots.Icon(b, key)
        end
        dots.Ring(b, key == source)
        b:Show()
    end
    for i = #keys + 1, #dots.list do dots.list[i]:Hide() end
    if #keys > 0 then dots.frame:Show() else dots.frame:Hide() end
    if pad then pad:Refresh() end
end
-- the circle of the source on the card (the pad's ring starts there)
function dots.Active()
    for _, b in ipairs(dots.list) do
        if b:IsShown() and b.key == source then return b end
    end
    return nil
end

---------------------------------------------------------------------------
-- Pad mode: MimezuPad's ring on the circles and the lines, on a frame of the card's shown only while
-- it's on (the library's stack takes the most recently shown attached window; hiding it lets go).
-- D-pad: between them (left / right on a line move its bead); A picks; B gives the pad back; L1 / R1
-- step the map; L2 / R2 zoom. The sticks, as on Blizzard's gamepad map: the left moves a reticle, the right
-- zooms round it; R3 sets the route to the reticle (on its destination: clears it). Out of combat (the
-- library's rule; the sticks go back to the game in a fight). Asked
-- for by Focus UI (below), the "pad" binding or /fmap pad; opening the card never takes it.
---------------------------------------------------------------------------
local ZOOM_KEYS = { PADLTRIGGER = -1, PADRTRIGGER = 1 }
local function PadOn() return padFrame ~= nil and padFrame:IsShown() end

-- a notch in or out (the wheel, L2 / R2): the zoom shown goes on from there, within what the map
-- round the zone allows; the minimap on the card zooms itself
local function Zoom(delta)
    if source == "dungeonmap" then
        local dm = DM()
        if dm then Call(dm.Zoom, delta) end
        return
    end
    route.ZoomBy(delta > 0 and ZOOM_STEP or 1 / ZOOM_STEP)
end
-- the zoom times k, within what the map round the zone allows; round the view's point (rx, ry: the
-- pad's reticle) if given, else its centre
function route.ZoomBy(k, rx, ry)
    local lo, hi = P.ZOOM[1], P.ZOOM[2]
    if lentTop then lo, hi = P.WorldZoom(vW, vH, artW or 1, artH or 1, worldRect), P.ZOOM_FREE[2] end
    local was = P.Clamp(db.zoom, lo, hi)
    db.zoom = P.Clamp(was * k, lo, hi)
    if not (rx and artW and vS > 0) or db.zoom == was then return end
    local s1 = vS * db.zoom / was
    local x, y = P.ZoomAround(vW, vH, artW, artH, vS, vL, vT, s1, rx, ry)
    pan = pan or {}
    pan.x, pan.y = x, y
end

-- the sticks taken by their frame: once, out of a fight (the card first opened in one: after it)
function route.ArmSticks()
    local sticks = route.sticks
    if route.sticksArmed or not (sticks and sticks.EnableGamePadStick) or Fighting() then return end
    route.sticksArmed = true
    pcall(sticks.EnableGamePadStick, sticks, true)
    pcall(sticks.SetPropagateKeyboardInput, sticks, false)   -- (the sticks not passed on to the game)
end

local function BuildPad()
    padFrame = CreateFrame("Frame", nil, card)
    padFrame:SetAllPoints(card)
    padFrame:Hide()
    -- the sticks while the pad is on the card, as on Blizzard's gamepad map: the left moves the reticle,
    -- the right zooms; taken from the game (you don't walk, the camera stays) only then, and never in a
    -- fight (hidden then: Hide is allowed in combat, input changes aren't)
    local sticks = CreateFrame("Frame", nil, padFrame)
    route.sticks = sticks
    if sticks.EnableGamePadStick then
        sticks:SetScript("OnGamePadStick", function(_, stick, x, y)
            if stick == "Left" or stick == "Movement" then route.sx, route.sy = x or 0, y or 0
            elseif stick == "Right" or stick == "Camera" then route.zy = y or 0 end
        end)
    end
    route.ArmSticks()
    sticks:SetScript("OnHide", function() route.sx, route.sy, route.zy = 0, 0, 0 end)
    -- (R3 in the legend: the card's own; the press itself is ours, in own below)
    card.padSwitch = function() end
    local lib = rawget(_G, "MimezuPad")
    if not (type(lib) == "table" and type(lib.Attach) == "function") then return end
    pad = lib.Attach(padFrame, {
        controls = function()
            local out = {}
            for _, b in ipairs(dots.list) do if b:IsShown() then out[#out + 1] = b end end
            for _, row in ipairs(lines) do out[#out + 1] = row end
            return out
        end,
        first = dots.Active,
        tabs = function(dir) API.Next(dir) end,
        -- (the zoom in own: the focus stays where it is; groups and hasGroups put L2 / R2 in the legend)
        own = function(button)
            -- (R3: the route to the reticle, or cleared on its destination)
            if button == "PADRSTICK" then
                if route.rx then route.At(route.rx, route.ry) end
                return true
            end
            local dir = ZOOM_KEYS[button]
            if not dir then return false end
            Zoom(dir)
            return true
        end,
        groups = function() return false end,
        hasGroups = function() return true end,
        close = function() API.Pad(false) end,
        footer = { card, "BOTTOMLEFT", PAD + R - 2, 4 },
        words = function()
            return { PADSHOULDERS = "Map", PADTRIGGERS = "Zoom", PADRSTICK = route.OnGoal() and "Clear" or "Route" }
        end,
    })
end

---------------------------------------------------------------------------
-- Pasted coordinates: Ctrl+V on the card ("73, 63", "/way Feralas 73 63 Writhing Deep") sets the route
-- there, as a right-click or R3 on that spot (route.To). The keyboard's Ctrl, pressed with the mouse
-- on the card or the pad on it, focuses a hidden edit box until Ctrl is let go, so the V lands in it.
-- Nothing else of the keyboard is taken: the key frame passes every key on (set before its keyboard
-- is enabled, out of combat only), and a fight takes nothing at all.
---------------------------------------------------------------------------
local paste = {}
function paste.Take(text)
    local x, y, before, after = P.Coords(text)
    if not x then print("|cfff5cc6bFloating Map|r no coordinates") return false end
    local zone = before and route.ZoneNamed(before)
    if route.To(x / 100, y / 100, after or (not zone and before) or nil, zone) then return true end
    print("|cfff5cc6bFloating Map|r no route here")
    return false
end
function paste.Arm()
    if paste.armed or not card or Fighting() then return end
    paste.armed = true
    local keys = CreateFrame("Frame", nil, card)
    if not (keys.SetPropagateKeyboardInput and keys.EnableKeyboard) then return end
    if not pcall(keys.SetPropagateKeyboardInput, keys, true) then return end
    local box = CreateFrame("EditBox", nil, card)
    paste.box = box
    box:SetAutoFocus(false)
    if ChatFontNormal then box:SetFontObject(ChatFontNormal) end
    box:SetSize(1, 1)
    box:SetPoint("TOPLEFT", card, "TOPLEFT")
    box:SetAlpha(0)
    box:EnableMouse(false)
    box:SetMaxLetters(255)
    box:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        if not text or text == "" then return end
        self:SetText("")
        self:ClearFocus()
        paste.Take(text)
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", function(self) self:SetScript("OnUpdate", nil) end)
    local function Held(self) if Fighting() or not (IsControlKeyDown and IsControlKeyDown()) then self:ClearFocus() end end
    keys:SetScript("OnKeyDown", function(_, key)
        if (key == "LCTRL" or key == "RCTRL") and not Fighting() and not box:HasFocus()
            and (card:IsMouseOver() or PadOn()) then
            box:SetFocus()
            box:SetScript("OnUpdate", Held)
        end
    end)
    pcall(keys.EnableKeyboard, keys, true)
end

---------------------------------------------------------------------------
-- Focus UI (Blizzard's TOGGLEUIFOCUS binding) on the card: with the card open and no window of the
-- game's to focus, it puts the pad on the card, and takes it off again. Read only: a post-hook on
-- the gamepad focus manager's ToggleUIFocus (hooksecurefunc; nothing of Blizzard's written, no
-- panel code called: GamepadCompanion/docs/PAD-HANDBACK-TAINT.md). The game focusing a window of
-- its own (Focus UI with one open, or a window opening focused) takes the pad off the card.
---------------------------------------------------------------------------
local Focus = { hooked = false }
function Focus.Manager()
    local gm = rawget(_G, "GamepadMode")
    local m = type(gm) == "table" and gm.FrameControlsManager
    return type(m) == "table" and m or nil
end
function Focus.Toggled()
    local m = Focus.Manager()
    if not m then return end
    if m.isUIFocused then API.Pad(false) return end                 -- (a window of the game's has it)
    if Fighting() then return end
    local shown = type(m.shownFrames) == "table" and #m.shownFrames or 0
    if shown > 0 then API.Pad(false) return end                      -- (the game let go of its window: so do we)
    if not API.IsShown() then return end
    API.Pad(not PadOn())
    -- (the game just said "No interface frame to focus!": not so. UIErrorsFrame:Clear is a widget
    -- method, nothing of Blizzard's Lua is written)
    local errors = rawget(_G, "UIErrorsFrame")
    if errors and type(errors.Clear) == "function" then pcall(errors.Clear, errors) end
end
function Focus.Hook()
    if Focus.hooked or type(hooksecurefunc) ~= "function" then return end
    local m = Focus.Manager()
    if not (m and type(m.ToggleUIFocus) == "function") then return end
    Focus.hooked = true
    hooksecurefunc(m, "ToggleUIFocus", Focus.Toggled)
    for _, name in ipairs({ "SetUIFocusState", "FrameShown" }) do
        if type(m[name]) == "function" then
            hooksecurefunc(m, name, function(self) if self.isUIFocused and PadOn() then API.Pad(false) end end)
        end
    end
end

---------------------------------------------------------------------------
-- The card
---------------------------------------------------------------------------
local function IsMoving()
    if IsPlayerMoving then return IsPlayerMoving() end
    return GetUnitSpeed and (GetUnitSpeed("player") or 0) > 0
end

local since, lendWait = 0, 0
local linesShown = true              -- (the lines' fade and glow run only while they show)
-- (trace, 2026-12-01: the minimap's arrows blinked in City of Dalaran, not in Uldaman, same code.
-- Every 15 s while the card runs DungeonNav's locator: its pin switches, readings and losses since
-- the last line, a fix or not, indoors or not. FloatingMapDB.locTrace, the last 300 lines.)
local locTrace = { at = 0 }
local function TraceLocator()
    local loc = rawget(_G, "DungeonNavLocator")
    if not (db and type(loc) == "table" and Call(loc.IsRunning)) then locTrace.last = nil return end
    local ok, s = pcall(loc.Stats)
    if not (ok and type(s) == "table") then return end
    local last = locTrace.last
    if last and last.start == s.start and (s.seconds or 0) - last.seconds < 15 then return end
    local base = (last and last.start == s.start) and last or { switches = 0, readings = 0, lost = 0, seconds = 0 }
    local secs = math.max(0.001, (s.seconds or 0) - base.seconds)
    local x, _, _, _, age = Call(loc.Get)
    local name, kind = GetInstanceInfo and GetInstanceInfo()
    local line = ("%s %s (%s, plan %s) %.0fs: %d switches (%.1f/s), %d readings, %d lost; fix %s; %s; tracked %s"):format(
        date("%H:%M:%S"), tostring(name), tostring(kind), tostring(plan.id), secs,
        (s.switches or 0) - base.switches, ((s.switches or 0) - base.switches) / secs,
        (s.readings or 0) - base.readings, (s.lost or 0) - base.lost,
        x and ("%.1fs old"):format(age or 0) or "none", (IsIndoors and IsIndoors()) and "indoors" or "outdoors",
        tostring(C_SuperTrack and C_SuperTrack.GetHighestPrioritySuperTrackingType and C_SuperTrack.GetHighestPrioritySuperTrackingType()))
    db.locTrace = type(db.locTrace) == "table" and db.locTrace or {}
    local t = db.locTrace
    t[#t + 1] = line
    while #t > 300 do table.remove(t, 1) end
    locTrace.last = { start = s.start, switches = s.switches or 0, readings = s.readings or 0, lost = s.lost or 0, seconds = s.seconds or 0 }
end

local function Tick(_, dt)
    clock = clock + dt
    since = since + dt
    if dirty.zone or dirty.map or dirty.quests or dirty.blobs or dirty.places or dirty.rares then Refresh() end
    -- (DungeonNav's locator: paused under a tooltip; going again after, or after its window closed)
    if source == "dungeonnav" then Locate(true) end
    -- (the zone can change without an event the card hears: checked now and then; the sources too)
    if since > 1 then
        since = 0
        dirty.zone, dirty.rares = true, true
        Resolve()
        ReadOMKinds()
        TraceLocator()
        route.Second()
    end
    -- (the pad on the card: the reticle and the zoom on the sticks; off: the reticle back in the middle
    -- next time)
    if PadOn() then route.Move(dt) else route.rx = nil end
    route.learnWait = (route.learnWait or 0) + dt
    if route.learnWait > 0.25 then route.learnWait = 0 route.Learn() end
    -- (a lent map, free again: borrowed back)
    lendWait = lendWait + dt
    if lendWait > 0.25 then
        lendWait = 0
        if not lentTop then Lend() end
        if not mini.held then BorrowMinimap() end
    end
    -- a drag inside the map pans it; a few seconds after the cursor leaves the card, it eases back to you
    if panDrag and artW and vS > 0 then
        local x, y = GetCursorPosition()
        local es = view:GetEffectiveScale()
        local nx, ny = P.Pan(panDrag.cx, panDrag.cy, x / es - panDrag.x, panDrag.y - y / es, artW, artH, vS)
        pan = pan or {}
        pan.x, pan.y = nx, ny
    end
    if pan and not panDrag then
        if card:IsMouseOver() or PadOn() then idle = 0 else idle = idle + dt end
        if idle > 3 then
            local px, py = You()
            px, py = px or 0.5, py or 0.5
            pan.x, pan.y = P.Step(pan.x, px, dt, 3), P.Step(pan.y, py, dt, 3)
            if math.abs(pan.x - px) < 0.002 and math.abs(pan.y - py) < 0.002 then pan = nil end
        end
    end
    if dragging then
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then dragging = nil
        else DragLine(dragging) end
    end
    Layout()
    -- (pad mode: as the cursor on it, the lines and circles in reach)
    local hovered = card:IsMouseOver() or dragging ~= nil or moving or sizing or PadOn()
    alpha = P.Step(alpha, P.Target(db.opacity, db.moving, IsMoving(), hovered), dt, 5)
    local a = alpha * (fade:GetAlpha() or 1)
    if a ~= shownAlpha then shownAlpha = a card:SetAlpha(a) end
    barsAlpha = P.Step(barsAlpha, hovered and 1 or 0, dt, hovered and 10 or 4)
    local breath = 0.5 + 0.5 * math.sin(clock * 2.6)
    if barsAlpha > 0.005 or linesShown then
        linesShown = barsAlpha > 0.005
        hint:SetAlpha(barsAlpha * ((gripOver or sizing) and 1 or 0.7))
        dots.frame:SetAlpha(DOTS.quiet + (1 - DOTS.quiet) * barsAlpha)      -- (the circles: quiet, brighter on hover)
        for _, row in ipairs(lines) do
            row:SetAlpha(barsAlpha)
            row.glow:SetSize(12 + 5 * breath, 12 + 5 * breath)
            row.glow:SetAlpha(0.20 + 0.25 * breath)
        end
    end
end

-- the card, its box and the map in it
local function BuildBox()
    card = CreateFrame("Frame", "FloatingMapCard", UIParent)
    card:SetFrameStrata("MEDIUM")
    card:SetToplevel(true)
    card:SetMovable(true)
    card:SetResizable(true)
    card:SetClampedToScreen(true)
    card:EnableMouse(false)
    card:Hide()
    -- (drawn whole, then faded whole: overlaps don't show through at a low opacity; its alpha is the
    -- whole card's: ours times Frame Gambit's)
    if card.SetIsFrameBuffer then pcall(card.SetIsFrameBuffer, card, true) end
    -- Frame Gambit's target (its rules set this alpha; the card reads it)
    fade = CreateFrame("Frame", "FloatingMapFade", card)
    fade:SetAllPoints(card)
    fade:EnableMouse(false)
    body = CreateFrame("Frame", nil, card)
    body:SetAllPoints(card)
    box = CreateFrame("Frame", nil, body)
    box:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -TOP)
    box:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -PAD, PAD + BARS)
    -- the shadow, the brass rim, the dark box
    Shadow(body, box)
    RoundRect(body, box, "BACKGROUND", 0, 0, R, BRASS, 0.95)
    RoundRect(body, box, "BACKGROUND", 1, RIM, R - RIM, DARK, 1)
    -- the map, clipped to the box (inset), its corners rounded over it
    view = CreateFrame("Frame", nil, box)
    view:SetPoint("TOPLEFT", box, "TOPLEFT", INSET, -INSET)
    view:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -INSET, INSET)
    view:SetClipsChildren(true)
    view:EnableMouse(true)
    view:EnableMouseWheel(true)
    -- a drag inside pans the map (only the name's band moves the card)
    view:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or not artW or vS <= 0 then return end
        local x, y = GetCursorPosition()
        local es = self:GetEffectiveScale()
        local zx, zy = P.Centre(vW, vH, artW, artH, vS, vL, vT)
        panDrag = { x = x / es, y = y / es, cx = zx, cy = zy }
        idle = 0
    end)
    view:SetScript("OnMouseUp", function(self, button)
        panDrag = nil
        -- (a right-click: the route to here, or cleared on its destination)
        if button == "RightButton" and GetCursorPosition then
            local x, y = GetCursorPosition()
            local es = self:GetEffectiveScale()
            route.At(x / es - (self:GetLeft() or 0), (self:GetTop() or 0) - y / es)
        end
    end)
    view:SetScript("OnHide", function() panDrag = nil end)
    view:SetScript("OnMouseWheel", function(_, delta) Zoom(delta) end)
    art = CreateFrame("Frame", nil, view)
    art:SetSize(1, 1)
    local ok, poi = pcall(CreateFrame, "QuestPOIFrame", nil, art)
    if ok and poi then
        blob = poi
        blob:SetPoint("TOPLEFT", art, "TOPLEFT")
        blob:SetSize(1, 1)
        pcall(function()
            blob:SetFillTexture("Interface\\WorldMap\\UI-QuestBlob-Inside")
            blob:SetBorderTexture("Interface\\WorldMap\\UI-QuestBlob-Outside")
            blob:SetFillAlpha(110)
            blob:SetBorderAlpha(170)
            blob:SetBorderScalar(1.0)
        end)
        if blob.EnableMouse then blob:EnableMouse(false) end
    end
    marks = CreateFrame("Frame", nil, view)
    marks:SetAllPoints(view)
    marks:SetFrameLevel(art:GetFrameLevel() + 10)
    arrow = marks:CreateTexture(nil, "OVERLAY", nil, 7)
    -- (Blizzard's map arrow, as OpenMap's; the minimap's on a client without it)
    if Atlas("UI-WorldMapArrow") then
        arrow:SetAtlas("UI-WorldMapArrow")
        arrow:SetSize(28, 28)
    else
        arrow:SetTexture(ARROW)
        arrow:SetSize(22, 22)
    end
    -- the route: its lines on the art (over the quest areas, under the marks), its destination with the
    -- marks; the pad's reticle over them (Blizzard's gamepad map's own: a gold diamond on a dark one,
    -- coming in as its does)
    route.layer = CreateFrame("Frame", nil, art)
    route.layer:SetPoint("TOPLEFT", art, "TOPLEFT")
    route.layer:SetSize(1, 1)
    route.layer:SetFrameLevel(art:GetFrameLevel() + 2)
    route.goal = marks:CreateTexture(nil, "ARTWORK", nil, 7)
    Look(route.goal, LOOKS.goal)
    route.goal:SetVertexColor(1, 0.85, 0.3)
    route.goal:Hide()
    local r = CreateFrame("Frame", nil, marks)
    r:SetSize(38, 38)
    r:SetFrameLevel(marks:GetFrameLevel() + 4)
    r:Hide()
    for i, size in ipairs({ 38, 35 }) do
        local t = r:CreateTexture(nil, "OVERLAY", nil, i)
        t:SetPoint("CENTER")
        if Atlas("gamepad-mapquestlog-cursor-diamond-gold") then
            t:SetAtlas("gamepad-mapquestlog-cursor-diamond-gold")
        else
            t:SetTexture("Interface\\Minimap\\Ping\\ping4")
        end
        t:SetSize(size, size)
        if i == 1 then t:SetVertexColor(0, 0, 0, 1) end
    end
    local intro = r.CreateAnimationGroup and r:CreateAnimationGroup()
    if intro then
        local a = intro:CreateAnimation("Alpha")
        pcall(a.SetFromAlpha, a, 0) pcall(a.SetToAlpha, a, 1) pcall(a.SetDuration, a, 0.25)
        local s = intro:CreateAnimation("Scale")
        if not pcall(s.SetScaleFrom, s, 1.5, 1.5) then pcall(s.SetFromScale, s, 1.5, 1.5) end
        if not pcall(s.SetScaleTo, s, 1, 1) then pcall(s.SetToScale, s, 1, 1) end
        pcall(s.SetDuration, s, 0.25) pcall(s.SetSmoothing, s, "IN")
        r:SetScript("OnShow", function() intro:Stop() intro:Play() end)
    end
    route.reticle = r
    corners = CreateFrame("Frame", nil, box)
    corners:SetAllPoints(box)
    corners:SetFrameLevel(marks:GetFrameLevel() + 5)
    levels = { art = art:GetFrameLevel(), marks = marks:GetFrameLevel(), corners = corners:GetFrameLevel() }
    local r = R - INSET
    for corner, s in pairs(SIGN) do
        local t = Tex(corners, "OVERLAY", 7, CORNER, DARK, 1)
        local l, rr, tt, b = 0, 1, 0, 1
        if s[1] < 0 then l, rr = 1, 0 end
        if s[2] > 0 then tt, b = 1, 0 end
        t:SetTexCoord(l, rr, tt, b)
        t:SetSize(r, r)
        t:SetPoint(corner, box, corner, s[1] * INSET, s[2] * INSET)
    end
    -- the name of what's under the cursor (over the map, over a lent map's frames: on corners)
    label = corners:CreateFontString(nil, "OVERLAY")
    Ink(label, BODY_FONT, 11, PARCHMENT)
    label:Hide()
    -- the source circles, in a row at the map's top left (over a lent map too)
    dots.frame = CreateFrame("Frame", nil, corners)
    dots.frame:SetSize(4 * (DOTS.size + DOTS.gap), DOTS.size)
    dots.frame:SetPoint("TOPLEFT", view, "TOPLEFT", DOTS.x, -DOTS.y)
    dots.frame:SetAlpha(DOTS.quiet)
    dots.frame:Hide()
end

-- the name's band above, the lines under the map, the grip, the pad
local function Build()
    BuildBox()
    -- the zone's name; its band moves the card too
    card.title = body:CreateFontString(nil, "OVERLAY")
    Ink(card.title, TITLE_FONT, 18, PARCHMENT)
    card.title:SetPoint("BOTTOMLEFT", box, "TOPLEFT", R - 2, 7)
    card.title:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -R, 7)
    local handle = CreateFrame("Frame", nil, body)
    handle:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, 0)
    handle:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -R, 2)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", StartMove)
    handle:SetScript("OnDragStop", StopMove)
    Line("opacity", "Opacity", P.OPACITY, -6)
    Line("moving", "Moving", P.MOVING, -22)
    for _, row in ipairs(lines) do row:SetAlpha(0) end
    Grips()
    levels.grip = grip:GetFrameLevel()
    BuildPad()
    paste.Arm()
    card:SetScript("OnUpdate", Tick)
    card:SetScript("OnHide", function() StopMove() StopSize() panDrag = nil end)
    Place()
end

---------------------------------------------------------------------------
-- Open and close
---------------------------------------------------------------------------
function API.IsShown() return card and card:IsShown() or false end
function API.Show()
    if not card then Build() end
    -- (the zone checked, not drawn again: unchanged, nothing's done; OpenMap's map, kept while the card
    -- was closed, is still there, or borrowed now, before the first frame)
    dirty.zone, dirty.quests, dirty.places, dirty.rares = true, true, true, true
    Refresh()
    if lentTop then
        local om = OM()
        if not (om and om.IsLent and Call(om.IsLent)) then Unlend(false) end   -- (taken back meanwhile: borrowed again)
    end
    if not lentTop then Lend() end
    alpha = db.opacity
    shownAlpha = alpha * (fade:GetAlpha() or 1)
    card:SetAlpha(shownAlpha)
    card:Show()
    db.shown = true
    BorrowMinimap()
    if source == "dungeonnav" then Locate(true) end
end
-- (OpenMap's map stays borrowed while the card is closed, hidden with it, so it opens at once; the
-- world map opening takes it back as ever. The minimap goes home, the locator stops, the pad lets go.)
function API.Hide()
    pan, panDrag = nil, nil
    if padFrame then padFrame:Hide() end
    ReturnMinimap()
    if card then card:Hide() end
    Locate(false)
    db.shown = false
end
function API.Toggle() if API.IsShown() then API.Hide() else API.Show() end end

-- the map on the card: a key of SOURCES ("blizzard", "openmap", "dungeonmap", "dungeonnav"), the choice
-- for here (outdoors: Blizzard or OpenMap). A source that can't draw here falls back (P.Source)
function API.SetSource(key)
    if not SOURCES[key] then return end
    if Inside() then db.sourceIn = key
    elseif P.OUTDOORS[key] then db.source = key
    else return end
    if card then Resolve() end
end
function API.Source() return source end
-- the next circle (dir 1 / -1), round the row; nothing with no circles
function API.Next(dir)
    local key = P.Next(P.Shown(Available), source, dir)
    if key then API.SetSource(key) end
end
-- pad mode on (the card opened if closed), off, or the other way (nil)
function API.Pad(on)
    if on == nil then on = not PadOn() end
    if not on then
        if padFrame then padFrame:Hide() end
        return
    end
    if not API.IsShown() then API.Show() end
    if not pad or PadOn() then return end
    barsAlpha = 1                     -- (the lines in the ring's reach at once)
    padFrame:Show()
end
function API.PadOn() return PadOn() end

function FloatingMap_Toggle() API.Toggle() end
function FloatingMap_Pad() API.Pad() end
function FloatingMap_Next() API.Next(1) end

BINDING_HEADER_FLOATINGMAP = "Floating Map"
_G["BINDING_NAME_FLOATINGMAP_TOGGLE"] = "Floating map"
_G["BINDING_NAME_FLOATINGMAP_PAD"] = "Floating map: pad"
_G["BINDING_NAME_FLOATINGMAP_NEXT"] = "Floating map: next map"

SLASH_FLOATINGMAP1 = "/fmap"
SLASH_FLOATINGMAP2 = "/floatingmap"
SlashCmdList.FLOATINGMAP = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "reset" then
        for _, k in ipairs({ "w", "h", "place", "opacity", "moving", "zoom" }) do db[k] = P.DEFAULTS[k] end
        if card then Place() DrawLines() end
        print("|cfff5cc6bFloating Map|r reset")
    elseif msg == "pad" then
        API.Pad()
    elseif msg == "next" then
        API.Next(1)
    elseif msg == "why" then
        print(("|cfff5cc6bFloating Map|r %s on the card. OpenMap: %s. DungeonMap: %s. Focus UI: %s."):format(
            SOURCES[source].name, lentTop and "on the card" or why, mini.held and "on the card" or mini.why,
            Focus.hooked and "hooked" or "not hooked"))
    else
        API.Toggle()
    end
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("ZONE_CHANGED")
events:RegisterEvent("ZONE_CHANGED_INDOORS")
events:RegisterEvent("NEW_WMO_CHUNK")
events:RegisterEvent("QUEST_LOG_UPDATE")
events:RegisterEvent("MAP_EXPLORATION_UPDATED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
-- (the places' own events: any this client hasn't got is skipped; the places are read again
-- with the zone anyway)
local PLACE_EVENTS = { "TAXI_NODE_STATUS_CHANGED", "AREA_POIS_UPDATED", "QUESTLINE_UPDATE", "USER_WAYPOINT_UPDATED",
    "SUPER_TRACKING_CHANGED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "CORPSE_POSITION_UPDATE" }
local placeEvent = {}
for _, e in ipairs(PLACE_EVENTS) do
    if pcall(events.RegisterEvent, events, e) then placeEvent[e] = true end
end
if pcall(events.RegisterEvent, events, "VIGNETTES_UPDATED") then placeEvent.VIGNETTES_UPDATED = "rares" end
pcall(events.RegisterEvent, events, "CVAR_UPDATE")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        -- (0.1 / 0.2's note of Blizzard's map settings: given back by 0.3 to 0.5, now dropped)
        if type(FloatingMapDB) == "table" then FloatingMapDB.cvars = nil end
        FloatingMapDB = P.Fill(FloatingMapDB)
        db = FloatingMapDB
    elseif event == "PLAYER_LOGIN" then
        Focus.Hook()
        -- (the route changed: drawn again)
        if ns.Travel then ns.Travel.onChange = function() route.dirty = true end end
        if ns.Route then ns.Route.onChange = function() route.dirty = true end end   -- (a dungeon way found)
        if db.shown then API.Show() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if route.sticks then route.sticks:Hide() end     -- (the sticks back to the game for the fight)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if route.sticks then route.sticks:Show() end
        route.ArmSticks()                                -- (the card first opened in a fight: now)
        paste.Arm()
    elseif event == "QUEST_LOG_UPDATE" then
        dirty.quests = true
    elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" or event == "NEW_WMO_CHUNK" then
        dirty.zone = true
    elseif event == "MAP_EXPLORATION_UPDATED" then
        dirty.map = true
    elseif event == "CVAR_UPDATE" then
        if name == "questPOI" or name == "showDungeonEntrancesOnMap" or name == "questPOILocalStory" then
            dirty.quests, dirty.places = true, true
        end
    elseif placeEvent[event] == "rares" then
        dirty.rares = true
    elseif placeEvent[event] then
        dirty.places = true
    else
        if event == "PLAYER_ENTERING_WORLD" then Focus.Hook() end
        dirty.map, dirty.quests, dirty.places, dirty.rares = true, true, true, true
    end
end)
