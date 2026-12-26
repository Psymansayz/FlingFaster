-- Walking routes over the island, which is the same in every game: each tile's next step is in src/data/route_steps.lua.

local IslandTiles = require("src/data/island_tiles")
local RouteSteps = require("src/data/route_steps")

local Pathfinder = {}

-- Here a tile is one number, made of its x and z.
local Z_UNIT = 256

function Pathfinder.tileAt(x, z)
    return z * Z_UNIT + x
end

function Pathfinder.position(tile)
    return tile % Z_UNIT, tile // Z_UNIT
end

-- The tiles from this one to the habitat's nearest barrel, or nil where there is no way.
function Pathfinder.route(habitat, tile)
    local rows, route = RouteSteps[habitat], {}
    local x, z = Pathfinder.position(tile)
    local step = nil
    repeat
        route[#route + 1] = z * Z_UNIT + x
        local row, column = rows[IslandTiles.northZ - z + 1], x - IslandTiles.originX + 1
        step = row and tonumber(string.sub(row, column, column)) -- nil at the barrel
        if step ~= nil then x, z = x + (step - 1) % 3 - 1, z + (step - 1) // 3 - 1 end
    until step == nil
    return #route > 1 and route or nil
end

return Pathfinder
