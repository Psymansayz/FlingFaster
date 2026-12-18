-- Development only: the Cast test's map, worked out from its log lines (in dev/records.db, games 17 to 29: Cast was
-- clicked on tiles in game, and the test, since removed, marked the tiles and logged each click): which habitat
-- Cast fishes from each walkable tile, or that it fails there. dev/tools/export_island_tiles.py writes it into
-- src/data/island_tiles.lua. Nothing here touches the game, so the tool runs it outside the client.
--
-- The test logged a click's heading (a "heading" line) while the player walked, from the clicked tile to where the
-- player was a few tiles from it (3), or when the line went in if that was sooner. A walk stopped sooner by
-- a click elsewhere, as in the first games, is read from its first move. Cast's walk can bend (from the shore north of
-- the east docks it goes west to their way in first), so the move is compared by walking distance. The habitats taken
-- are those with a fishing tile within CAST_RANGE in a straight line (Cast's reach) that the move brought nearer by
-- walking; one the move brought nearer by its full length comes first, then the nearest in a straight line.
--
-- Before any result, some tiles are taken to work for a habitat (safe assumptions): a fishing tile, and a
-- walkable tile within BARREL_RANGE of one of the habitat's barrels, unless these name two habitats. A fishing tile is
-- a walkable tile beside (diagonals too) a habitat's water: unwalked tiles inside its zone, in a patch of at least
-- WATER_TILES (a smaller one is a tree or a rock), or for a tile of the docks' zone, which must be fished from the
-- planks, any unwalked tile. The waiting area's pen always fails: Cast works nowhere in it.
--
-- Two inferences fill in more tiles without a result (patches surrounded by known outcomes). The
-- tiles of Cast's own walk, before its heading was read, lie on the way to the same water, so they are taken to work
-- for the same habitat. A patch of untested tiles (joined, diagonals too) that known outcomes enclose takes them: all
-- of the patch for one outcome, or each tile its nearest known tile's, so a border between outcomes falls halfway (a
-- tile as near two different outcomes is left untested). A small hole beside the patch (fewer than WATER_TILES unwalked
-- tiles, a tree or a rock) doesn't break the enclosure, but water or the island's edge does. Any result of a tile's own
-- replaces an inference.

local Tackle = require("src/data/tackle")
local IslandTiles = require("src/data/island_tiles")
local Pen = require("src/data/waiting_area")
local Barrels = require("src/data/barrels")
local Pathfinder = require("src/game/pathfinder")
local Habitats = require("src/game/habitats")
local DrawnZones = require("dev/drawn_zones")

local CastMap = {}

local FAILED_MESSAGE = "Upon closer inspection"
-- The farthest a habitat's fishing tile is, in tiles each way, for a walk to be taken to head there.
local CAST_RANGE = 6
local BARREL_RANGE = 2 -- tiles each way from a barrel taken to work for its habitat
local WATER_TILES = 5
local SIDE_DIRECTIONS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local results = {} -- by tile key: a habitat's name, "works" or "failed"
local inPen = {} -- the pen's tiles, by key: their result stays "failed"
local caught = {} -- the tiles whose result is a catch's habitat, by key
local inferred = {} -- by key, the habitat a tile on Cast's walk is taken to work for
local fishingHabitats = nil -- by key, the habitat of each fishing tile, made on reset
local fishingDistanceMaps = nil -- by habitat, the distance map to the habitat's fishing tiles
local assumedHabitats = nil -- by key, the habitat's name each tile is taken to work for
local walkableTiles, holeTiles = nil, nil -- by key, the walk map's tiles and its small holes
local lineClick = nil -- while reading lines, the click they are about: its tile and whether it failed

local function setResult(key, result)
    if not inPen[key] then results[key] = result end
end

-- Takes the tiles walked after the first ("walked" lists them from the clicked one) to work for the habitat.
local function inferAlong(walked, habitat)
    local first = true
    for key in string.gmatch(walked, "%-?%d+,%-?%d+") do
        if not first and not inPen[key] then inferred[key] = habitat end
        first = false
    end
end

