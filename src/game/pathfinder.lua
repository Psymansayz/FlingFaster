-- Walking routes over the island's walkable tiles. The walking distance from every tile to a set of route ends is
-- worked out once, and a route follows it down to the nearest route end, walking around obstacles.

local IslandTiles = require("src/data/island_tiles")
local Habitats = require("src/game/habitats")
local WaitingArea = require("src/data/waiting_area")

local Pathfinder = {}

-- The 8 directions to a tile's neighbours. Straight ones come first, so where a straight and a diagonal move get
-- equally close, a route takes the straight one.
Pathfinder.DIRECTIONS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local DIRECTIONS = Pathfinder.DIRECTIONS
local WIDTH, HEIGHT = #IslandTiles.rows[1], #IslandTiles.rows
local NO_WALK_DISTANCE = 255 -- the value that indicates a tile is not walkable.
-- A tile's key holds z in its high byte and x in its low one.
local KEY_SHIFT, KEY_X_BITS = 8, 0xFF

function Pathfinder.key(x, z)
    return (z << KEY_SHIFT) | x
end
local key = Pathfinder.key

local function isFenced(x, z)
    return x >= WaitingArea.west and x <= WaitingArea.east and z >= WaitingArea.south and z <= WaitingArea.north
end

local gateDirectionOut = {}
for _, gate in ipairs(WaitingArea.gates) do gateDirectionOut[key(gate[1], gate[2])] = gate[3] .. "," .. gate[4] end

-- Whether the move keeps to one side of the fence, or goes straight through a gate.
local function passesFence(x, z, direction)
    local fenced, toX, toZ = isFenced(x, z), x + direction[1], z + direction[2]
    if direction[1] ~= 0 and direction[2] ~= 0 then
        return isFenced(toX, toZ) == fenced and isFenced(toX, z) == fenced and isFenced(x, toZ) == fenced
    end
    if isFenced(toX, toZ) == fenced then return true end
    if fenced then return gateDirectionOut[key(x, z)] == direction[1] .. "," .. direction[2] end
    return gateDirectionOut[key(toX, toZ)] == -direction[1] .. "," .. -direction[2]
end

-- Whether a move is legal, crossing no obstacles.
local function canMove(x, z, direction)
    return Habitats.isWalkable(x + direction[1], z + direction[2]) and passesFence(x, z, direction)
        and (direction[1] == 0 or direction[2] == 0
            or (Habitats.isWalkable(x + direction[1], z) and Habitats.isWalkable(x, z + direction[2])))
end

-- The distance map: each tile's walking distance as one byte, over the island's tiles row by row from the north.
local function pack(distanceByKey)
    local rows = {}
    for row = 1, HEIGHT do
        local z, bytes = IslandTiles.northZ - row + 1, {}
        for column = 1, WIDTH do
            bytes[column] = distanceByKey[key(IslandTiles.originX + column - 1, z)] or NO_WALK_DISTANCE
        end
        rows[row] = string.char(table.unpack(bytes))
    end
    return table.concat(rows)
end

-- The distance map to the route ends: the walking distance from every walkable tile to the nearest route end.
function Pathfinder.distanceMapTo(routeEnds)
    local distanceByKey, queue = {}, {}
    for index, tileKey in ipairs(routeEnds) do
        distanceByKey[tileKey] = 0
        queue[index] = tileKey
    end
    local head = 1
    while queue[head] ~= nil do
        local tileKey = queue[head]
        head = head + 1
        local x, z, nextDistance = tileKey & KEY_X_BITS, tileKey >> KEY_SHIFT, distanceByKey[tileKey] + 1
        for _, direction in ipairs(DIRECTIONS) do
            local nextKey = key(x + direction[1], z + direction[2])
            if distanceByKey[nextKey] == nil and canMove(x, z, direction) then
                distanceByKey[nextKey] = nextDistance
                queue[#queue + 1] = nextKey
            end
        end
    end
    return pack(distanceByKey)
end

function Pathfinder.walkDistanceAt(distanceMap, x, z)
    local column, row = x - IslandTiles.originX + 1, IslandTiles.northZ - z + 1
    if column < 1 or column > WIDTH or row < 1 or row > HEIGHT then return nil end
    local distance = string.byte(distanceMap, (row - 1) * WIDTH + column)
    return distance ~= NO_WALK_DISTANCE and distance or nil
end
local walkDistanceAt = Pathfinder.walkDistanceAt

-- The tiles from x, z to the nearest of the distance map's route ends.
function Pathfinder.route(distanceMap, x, z)
    local route = { { x, z } }
    local distanceLeft = walkDistanceAt(distanceMap, x, z) or math.huge
    while distanceLeft > 0 do
        local closer = nil
        for _, direction in ipairs(DIRECTIONS) do
            local neighbourDistance = walkDistanceAt(distanceMap, x + direction[1], z + direction[2])
            if neighbourDistance ~= nil and neighbourDistance < distanceLeft and canMove(x, z, direction) then
                distanceLeft, closer = neighbourDistance, direction
            end
        end
        if closer == nil then return nil end
        x, z = x + closer[1], z + closer[2]
        route[#route + 1] = { x, z }
    end
    return route
end

return Pathfinder
