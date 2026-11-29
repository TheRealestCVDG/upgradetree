-- Universal Auto-Loader for Upgrade Tree Scripts
-- Detects GameId / PlaceId and loads the matching script from GitHub.

local BASE_URL = "https://raw.githubusercontent.com/TheRealestCVDG/upgradetree/main/"

local SCRIPTS = {
    Vibez = {
        file = "vibez_upgrade_autobuyer.lua",
        name = "Vibez's Upgrade Tree",
        gameId = 10300413625,
        placeIds = {
            [119845742952964] = true,
        },
    },
    Uncanny = {
        file = "upgrade_purchaser.lua",
        name = "The Uncanny Upgrade Tree",
        gameId = 10770737890,
        placeIds = {
            [77206854728295] = true,
        },
    },
}

local function resolveTarget()
    local gameId = game.GameId
    local placeId = game.PlaceId
    for _, entry in pairs(SCRIPTS) do
        if (entry.placeIds and entry.placeIds[placeId]) or (entry.gameId and entry.gameId == gameId) then
            return entry
        end
    end
    return nil
end

local target = resolveTarget()
if not target then
    warn(string.format("[UpgradeTreeLoader] Unsupported game (PlaceId=%s, GameId=%s)", tostring(game.PlaceId), tostring(game.GameId)))
    return
end

local url = BASE_URL .. target.file
local okFetch, source = pcall(game.HttpGet, game, url)
if not okFetch or type(source) ~= "string" or source == "" then
    warn(string.format("[UpgradeTreeLoader] Failed to fetch %s (%s): %s", target.name, url, tostring(source)))
    return
end

source = source:gsub("^\239\187\191", "")
local fn, compileErr = loadstring(source)
if type(fn) ~= "function" then
    warn(string.format("[UpgradeTreeLoader] Compile error in %s: %s", target.file, tostring(compileErr)))
    return
end

return fn()
