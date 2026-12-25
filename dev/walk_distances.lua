-- Development only, for dev/cast_map.lua: the walking distance from every tile of the island to a set of route ends,
-- worked out in one go. The plugin found its routes with this up to 1.0.0. Its src/game/pathfinder.lua now makes a map
-- for each habitat's barrels only, a few tiles at a time.

local IslandTiles = require("src/data/island_tiles")
local WaitingArea = require("src/data/waiting_area")

local WalkDistances = {}

local DIRECTIONS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

local function key(x, z)
    return x .. "," .. z
end

-- Whether someone can stand on the tile: a letter (a habitat's tile) or # (one where Cast fails) on the island's map.
function WalkDistances.isWalkable(x, z)
    local row, column = IslandTiles.rows[IslandTiles.northZ - z + 1], x - IslandTiles.originX + 1
    return row ~= nil and column >= 1 and string.find(string.sub(row, column, column), "^[%a#]") ~= nil
end
local isWalkable = WalkDistances.isWalkable

local function isFenced(x, z)
    return x >= WaitingArea.west and x <= WaitingArea.east and z >= WaitingArea.south and z <= WaitingArea.north
end

local gateDirectionOut = {}
for _, gate in ipairs(WaitingArea.gates) do gateDirectionOut[key(gate[1], gate[2])] = key(gate[3], gate[4]) end

-- Whether the move keeps to one side of the waiting area's fence, or goes straight through a gate.
local function passesFence(x, z, direction)
    local fenced, toX, toZ = isFenced(x, z), x + direction[1], z + direction[2]
    if direction[1] ~= 0 and direction[2] ~= 0 then
        return isFenced(toX, toZ) == fenced and isFenced(toX, z) == fenced and isFenced(x, toZ) == fenced
    end
    if isFenced(toX, toZ) == fenced then return true end
    if fenced then return gateDirectionOut[key(x, z)] == key(direction[1], direction[2]) end
    return gateDirectionOut[key(toX, toZ)] == key(-direction[1], -direction[2])
end

-- Whether a move is legal, crossing no obstacles.
local function canMove(x, z, direction)
    return isWalkable(x + direction[1], z + direction[2]) and passesFence(x, z, direction)
        and (direction[1] == 0 or direction[2] == 0
            or (isWalkable(x + direction[1], z) and isWalkable(x, z + direction[2])))
end

-- The walking distance from each walkable tile to the nearest of the route ends (each { x, z }), by "x,z".
function WalkDistances.mapTo(routeEnds)
    local distances, queue = {}, {}
    for index, tile in ipairs(routeEnds) do distances[key(tile[1], tile[2])], queue[index] = 0, tile end
    local head = 1
    while queue[head] ~= nil do
        local x, z = queue[head][1], queue[head][2]
        local nextDistance = distances[key(x, z)] + 1
        head = head + 1
        for _, direction in ipairs(DIRECTIONS) do
            local toX, toZ = x + direction[1], z + direction[2]
            if distances[key(toX, toZ)] == nil and canMove(x, z, direction) then
                distances[key(toX, toZ)] = nextDistance
                queue[#queue + 1] = { toX, toZ }
            end
        end
    end
    return distances
end

return WalkDistances
