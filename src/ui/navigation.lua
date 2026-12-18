-- Shows the way to the habitat the player should fish at next, drawn in the world as a ribbon of shape elements.

local ErrorReport = require("src/error_report")
local Habitats = require("src/game/habitats")
local Barrels = require("src/data/barrels")
local Pathfinder = require("src/game/pathfinder")
local Plan = require("src/game/plan")
local Tackle = require("src/data/tackle")
local HabitatOutlines = require("src/data/habitat_outlines")

local Navigation = {}

local OUTLINE_NAME = "fishflingers_place_outline"
local RIBBON_NAME = "fishflingers_route"
local PREPARE_TICK = "fishflingers_distance_maps"
local OUTLINE_RGBA = 0x3399FFFF
local OUTLINE_WIDTH = 1.5
local RIBBON_RGBA = 0x40C0FFD0
local RIBBON_HALF_WIDTH = 48 -- fine units each side of the route's centre line
local HEIGHT_OFFSET = 40 -- fine units above the surface the shapes are drawn on, so the surface doesn't hide them
local FINE_PER_TILE = 512
-- Both sides of each quad, so the ribbon shows from any angle.
local QUAD_TRIS = { 0, 1, 2, 0, 2, 3, 2, 1, 0, 3, 2, 0 }
-- The first listed barrel beside the tile, or nil. A route's last tile is always beside one.
local function barrelBeside(x, z)
    for _, barrel in ipairs(Barrels) do
        if math.abs(barrel[1] - x) <= 1 and math.abs(barrel[2] - z) <= 1 then return barrel end
    end
    return nil
end

-- Each habitat's route ends, as tile keys: the walkable tiles beside one of its barrels.
local function newRouteEnds()
    local routeEnds = {}
    for habitat in ipairs(Tackle.HABITATS) do
        local ends = {}
        routeEnds[habitat] = ends
        for _, barrel in ipairs(Barrels) do
            for _, direction in ipairs(Pathfinder.DIRECTIONS) do
                local x, z = barrel[1] + direction[1], barrel[2] + direction[2]
                if Habitats.isOutlined(habitat, x, z) and Habitats.isWalkable(x, z) then
                    ends[#ends + 1] = Pathfinder.key(x, z)
                end
            end
        end
    end
    return routeEnds
end

local routeEnds = nil -- by habitat, while navigation runs
-- Each habitat's distance map, made once a visit: the tiles, barrels and fence never change.
local distanceMapByHabitat = {}
local shownHabitat = nil -- the habitat shown: nil while none is, or after drawing it failed
local waitingFor = nil -- the habitat to draw once the instance's heights are available
local level = nil -- the player's level, while a habitat is drawn
local outline, ribbon = nil, nil
local routeFromX, routeFromZ = nil, nil -- the player's tile the ribbon was last drawn from
local outlineShown, ribbonShown = nil, false

local function distanceMapFor(habitat)
    if distanceMapByHabitat[habitat] == nil then
        distanceMapByHabitat[habitat] = Pathfinder.distanceMapTo(routeEnds[habitat])
    end
    return distanceMapByHabitat[habitat]
end

-- Makes the route ends when navigation starts. Making a habitat's distance map walks every walkable tile, so the maps
-- are made ahead of time, one habitat per tick.
function Navigation.prepare()
    routeEnds = newRouteEnds()
    Event.ServerLogic.Subscribe(PREPARE_TICK, ErrorReport.guard("making the distance maps", function()
        if shownHabitat ~= nil and distanceMapByHabitat[shownHabitat] == nil then
            distanceMapFor(shownHabitat)
            return
        end
        for _, habitat in ipairs(Plan.ORDER) do
            if distanceMapByHabitat[habitat] == nil then
                distanceMapFor(habitat)
                return
            end
        end
        Event.ServerLogic.Unsubscribe(PREPARE_TICK)
    end))
end

-- The ground's height at a point in tiles counted from the instance's corner.
local function heightAt(x, z, offsetType)
    return (World.GetGroundHeight(level, math.floor((Habitats.cornerX + x) * FINE_PER_TILE),
        math.floor((Habitats.cornerZ + z) * FINE_PER_TILE), offsetType))
end

-- A world position from a point in tiles counted from the instance's corner (x + 0.5 is a tile's middle).
local function worldPoint(x, z, height)
    return Vector3.new((Habitats.cornerX + x) * FINE_PER_TILE, height + HEIGHT_OFFSET,
        (Habitats.cornerZ + z) * FINE_PER_TILE)
end

