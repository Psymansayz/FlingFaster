-- Fills the tile of each big fish near the player in see-through green while catching it would still count as an
-- assist. A hooked big fish is an object in the water, which other players click to help catch it.

local GameIds = require("src/data/game_ids")
local Competition = require("src/game/competition")

local BigFishTiles = {}

local ENTITY_PREFIX = "fishflingers_big_fish_"
local MOST_ASSISTS = 6 -- that count in a game
local TILE_RGBA = 0x00FF0070
local HALF_TILE = 256 -- fine units
local HEIGHT_OFFSET = 40 -- fine units above the surface, so the surface doesn't hide the fill
local DRAW_DISTANCE = 32 * 512 -- fine units: farther than it is worth walking to assist

local shown = {} -- by the tile's "x_z", its fill

-- A tile round its middle, with both sides so it shows from any angle.
local function tileShape()
    local shape = ShapeData.new()
    shape.positions = { Vector3.new(-HALF_TILE, 0, -HALF_TILE), Vector3.new(HALF_TILE, 0, -HALF_TILE),
        Vector3.new(HALF_TILE, 0, HALF_TILE), Vector3.new(-HALF_TILE, 0, HALF_TILE) }
    shape.tris = { 0, 1, 2, 0, 2, 3, 2, 1, 0, 3, 2, 0 }
    return shape
end

local function newFill(name, tile)
    local fill = ShapeList.CreateEntity(ENTITY_PREFIX .. name)
    fill:SetShapeData(tileShape())
    fill.coordGrid = tile
    fill.alignType = ShapeEntityAlignType.MODEL
    fill.heightOffset = HEIGHT_OFFSET
    fill.colour = TILE_RGBA
    fill:SetDrawDistance(DRAW_DISTANCE)
    return fill
end

local function assistsLeft()
    local assists = ui.Interfaces:GetComponent(GameIds.totalAssistsText)
    return assists ~= nil and (tonumber(assists.content) or 0) < MOST_ASSISTS
end

-- Called each tick of a game while the setting is on. Nothing shows while the player has a big fish of their own.
function BigFishTiles.update()
    local present = {}
    if not Competition.bigFishHooked and assistsLeft() then
        for _, bigFish in ipairs(LocList.ByConfigID(GameIds.bigFishObject)) do
            local tile = bigFish.coordGrid
            local name = tile.x .. "_" .. tile.z
            present[name] = true
            if shown[name] == nil then shown[name] = newFill(name, tile) end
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
