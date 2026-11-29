-- Parked (0.3.0): the card was drawn on Blizzard's own world map (Core.lua, not loaded), and that
-- changed the map with quests and, under the Gamepad UI, tainted the pad's bindings (pad stuck:
-- GamepadCompanion's trace named FloatingMap after the quest log's pad bindings). Nothing of the
-- game's map is touched here. This only gives back the map's own settings the card had changed
-- (miniWorldMap, questLogOpen), once.
local ADDON = ...
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    local db = FloatingMapDB
    if type(db) ~= "table" then return end
    if type(db.cvars) == "table" then
        for k, v in pairs(db.cvars) do
            if (k == "miniWorldMap" or k == "questLogOpen") and v ~= nil then SetCVar(k, v) end
        end
        db.cvars = nil
    end
    db.on = false
end)