local function newInstance(name, rgba)
    local instance = ShapeList.CreateInstance(name)
    instance.colour = rgba
    return instance
end

-- An outline point's height: the highest of the ground there and the tiles stood on beside it. outlineShape
-- uses the highest of these for the whole outline so the line never clips into the ground.
local NUDGES = { -0.75, 0, 0.75 }
local function pointHeight(habitat, x, z)
    local highest = heightAt(x, z, HeightOffsetType.NONE)
    for _, nudgeX in ipairs(NUDGES) do
        for _, nudgeZ in ipairs(NUDGES) do
            local tileX, tileZ = math.floor(x + nudgeX), math.floor(z + nudgeZ)
            if Habitats.isOutlined(habitat, tileX, tileZ) and Habitats.isWalkable(tileX, tileZ) then
                highest = math.max(highest, heightAt(tileX + 0.5, tileZ + 0.5, HeightOffsetType.LOCATION))
            end
        end
    end
    return highest
end

-- The habitat's outline. Its lines are sampled every half tile for the height needed.
local SAMPLES_PER_TILE = 2
local function outlineShape(habitat)
    local loops, highest = HabitatOutlines[habitat], -math.huge
    for _, loop in ipairs(loops) do
        for index = 1, #loop, 2 do
            local x, z = loop[index], loop[index + 1]
            local nextX, nextZ = loop[index + 2] or loop[1], loop[index + 3] or loop[2]
            local count = math.max(1, math.ceil(math.max(math.abs(nextX - x), math.abs(nextZ - z)) * SAMPLES_PER_TILE))
            for sample = 0, count - 1 do
                local pointX, pointZ = x + (nextX - x) * sample / count, z + (nextZ - z) * sample / count
                highest = math.max(highest, pointHeight(habitat, pointX, pointZ))
            end
        end
    end
    local points, lines = {}, {}
    for _, loop in ipairs(loops) do
        local first = #points
        for index = 1, #loop, 2 do points[#points + 1] = worldPoint(loop[index], loop[index + 1], highest) end
        local count = #points - first
        for index = 0, count - 1 do
            lines[#lines + 1] = first + index
            lines[#lines + 1] = first + (index + 1) % count
        end
    end
    local shape = ShapeData.new()
    shape.positions, shape.lines = points, lines
    return shape
end

-- Turns a single centre line into a flat ribbon with width. It ensures different segments meet flush.
local function ribbonEdges(pointX, pointZ, count, half, leftX, leftZ, rightX, rightZ)
    local directionX, directionZ = {}, {}
    for position = 1, count - 1 do
        local segmentX, segmentZ = pointX[position + 1] - pointX[position], pointZ[position + 1] - pointZ[position]
        local length = math.sqrt(segmentX ^ 2 + segmentZ ^ 2)
        directionX[position], directionZ[position] = segmentX / length, segmentZ / length
    end
    for position = 1, count do
        local hasBefore, hasAfter = position > 1, position < count
        local beforeX, beforeZ = directionX[position - 1], directionZ[position - 1]
        local afterX, afterZ = directionX[position], directionZ[position]
        local x, z = pointX[position], pointZ[position]
        local offsetX, offsetZ
        if hasBefore and hasAfter then
            local normalX, normalZ = -beforeZ - afterZ, beforeX + afterX
            local size = math.sqrt(normalX ^ 2 + normalZ ^ 2)
            local reach = half / ((normalX * -beforeZ + normalZ * beforeX) / size)
            offsetX, offsetZ = normalX / size * reach, normalZ / size * reach
        else
            local alongX, alongZ = hasAfter and afterX or beforeX, hasAfter and afterZ or beforeZ
            offsetX, offsetZ = -alongZ * half, alongX * half
            local outward = hasAfter and -half or half
            x, z = x + alongX * outward, z + alongZ * outward
        end
        leftX[position], leftZ[position] = x + offsetX, z + offsetZ
        rightX[position], rightZ[position] = x - offsetX, z - offsetZ
    end
end

-- The route as a flat ribbon through the middle of each tile.
local function ribbonShape(route, barrel)
    local pointX, pointZ, heights = {}, {}, {}
    for index, tile in ipairs(route) do
        local point = worldPoint(tile[1] + 0.5, tile[2] + 0.5, 0)
        pointX[index], pointZ[index] = point.x, point.z
        heights[index] = heightAt(tile[1] + 0.5, tile[2] + 0.5, HeightOffsetType.LOCATION) + HEIGHT_OFFSET
    end
    local point = worldPoint(barrel[1] + 0.5, barrel[2] + 0.5, 0)
    pointX[#route + 1], pointZ[#route + 1], heights[#route + 1] = point.x, point.z, heights[#route]
    local count = #route + 1
    local leftX, leftZ, rightX, rightZ = {}, {}, {}, {}
    ribbonEdges(pointX, pointZ, count, RIBBON_HALF_WIDTH, leftX, leftZ, rightX, rightZ)
    local positions, tris, rgba = {}, {}, {}
    for index = 1, count - 1 do
        local first = #positions
        positions[first + 1] = Vector3.new(leftX[index], heights[index], leftZ[index])
        positions[first + 2] = Vector3.new(rightX[index], heights[index], rightZ[index])
        positions[first + 3] = Vector3.new(rightX[index + 1], heights[index + 1], rightZ[index + 1])
        positions[first + 4] = Vector3.new(leftX[index + 1], heights[index + 1], leftZ[index + 1])
        for corner = 1, 4 do rgba[first + corner] = 0xFFFFFFFF end
        for _, corner in ipairs(QUAD_TRIS) do tris[#tris + 1] = first + corner end
    end
    local shape = ShapeData.new()
    shape.positions, shape.tris, shape.rgba = positions, tris, rgba
    return shape
end

local function showRibbon(shown)
    if ribbonShown ~= shown then
        ribbonShown = shown
        ribbon.visible = shown
    end
end

-- Called each tick of a game with the player's tile: draws a habitat waiting for heights, hides the
-- shapes while the player is on one of the shown habitat's tiles, and redraws the ribbon after a move.
function Navigation.update(x, z)
    if waitingFor ~= nil then return Navigation.showHabitat(waitingFor) end
    if shownHabitat == nil then return end
    local inside = Habitats.at(x, z) == shownHabitat
    if outlineShown ~= not inside then
        outlineShown = not inside
        outline.visible = not inside
    end
    if inside then
        showRibbon(false)
        routeFromX, routeFromZ = nil, nil
    -- When navigation starts during a game (the plugin loading, or the setting turned on) the distance map isn't made
    -- yet, and making it in the same call could take most of a second, so the ribbon waits for the next tick.
    elseif distanceMapByHabitat[shownHabitat] ~= nil and (x ~= routeFromX or z ~= routeFromZ) then
        routeFromX, routeFromZ = x, z
        local route = Pathfinder.route(distanceMapFor(shownHabitat), x, z)
        if route ~= nil then
            local last = route[#route]
            ribbon:SetShapeData(ribbonShape(route, barrelBeside(last[1], last[2])))
        end
        showRibbon(route ~= nil)
    end
end

function Navigation.clear()
    if outline ~= nil then outline:Destroy() end
    if ribbon ~= nil then ribbon:Destroy() end
    shownHabitat, waitingFor, outline, ribbon, routeFromX, routeFromZ = nil, nil, nil, nil, nil, nil
    outlineShown, ribbonShown = nil, false
end

-- Draws the habitat's outline once standing heights are available.
local function drawHabitat(habitat)
    Navigation.clear()
    level = Player.GetEntity().coordGrid.level
    local x, z = Habitats.playerTile()
    local _, available = World.GetGroundHeight(level, math.floor((Habitats.cornerX + x + 0.5) * FINE_PER_TILE),
        math.floor((Habitats.cornerZ + z + 0.5) * FINE_PER_TILE), HeightOffsetType.NONE)
    if not available then
        waitingFor = habitat
        return
    end
    outline = newInstance(OUTLINE_NAME, OUTLINE_RGBA)
    outline.lineWidth = OUTLINE_WIDTH
    outline:SetShapeData(outlineShape(habitat))
    ribbon = newInstance(RIBBON_NAME, RIBBON_RGBA)
    ribbon.visible = false
    shownHabitat = habitat
    Navigation.update(x, z)
end

-- The walking distance from the player's tile to the habitat.
function Navigation.walkDistanceFromPlayer(habitat)
    local distanceMap = distanceMapByHabitat[habitat]
    if distanceMap == nil then return nil end
    local x, z = Habitats.playerTile()
    return Pathfinder.walkDistanceAt(distanceMap, x, z)
end

-- Leads the player to the habitat.
function Navigation.showHabitat(habitat)
    if habitat == nil then return Navigation.clear() end
    if shownHabitat == habitat then return end
    drawHabitat(habitat)
end

-- Drops everything navigation holds, when it stops: it is made again when it next starts.
function Navigation.release()
    Event.ServerLogic.Unsubscribe(PREPARE_TICK)
    Navigation.clear()
    routeEnds, distanceMapByHabitat = nil, {}
end

return Navigation
