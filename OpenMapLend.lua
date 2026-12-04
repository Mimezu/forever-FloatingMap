-- OpenMap's map on the card, with OpenMap as it ships: nothing in OpenMap changed. Built only from what
-- OpenMap shows other addons as it runs: its namespace (_G.OpenMap), its art's functions on it (MapStitch),
-- its "worldmap" module and OpenMapAPI. While the world map is closed, OpenMap's own frames only (its art,
-- sea chart and icons) are moved onto a canvas of ours inside the card and laid out on the whole world, as
-- OpenMap's own view moves them in a fight (its OwnView.lua). Nothing of Blizzard's map is written; the one
-- hook on it is its OnShow (as OpenMap's own), where the art goes back at once.
-- While lent and seen, kept up as OpenMap keeps them up only with the world map open: your arrow every
-- frame, your group's dots twice a second, the quests after a change. OpenMap's code for those is asked for
-- the length of the call only to act as on its controller view (no Blizzard map underneath).
-- Every step guarded: an OpenMap without one of the parts named here isn't borrowed from (Why() names it),
-- and the card shows Blizzard's art.
-- Not done from here: OpenMap's art built ahead with the Gamepad UI on. Its controller view builds the art
-- as M first opens and refuses to if it's built already (a file-local check), so it waits for that.
--
--   Get() -> this, OpenMap there with the parts it needs (nil: not; Why() says why)
--   LendArt(view, level) -> the top frame level used, or nil and why
--   LentView(u, v, px), ReturnArt(), IsLent(), WorldSize() -> W, H, WorldFromMap(mapID, x, y) -> u, v
--   LentShows(kind) (OpenMap's pin set on, with pins), LentArrow() (OpenMap draws your arrow)
local _, ns = ...

local L = {}
ns.OMLend = L

local KEEP_EVERY = 0.5          -- seconds: your group's dots, as OpenMap's own ticker
local QUEST_GAP = 2             -- seconds between quest readings (one reads every zone over a few frames)
local QUEST_EVENTS = { "QUEST_LOG_UPDATE", "QUEST_POI_UPDATE", "QUEST_WATCH_LIST_CHANGED",
    "SUPER_TRACKING_CHANGED", "QUESTLINE_UPDATE", "CVAR_UPDATE" }
-- the parts of OpenMap's art (OpenMap.MapStitch) a lending needs
local NEEDS = { "IsBuilt", "Size", "Roots", "Rehost", "Layout", "SetShown", "IsShownNow", "SetZoom", "Rect" }

local lent                      -- { view, list, levels, prevHost, wasShown, top }
local canvas                    -- ours, in the borrower's view: OpenMap's frames on it while lent
local hostNow                   -- the map OpenMap's art was last laid out for (its S.Layout, hooked once lent)
local layoutHooked, mapHooked = false, false
local questEvents, questsDirty, questsAt = nil, false, -100
local keepWait = 0              -- (seconds till the group's dots are kept up again)
local arrowAt = {}

-- OpenMap's namespace, its art (MapStitch) and its world map module; nil and why if one isn't there
local function Parts()
    local om = rawget(_G, "OpenMap")
    if type(om) ~= "table" then return nil, "OpenMap not loaded" end
    local S = om.MapStitch
    if type(S) ~= "table" then return nil, "this OpenMap has no MapStitch" end
    for _, k in ipairs(NEEDS) do
        if type(S[k]) ~= "function" then return nil, "this OpenMap has no MapStitch." .. k end
    end
    local ok, mod = pcall(om.GetModule, om, "worldmap", true)
    if not ok or type(mod) ~= "table" then return nil, "this OpenMap has no worldmap module" end
    return om, S, mod
end

local function Yes(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, ...)
    return ok and v and true or false
end

local function Finite(...)
    for i = 1, select("#", ...) do
        local n = select(i, ...)
        if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then return false end
    end
    return true
end

local function WorldMapOpen()
    local map = rawget(_G, "WorldMapFrame")
    return map ~= nil and Yes(map.IsShown, map)
end

function L.Get() if Parts() then return L end end
function L.Why()
    local om, why = Parts()
    if not om then return why end
end

function L.IsLent() return lent ~= nil end

function L.WorldSize()
    local om, S = Parts()
    if not (om and Yes(S.IsBuilt)) then return end
    return S.Size()
end

-- a point on a uiMap (0..1) on OpenMap's world: its API's, else the same sum from the map's rectangle on
-- its world (its WorldMap.lua's ToWorld)
function L.WorldFromMap(id, x, y)
    local om, S, mod = Parts()
    if not om or type(id) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return end
    local ok, l, r, t, b = pcall(S.Rect, id)
    if not (ok and l and r and t and b) then return end
    local api = rawget(_G, "OpenMapAPI")
    if type(api) == "table" and type(api.WorldFromMap) == "function" and type(mod.ToWorld) == "function" then
        local okA, u, v = pcall(api.WorldFromMap, id, x, y)
        if okA and u and v then return u, v end
    end
    return l + x * (r - l), t + y * (b - t)
end

-- whether OpenMap's own icons of a kind are on its map now (its pin set "quests", "questoffers", "flight",
-- "dungeons", "waypoint", "group" ... on, with pins): the borrower leaves out its own copies of those
function L.LentShows(key)
    local om, S = Parts()
    if not om or type(key) ~= "string" or type(S.GetPinSet) ~= "function" then return false end
    local ok, set = pcall(S.GetPinSet, key)
    if not (ok and type(set) == "table") then return false end
    return (set.on ~= false and set.shownNow ~= false and type(set.pins) == "table" and #set.pins > 0) and true or false
end

-- whether OpenMap draws your arrow on its lent map (as on the world map; not with Your arrow off in OpenMap):
-- the borrower leaves out its own
function L.LentArrow()
    local om, S, mod = Parts()
    if not (lent and om and type(S.SetPlayer) == "function") then return false end
    local db = type(mod.db) == "table" and mod.db or nil
    return not (db and db.playerArrow == false)
end

-- your arrow on the lent map, every frame while it's seen (as OpenMap's controller view): only what changed
local function FollowYou(om, S)
    local Safe = om.Safe
    if type(S.SetPlayer) ~= "function" or type(Safe) ~= "table" or type(Safe.PlayerPos) ~= "function" then return end
    local best, x, y = Safe.PlayerPos()
    local l, r, t, b
    if best and x and y then l, r, t, b = S.Rect(best) end
    if not l then
        if arrowAt.u then arrowAt.u = nil S.SetPlayer(nil) end
        return
    end
    local u, v = l + x * (r - l), t + y * (b - t)
    local facing = type(Safe.Call) == "function" and Safe.Call(rawget(_G, "GetPlayerFacing")) or nil
    if u ~= arrowAt.u or v ~= arrowAt.v or facing ~= arrowAt.f then
        arrowAt.u, arrowAt.v, arrowAt.f = u, v, facing
        S.SetPlayer(u, v, facing)
    end
end

-- OpenMap's code run as on its controller view: no Blizzard map underneath (its HostMap nil), its map on
-- (IsStitched). Put back as it was right after, whatever happens
local function AsOwnMap(mod, fn, ...)
    local host, stitched = rawget(mod, "HostMap"), rawget(mod, "IsStitched")
    mod.HostMap = function() return nil end
    mod.IsStitched = function() return true end
    local ok = pcall(fn, ...)
    mod.HostMap, mod.IsStitched = host, stitched
    return ok
end

-- your group's dots, and the quests after a change (now: just lent)
local function KeepUp(mod, now)
    if type(mod.RefreshGroup) == "function" then AsOwnMap(mod, mod.RefreshGroup) end
    local t = GetTime and GetTime() or 0
    if questsDirty and type(mod.RefreshQuests) == "function" and type(mod.ToWorld) == "function"
        and (now or t - questsAt >= QUEST_GAP) then
        questsDirty, questsAt = false, t
        AsOwnMap(mod, mod.RefreshQuests, mod)
    end
end

local function WatchQuests()
    if questEvents then return end
    questEvents = CreateFrame("Frame")
    for _, e in ipairs(QUEST_EVENTS) do pcall(questEvents.RegisterEvent, questEvents, e) end
    questEvents:SetScript("OnEvent", function(_, event, cvar)
        if event == "CVAR_UPDATE" and cvar ~= "questPOI" then return end
        if lent then questsDirty = true end
    end)
end

local function Canvas()
    if canvas then return canvas end
    canvas = CreateFrame("Frame")
    -- (its OnUpdate runs only while it's seen: the card shown)
    canvas:SetScript("OnUpdate", function(_, elapsed)
        if not lent then return end
        local om, S, mod = Parts()
        if not om then return end
        pcall(FollowYou, om, S)
        keepWait = keepWait - (elapsed or 0)
        if keepWait > 0 then return end
        keepWait = KEEP_EVERY
        KeepUp(mod)
    end)
    return canvas
end

local function CollectFrames(frame, list)
    if not frame then return end
    list[#list + 1] = frame
    for _, child in ipairs({ frame:GetChildren() }) do CollectFrames(child, list) end
end

-- the map OpenMap's art is laid out for before lending (put back after): the whole world on its controller
-- view, else the one Blizzard's map is on
local function HostBefore(S, mod, world)
    if Yes(mod.PadViewOn) then return world end
    if type(mod.HostMap) == "function" then
        local ok, id = pcall(mod.HostMap)
        if ok and type(id) == "number" then return id end
    end
    return hostNow
end

local function PostHook(t, key, fn)
    if hooksecurefunc then hooksecurefunc(t, key, fn) return end
    local orig = t[key]
    t[key] = function(...)
        local a, b, c, d = orig(...)
        fn(...)
        return a, b, c, d
    end
end

function L.ReturnArt()
    if not lent then return end
    local l = lent
    lent = nil
    local om, S = Parts()
    if om then
        local world = S.WORLD or 947
        -- (the world map opened and OpenMap laid its art out for its own map already: left so. Else the map from before)
        local relaid = hostNow ~= world
        local open = WorldMapOpen()
        pcall(S.Rehost, nil)
        if not relaid and l.prevHost and l.prevHost ~= world then pcall(S.Layout, l.prevHost) end
        for _, f in ipairs(l.list) do
            if l.levels[f] then pcall(f.SetFrameLevel, f, l.levels[f]) end   -- (after the move back: a new parent resets levels)
        end
        -- (the world map opening: OpenMap's own code shows the art as it wants it; closed, as it was)
        if not relaid and not open then pcall(S.SetShown, l.wasShown) end
    end
    if canvas then canvas:Hide() end
end

function L.LendArt(view, level)
    if lent then return lent.top end
    if type(view) ~= "table" or type(view.GetWidth) ~= "function" or type(level) ~= "number" then return nil, "no view" end
    local om, S, mod = Parts()
    if not om then return nil, S end
    if not Yes(S.IsBuilt) then
        -- (the Gamepad UI on: OpenMap leaves the world map to Blizzard till its controller view first opens)
        return nil, mod.padWaits and "off in the Gamepad UI" or "not built yet"
    end
    if WorldMapOpen() then return nil, "the world map is open" end
    if Yes(mod.OwnViewOn) or S.rehosted then return nil, "the own view is up" end
    local okR, root, pinRoot, chart = pcall(S.Roots)
    if not (okR and root and pinRoot) then return nil, "no art" end
    local W, H = S.Size()
    if not (Finite(W, H) and W > 0 and H > 0) then return nil, "no world size" end
    local world = S.WORLD or 947
    -- (where OpenMap lays its art out, known from here on: the world map opening relays it for its own map)
    if not layoutHooked then
        layoutHooked = true
        PostHook(S, "Layout", function(id)
            local okL, l = pcall(S.Rect, id)
            if okL and l then hostNow = id end     -- (a map not on its world isn't laid out for)
        end)
    end
    -- (the world map opening takes the art back before anything of OpenMap's lays it out there)
    local map = rawget(_G, "WorldMapFrame")
    if map and not mapHooked and type(map.HookScript) == "function" then
        mapHooked = true
        map:HookScript("OnShow", function() if lent then pcall(L.ReturnArt) end end)
    end
    local c = Canvas()
    c:SetParent(view)
    c:SetFrameLevel(level)
    c:SetSize(W, H)
    c:Show()
    -- every frame's level read first (a new parent resets them), then each lifted by one step, keeping
    -- their order (OpenMap's OwnView.lua's)
    local list, levels = {}, {}
    local tops = { root, pinRoot }
    if chart then table.insert(tops, 1, chart) end
    for _, top in ipairs(tops) do CollectFrames(top, list) end
    local least = math.huge
    for _, f in ipairs(list) do
        levels[f] = f:GetFrameLevel()
        if levels[f] < least then least = levels[f] end
    end
    local prevHost, wasShown = HostBefore(S, mod, world), Yes(S.IsShownNow)
    local step, top = level + 1 - least, level
    -- (all of it or none: a step that fails puts everything back where it was)
    local ok, err = pcall(function()
        S.Rehost(c)
        S.Layout(world)
        hostNow = world
        for _, f in ipairs(list) do
            local l = math.min(9900, levels[f] + step)
            f:SetFrameLevel(l)
            if l > top then top = l end
        end
        S.SetShown(true)
        -- (your arrow: OpenMap's own, kept up here every frame, FollowYou; where you were as the world map
        -- closed: placed afresh next frame)
        arrowAt.u = nil
        if type(S.SetPlayer) == "function" then S.SetPlayer(nil) end
    end)
    if not ok then
        pcall(S.Rehost, nil)
        if prevHost and prevHost ~= world then pcall(S.Layout, prevHost) end
        for _, f in ipairs(list) do if levels[f] then pcall(f.SetFrameLevel, f, levels[f]) end end
        pcall(S.SetShown, wasShown)
        c:Hide()
        return nil, "error: " .. tostring(err)
    end
    lent = { view = view, list = list, levels = levels, prevHost = prevHost, wasShown = wasShown, top = top }
    -- your group and your quests as they are now (OpenMap keeps them up only while the world map is open)
    WatchQuests()
    questsDirty = true
    KeepUp(mod, true)
    keepWait = KEEP_EVERY
    return top
end

-- the world point (u, v) at the view's centre, `px` view px per world unit
function L.LentView(u, v, px)
    if not lent or not Finite(u, v, px) or px <= 0 then return end
    local om, S = Parts()
    if not om then return end
    local W, H = S.Size()
    local vw, vh = lent.view:GetWidth(), lent.view:GetHeight()
    if not (W and vw and vh and vw > 0 and vh > 0) then return end
    canvas:SetScale(px)
    canvas:ClearAllPoints()
    canvas:SetPoint("TOPLEFT", lent.view, "CENTER", -u * W, v * H)   -- (offsets in the canvas's own units)
    -- the layers' fades and the close-up by the zoom (1: the whole world fits the view), as OpenMap's
    -- controller view sets them
    local k = type(om.ClientMaps) == "table" and om.ClientMaps.zoom or 1
    local fit = math.min(vw / W, vh / H)
    local zoom = px / fit
    local dk = fit / math.sqrt(vw * vh / (W * H)) / k
    pcall(S.SetZoom, zoom * dk, px)
    if type(S.SetView) == "function" then
        pcall(S.SetView, u, v, vw / 2 / (W * px), vh / 2 / (H * px), zoom * dk, zoom / k)
    end
end