local function worksUnlessKnown(key)
    if results[key] == nil or results[key] == "failed" then setResult(key, "works") end
end

-- The habitat's name the walk from the tile headed for, from the first tile walked to after it ("walked" lists the
-- tiles from the clicked one), or nil if the move brought no habitat within CAST_RANGE nearer.
local function headingOf(fromKey, walked)
    local fromX, fromZ = string.match(fromKey, "^(%-?%d+),(%-?%d+)$")
    local toX, toZ = string.match(walked, "^%-?%d+,%-?%d+ (%-?%d+),(%-?%d+)")
    if fromX == nil or toX == nil then return nil end
    fromX, fromZ, toX, toZ = tonumber(fromX), tonumber(fromZ), tonumber(toX), tonumber(toZ)
    local nearest = {} -- by habitat, the tiles in a straight line to its nearest fishing tile within CAST_RANGE
    for x = fromX - CAST_RANGE, fromX + CAST_RANGE do
        for z = fromZ - CAST_RANGE, fromZ + CAST_RANGE do
            local habitat, distance = fishingHabitats[x .. "," .. z], math.max(math.abs(x - fromX), math.abs(z - fromZ))
            if habitat ~= nil and (nearest[habitat] == nil or distance < nearest[habitat]) then
                nearest[habitat] = distance
            end
        end
    end
    local moveLength = math.max(math.abs(toX - fromX), math.abs(toZ - fromZ))
    local bestHabitat, bestFull, bestDistance = nil, false, math.huge
    for habitat, distance in pairs(nearest) do
        local distanceMap = fishingDistanceMaps[habitat]
        local fromDistance = Pathfinder.walkDistanceAt(distanceMap, fromX, fromZ)
        local toDistance = Pathfinder.walkDistanceAt(distanceMap, toX, toZ)
        if fromDistance ~= nil and toDistance ~= nil and toDistance < fromDistance then
            local full = fromDistance - toDistance >= moveLength
            if (full and not bestFull) or (full == bestFull and distance < bestDistance) then
                bestHabitat, bestFull, bestDistance = habitat, full, distance
            end
        end
    end
    return bestHabitat and string.lower(Tackle.HABITATS[bestHabitat])
end

-- Works out a tile's result from a logged line ("kind|tile|...", without its "CASTTEST|" tag), read back from the dev
-- records. The first test builds logged no failures of their own but did log the game's messages, and a click that
-- walked or fished counts against an earlier failure. A walk after the line went in where the player stood is the
-- player's own, so it gives no heading.
function CastMap.readLine(line)
    local kind, key, rest = string.match(line, "^(%a+)|([^|]*)|?(.*)$")
    local click = lineClick ~= nil and lineClick.key == key and lineClick or nil
    if kind == "cast" then
        lineClick = { key = key, failed = false, inPlace = rest == "the line already in" }
    elseif kind == "message" and string.find(rest, FAILED_MESSAGE, 1, true) or kind == "failed" then
        setResult(key, "failed")
        caught[key] = nil
        if click ~= nil then click.failed = true end
    elseif kind == "fishing" then
        if click ~= nil and string.match(rest, "at (%-?%d+,%-?%d+)$") == key then click.inPlace = true end
        worksUnlessKnown(key)
    elseif kind == "heading" then
        if click ~= nil then click.headed = true end
        local habitat = string.match(rest, "^(%a+)")
        if habitat ~= "unclear" and not caught[key] then setResult(key, habitat) else worksUnlessKnown(key) end
        if habitat ~= "unclear" then inferAlong(string.match(rest, "walked (.*)$") or "", habitat) end
    elseif kind == "nocatch" and not (click ~= nil and (click.failed or click.headed)) then
        local walked = string.match(rest, "walked (.*)$") or ""
        local habitat = not (click ~= nil and click.inPlace) and headingOf(key, walked)
        if habitat and not caught[key] then setResult(key, habitat) else worksUnlessKnown(key) end
        if habitat then inferAlong(string.match(walked, "^%S+ %S+") or "", habitat) end
    elseif kind == "catch" then
        local habitat = string.match(rest, "^[^|]*|(%a+)")
        if habitat ~= nil then
            setResult(key, string.lower(habitat))
            caught[key] = true
        end
    end
