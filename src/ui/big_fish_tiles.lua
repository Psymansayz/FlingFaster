-- Fills the tile of each big fish near the player in see-through green while catching it would still count as an
-- assist. A hooked big fish is an object in the water, which other players click to help catch it.

local GameIds = require("src/data/game_ids")
local Competition = require("src/game/competition")
local Habitats = require("src/game/habitats")

local BigFishTiles = {}

local SHAPE_PREFIX = "fishflingers_big_fish_"
local MOST_ASSISTS = 6 -- that count in a game
local TILE_RGBA = 0x00FF0070
local FINE_PER_TILE = 512
local FARTHEST = 32 -- tiles: farther than it is worth walking to assist
-- The heights of the water's surface in fine units, from the game's map, as the client only gives the bottom's. The
-- river is as low as the sea.
local SEA_HEIGHT, LAKE_HEIGHT = 32, 960
local HEIGHT_OFFSET = 40 -- fine units above the surface, so the surface doesn't hide the fill

local shown = {} -- by the tile's "x_z", its fill

-- The surface's height at a tile counted from the instance's corner. All the water within these bounds is the lake.
local function surfaceHeight(x, z)
    return x >= 46 and x <= 65 and z >= 53 and z <= 71 and LAKE_HEIGHT or SEA_HEIGHT
end

-- A tile flat on the water, with both sides so it shows from any angle.
local function tileShape(tile)
    local west, south = tile.x * FINE_PER_TILE, tile.z * FINE_PER_TILE
    local east, north = west + FINE_PER_TILE, south + FINE_PER_TILE
    local height = surfaceHeight(tile.x - Habitats.cornerX, tile.z - Habitats.cornerZ) + HEIGHT_OFFSET
    local shape = ShapeData.new()
    shape.positions = { Vector3.new(west, height, south), Vector3.new(east, height, south),
        Vector3.new(east, height, north), Vector3.new(west, height, north) }
    shape.tris = { 0, 1, 2, 0, 2, 3, 2, 1, 0, 3, 2, 0 }
    return shape
end

local function newFill(name, tile)
    local fill = ShapeList.CreateInstance(SHAPE_PREFIX .. name)
    fill.colour = TILE_RGBA
    fill:SetShapeData(tileShape(tile))
    return fill
end

local function assistsLeft()
    local assists = ui.Interfaces:GetComponent(GameIds.totalAssistsText)
    return assists ~= nil and tonumber(assists.content) < MOST_ASSISTS
end

-- Called each tick of a game while the setting is on. Nothing shows while the player has a big fish of their own.
function BigFishTiles.update()
    local present = {}
    if not Competition.bigFishHooked and assistsLeft() then
        local player = Player.GetEntity().coordGrid
        for _, bigFish in ipairs(LocList.ByConfigID(GameIds.bigFishObject)) do
            local tile = bigFish.coordGrid
            if math.abs(tile.x - player.x) <= FARTHEST and math.abs(tile.z - player.z) <= FARTHEST then
                local name = tile.x .. "_" .. tile.z
                present[name] = true
                if shown[name] == nil then shown[name] = newFill(name, tile) end
            end
        end
    end
    for name, fill in pairs(shown) do
        if not present[name] then
            fill:Destroy()
            shown[name] = nil
        end
    end
end

function BigFishTiles.clear()
    for _, fill in pairs(shown) do fill:Destroy() end
    shown = {}
end

return BigFishTiles
