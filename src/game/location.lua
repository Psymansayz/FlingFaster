-- Where the player is: the Fish Flingers waiting area, a game's instance, or elsewhere.
-- While not at Fish Flingers, this is the only check the plugin runs, at load and after each login and world event.

local Location = {}

-- The waiting area is map square 40,55 on level 0, and the competition is an instance copied from it.
local LEVEL = 0
local MAP_SQUARE_X = 40
local MAP_SQUARE_Z = 55

local function isSourceSquare(tile)
    return tile ~= nil and tile.level == LEVEL and tile.mapSquareX == MAP_SQUARE_X and tile.mapSquareZ == MAP_SQUARE_Z
end

-- Whether the player and the game's interfaces are there. While logging in they may not be yet.
function Location.isKnown()
    return Player.IsAvailable() and ui.Interfaces:GetInterface(id.Interface.TOPLEVEL_V2) ~= nil
end

function Location.current()
    local tile = Player.GetEntity().coordGrid
    if not World.IsRegion() then return isSourceSquare(tile) and "lobby" or nil end
    return isSourceSquare(World.GetRegionSourceForCoordGrid(tile)) and "game" or nil
end

return Location