end

local function eachWalkableTile(fn)
    for row, tiles in ipairs(IslandTiles.rows) do
        local z = IslandTiles.northZ - row + 1
        for column = 1, #tiles do
            local x = IslandTiles.originX + column - 1
            if Habitats.isWalkable(x, z) then fn(x, z) end
        end
    end
end

-- The results, then the tiles taken to work from Cast's walks, then each patch of untested tiles (joined, diagonals
-- too) that known outcomes enclose filled in from its nearest known tiles. A small hole beside the patch doesn't break
-- the enclosure.
local function shownResults()
    local shown, seen = {}, {}
    for key, result in pairs(results) do shown[key] = result end
    for key, habitat in pairs(inferred) do shown[key] = shown[key] or habitat end
    eachWalkableTile(function(startX, startZ)
        local start = startX .. "," .. startZ
        if shown[start] ~= nil or seen[start] then return end
        local patch, stack, enclosed, known, knownSeen = {}, { { startX, startZ } }, true, {}, {}
        seen[start] = true
        while #stack > 0 do
            local tile = table.remove(stack)
            patch[#patch + 1] = tile
            for offsetX = -1, 1 do
                for offsetZ = -1, 1 do
                    local x, z = tile[1] + offsetX, tile[2] + offsetZ
                    local near = x .. "," .. z
                    if not walkableTiles[near] then
                        enclosed = enclosed and holeTiles[near] == true
                    elseif shown[near] == nil then
                        if not seen[near] then
                            seen[near] = true
                            stack[#stack + 1] = { x, z }
                        end
                    elseif not knownSeen[near] then
                        knownSeen[near] = true
                        known[#known + 1] = { x, z, shown[near] }
                    end
                end
            end
        end
        if not enclosed then return end
        for _, tile in ipairs(patch) do
            local nearest, nearestDistance, tied = nil, math.huge, false
            for _, other in ipairs(known) do
                local distance = (other[1] - tile[1]) ^ 2 + (other[2] - tile[2]) ^ 2
                if distance < nearestDistance then
                    nearest, nearestDistance, tied = other[3], distance, false
                elseif distance == nearestDistance and other[3] ~= nearest then
                    tied = true
                end
            end
            if not tied then shown[tile[1] .. "," .. tile[2]] = nearest end
        end
    end)
    return shown
end

-- Each habitat's water, by key: the unwalked tiles of a zone in patches (joined side by side) of WATER_TILES or more.
local function findWater(walkable)
    local habitatAt, water = {}, {}
    local west, east = IslandTiles.originX - 1, IslandTiles.originX + #IslandTiles.rows[1]
    local south, north = IslandTiles.northZ - #IslandTiles.rows, IslandTiles.northZ + 1
    for x = west, east do
        for z = south, north do
            if not walkable[x .. "," .. z] then habitatAt[x .. "," .. z] = DrawnZones.at(x, z) end
        end
    end
    local seen = {}
    for start, habitat in pairs(habitatAt) do
        if not seen[start] then
            local patch, stack = {}, { start }
            seen[start] = true
            while #stack > 0 do
                local key = table.remove(stack)
                patch[#patch + 1] = key
                local x, z = string.match(key, "^(%-?%d+),(%-?%d+)$")
                for _, direction in ipairs(SIDE_DIRECTIONS) do
                    local near = (tonumber(x) + direction[1]) .. "," .. (tonumber(z) + direction[2])
                    if habitatAt[near] == habitat and not seen[near] then
                        seen[near] = true
                        stack[#stack + 1] = near
                    end
                end
            end
            if #patch >= WATER_TILES then
                for _, key in ipairs(patch) do water[key] = habitat end
            end
        end
    end
    return water
end

-- The walk map's small holes: unwalked tiles in patches (joined side by side) of fewer than WATER_TILES that don't
-- reach past the walk map, taken as trees and rocks.
local function findHoles(walkable)
    local west, east = IslandTiles.originX - 1, IslandTiles.originX + #IslandTiles.rows[1]
    local south, north = IslandTiles.northZ - #IslandTiles.rows, IslandTiles.northZ + 1
    local holes, seen = {}, {}
    for startX = west, east do
        for startZ = south, north do
            local start = startX .. "," .. startZ
            if not walkable[start] and not seen[start] then
                local patch, stack, outside = {}, { { startX, startZ } }, false
                seen[start] = true
                while #stack > 0 do
                    local tile = table.remove(stack)
                    patch[#patch + 1] = tile[1] .. "," .. tile[2]
                    for _, direction in ipairs(SIDE_DIRECTIONS) do
                        local x, z = tile[1] + direction[1], tile[2] + direction[2]
                        local near = x .. "," .. z
                        if x < west or x > east or z < south or z > north then
                            outside = true
                        elseif not walkable[near] and not seen[near] then
                            seen[near] = true
                            stack[#stack + 1] = { x, z }
                        end
                    end
                end
                if not outside and #patch < WATER_TILES then
                    for _, key in ipairs(patch) do holes[key] = true end
                end
            end
        end
    end
    return holes
end

-- The fishing tiles and the tiles taken to work for a habitat (see the top of the file).
local function findHabitats()
    local walkable = {}
    eachWalkableTile(function(x, z) walkable[x .. "," .. z] = true end)
    walkableTiles, holeTiles = walkable, findHoles(walkable)
    local water = findWater(walkable)
    local barrelHabitats = {}
    for _, barrel in ipairs(Barrels) do
        barrelHabitats[#barrelHabitats + 1] = { barrel[1], barrel[2], DrawnZones.at(barrel[1], barrel[2]) }
    end
    fishingHabitats, assumedHabitats = {}, {}
    eachWalkableTile(function(x, z)
        local key, onDocks = x .. "," .. z, DrawnZones.at(x, z) == Tackle.HABITAT.DOCKS
        local habitats, count = {}, 0
        local function add(habitat)
            if habitat ~= nil and not habitats[habitat] then habitats[habitat], count = true, count + 1 end
        end
        for offsetX = -1, 1 do
            for offsetZ = -1, 1 do
                local near = (x + offsetX) .. "," .. (z + offsetZ)
                add(water[near])
                if onDocks and not walkable[near] then add(Tackle.HABITAT.DOCKS) end
            end
        end
        if count == 1 then fishingHabitats[key] = next(habitats) end
        for _, barrel in ipairs(barrelHabitats) do
            local near = math.abs(barrel[1] - x) <= BARREL_RANGE and math.abs(barrel[2] - z) <= BARREL_RANGE
            if near then add(barrel[3]) end
        end
        if count == 1 then assumedHabitats[key] = string.lower(Tackle.HABITATS[next(habitats)]) end
    end)
    local routeEnds = {}
    for key, habitat in pairs(fishingHabitats) do
        local x, z = string.match(key, "^(%-?%d+),(%-?%d+)$")
        routeEnds[habitat] = routeEnds[habitat] or {}
        routeEnds[habitat][#routeEnds[habitat] + 1] = Pathfinder.key(tonumber(x), tonumber(z))
    end
    fishingDistanceMaps = {}
    for habitat, keys in pairs(routeEnds) do fishingDistanceMaps[habitat] = Pathfinder.distanceMapTo(keys) end
end

-- Starts the map afresh: the assumptions and the pen, before any line is read.
function CastMap.reset()
    findHabitats()
    results, inPen, caught, inferred, lineClick = {}, {}, {}, {}, nil
    for key, habitat in pairs(assumedHabitats) do results[key] = habitat end
    eachWalkableTile(function(x, z)
        if x >= Pen.west and x <= Pen.east and z >= Pen.south and z <= Pen.north then
            results[x .. "," .. z], inPen[x .. "," .. z] = "failed", true
        end
    end)
end

-- By key, the habitat of each fishing tile (see the top of the file), once the map has been reset.
function CastMap.fishingTiles()
    return fishingHabitats
end

CastMap.shown = shownResults

return CastMap
