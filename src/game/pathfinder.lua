-- Walking routes over the island's walkable tiles. Each habitat has a map of the walking distance from every tile to
-- its nearest route end, and a route follows it down to there, walking around obstacles.

local IslandTiles = require("src/data/island_tiles")
local WaitingArea = require("src/data/waiting_area")
local Barrels = require("src/data/barrels")
local Tackle = require("src/data/tackle")
local Habitats = require("src/game/habitats")

local Pathfinder = {}

-- Here a tile is one number: its place in the island's rows, joined one after the other. An unwalkable tile between two
-- rows keeps the end of one from being beside the start of the next. A tile left or right of the rows is 0.
local WIDTH = #IslandTiles.rows[1] + 1

function Pathfinder.tileAt(x, z)
    local column = x - IslandTiles.originX + 1
    return column >= 1 and column < WIDTH and (IslandTiles.northZ - z) * WIDTH + column or 0
end
local tileAt = Pathfinder.tileAt

function Pathfinder.position(tile)
    return IslandTiles.originX + (tile - 1) % WIDTH, IslandTiles.northZ - (tile - 1) // WIDTH
end

-- By tile, OPEN or FENCED (inside the waiting area's fence) where it is walkable. Only the gates lead from one to the
-- other: throughGate holds the tile on the gate's other side.
local OPEN, FENCED, FENCED_OBSTACLE = string.byte("o"), string.byte("f"), string.byte("x")
local ground = { string.byte(string.gsub(table.concat(IslandTiles.rows, "."), "[%a#]", "o"), 1, -1) }
for x = WaitingArea.west, WaitingArea.east do
    for z = WaitingArea.south, WaitingArea.north do
        local tile = tileAt(x, z)
        ground[tile] = ground[tile] == OPEN and FENCED or FENCED_OBSTACLE
    end
end
local throughGate = {}
for _, gate in ipairs(WaitingArea.gates) do
    local inside, outside = tileAt(gate[1], gate[2]), tileAt(gate[1] + gate[3], gate[2] + gate[4])
    throughGate[inside], throughGate[outside] = outside, inside
end

-- The steps to a tile's 8 neighbours, as what each adds to the tile. A diagonal step passes between two tiles, which
-- must be walkable too. Straight steps come first, so where a straight and a diagonal one get equally close, a route
-- takes the straight one.
local EAST, WEST, NORTH, SOUTH = 1, -1, -WIDTH, WIDTH
local STEPS = {
    { EAST }, { WEST }, { NORTH }, { SOUTH },
    { NORTH + EAST, NORTH, EAST }, { SOUTH + EAST, SOUTH, EAST },
    { NORTH + WEST, NORTH, WEST }, { SOUTH + WEST, SOUTH, WEST },
}

-- The walkable tiles one step from a tile. Kept while navigation runs, as every map and route needs them again.
local neighbours = {}
local function neighboursOf(tile)
    if neighbours[tile] ~= nil then return neighbours[tile] end
    local found = {}
    local side = (ground[tile] == FENCED or ground[tile] == FENCED_OBSTACLE) and FENCED or OPEN
    for _, step in ipairs(STEPS) do
        local to, passed, alsoPassed = tile + step[1], step[2], step[3]
        if ground[to] == side then
            if passed == nil or (ground[tile + passed] == side and ground[tile + alsoPassed] == side) then
                found[#found + 1] = to
            end
        elseif throughGate[tile] == to then
            found[#found + 1] = to
        end
    end
    neighbours[tile] = found
    return found
end

-- Each habitat's map: the walking distances found so far, the tiles they were found for in that order, and how many of
-- those have passed theirs on to their neighbours.
local maps = {}
local barrelBeside = {} -- by route end, the barrel a route goes on to

function Pathfinder.forgetMaps()
    neighbours, maps, barrelBeside = {}, {}, {}
end

-- Starts the maps at the route ends: the tiles of a habitat beside a barrel. One beside several goes on to the first
-- listed.
function Pathfinder.startMaps()
    for habitat in ipairs(Tackle.HABITATS) do maps[habitat] = { distances = {}, tiles = {}, passedOn = 0 } end
    for _, barrel in ipairs(Barrels) do
        local barrelTile = tileAt(barrel[1], barrel[2])
        for _, step in ipairs(STEPS) do
            local tile = barrelTile + step[1]
            local habitat = Habitats.at(Pathfinder.position(tile))
            if habitat ~= nil and barrelBeside[tile] == nil then
                local map = maps[habitat]
                barrelBeside[tile], map.distances[tile], map.tiles[#map.tiles + 1] = barrelTile, 0, tile
            end
        end
    end
end

-- Goes on making the habitat's map for a number of tiles, as making all of it at once would freeze the game.
-- Returns whether there was any of it left to make.
function Pathfinder.extendMap(habitat, count)
    local map = maps[habitat]
    local distances, tiles, first = map.distances, map.tiles, map.passedOn + 1
    map.passedOn = math.min(map.passedOn + count, #tiles)
    for index = first, map.passedOn do
        local tile = tiles[index]
        local nextDistance = distances[tile] + 1
        for _, neighbour in ipairs(neighboursOf(tile)) do
            if distances[neighbour] == nil then
                distances[neighbour], tiles[#tiles + 1] = nextDistance, neighbour
            end
        end
    end
    return map.passedOn >= first
end

-- The tiles from this one to the habitat's nearest route end and the barrel beside it, or nil while its map hasn't got
-- to the tile. From a tile that isn't walkable in the data, the way goes on from the nearest one beside it.
function Pathfinder.route(habitat, tile)
    local distances, route = maps[habitat].distances, { tile }
    local left = distances[tile] or math.huge
    while left > 0 do
        local nearest = nil
        for _, neighbour in ipairs(neighboursOf(tile)) do
            local distance = distances[neighbour]
            if distance ~= nil and distance < left then nearest, left = neighbour, distance end
        end
        if nearest == nil then return nil end
        tile, route[#route + 1] = nearest, nearest
    end
    route[#route + 1] = barrelBeside[tile]
    return route
end

return Pathfinder
