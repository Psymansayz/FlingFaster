-- Shows the way to the habitat the player should fish at next, drawn in the world as a ribbon of shape elements.

local ErrorReport = require("src/error_report")
local Habitats = require("src/game/habitats")
local Pathfinder = require("src/game/pathfinder")
local Plan = require("src/game/plan")
local HabitatOutlines = require("src/data/habitat_outlines")

local Navigation = {}

local OUTLINE_NAME = "fishflingers_place_outline"
local RIBBON_NAME = "fishflingers_route"
local MAPS_CYCLE = "fishflingers_distance_maps"
local TILES_PER_CYCLE = 10 -- of a map being made. There are 50 cycles a second, and a map has about 1,400 tiles.
local OUTLINE_RGBA = 0x3399FFFF
local OUTLINE_WIDTH = 1.5
local RIBBON_RGBA = 0x40C0FFD0
local HEIGHT_OFFSET = 40 -- fine units above the surface the shapes are drawn on, so the surface doesn't hide them
local FINE_PER_TILE = 512
local RIBBON_HALF_WIDTH = 48 / FINE_PER_TILE -- tiles each side of the route's centre line

local shownHabitat = nil -- the habitat the player is led to
local level = nil -- the player's level, while a habitat is drawn
local outline, ribbon = nil, nil -- made once the instance's heights are available
local drawnFrom = nil -- the player's tile the shapes were last set for

-- Makes the maps the routes follow ahead of time, the shown habitat's first.
function Navigation.prepare()
    Pathfinder.startMaps()
    Event.Logic.Subscribe(MAPS_CYCLE, ErrorReport.guard("making the distance maps", function()
        if shownHabitat ~= nil and Pathfinder.extendMap(shownHabitat, TILES_PER_CYCLE) then return end
        for _, habitat in ipairs(Plan.ORDER) do
            if Pathfinder.extendMap(habitat, TILES_PER_CYCLE) then return end
        end
        Event.Logic.Unsubscribe(MAPS_CYCLE)
    end))
end

-- The ground's height at a point in tiles counted from the instance's corner, and whether it is available yet.
local function heightAt(x, z, offsetType)
    return World.GetGroundHeight(level, math.floor((Habitats.cornerX + x) * FINE_PER_TILE),
        math.floor((Habitats.cornerZ + z) * FINE_PER_TILE), offsetType)
end

-- The height someone stands at in the middle of a tile, and whether it is available. The heights are kept while
-- navigation runs, as the island is the same in every game.
local standingHeights = {}
local function standingHeight(tile, x, z)
    if standingHeights[tile] ~= nil then return standingHeights[tile], true end
    local height, available = heightAt(x + 0.5, z + 0.5, HeightOffsetType.LOCATION)
    if available then standingHeights[tile] = height end
    return height, available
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

-- By habitat, the highest ground under its outline and its tiles beside it, as read in game: the island is the same in
-- every game. The whole outline is drawn above that, so the line never clips into the ground.
local OUTLINE_HEIGHTS = { 1224, 992, 608, 384 }

local function outlineShape(habitat)
    local points, lines, height = {}, {}, OUTLINE_HEIGHTS[habitat]
    for _, loop in ipairs(HabitatOutlines[habitat]) do
        local first = #points
        for index = 1, #loop, 2 do points[#points + 1] = worldPoint(loop[index], loop[index + 1], height) end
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

-- The triangles of a ribbon of so many pieces, each with both sides so it shows from any angle. A piece's points are
-- left, right, next left and next right.
local PIECE_TRIS = { 0, 1, 3, 0, 3, 2, 3, 1, 0, 2, 3, 0 }
local tris = {} -- for as many pieces as were needed so far
local function trisFor(pieces)
    for piece = #tris // #PIECE_TRIS, pieces - 1 do
        for _, corner in ipairs(PIECE_TRIS) do tris[#tris + 1] = piece * 2 + corner end
    end
    return table.move(tris, 1, pieces * #PIECE_TRIS, 1, {})
end

-- The route as a flat ribbon through the middles of its tiles, with a point each side of every middle. Where the route
-- turns the two lie halfway through the turn, so the pieces meet flush.
local DIAGONAL = math.sqrt(0.5) -- how far a diagonal step of length 1 goes along each axis
local function ribbonShape(route)
    local positions, height = {}, nil
    local beforeX, beforeZ, afterX, afterZ = nil, nil, nil, nil -- the directions into and out of the point
    local x, z = Pathfinder.position(route[1])
    for index = 1, #route do
        local nextX, nextZ, outward = nil, nil, 0
        if index < #route then
            nextX, nextZ = Pathfinder.position(route[index + 1])
            afterX, afterZ = nextX - x, nextZ - z
            if afterX ~= 0 and afterZ ~= 0 then afterX, afterZ = afterX * DIAGONAL, afterZ * DIAGONAL end
            height = standingHeight(route[index], x, z)
        end
        if index == 1 then outward = -RIBBON_HALF_WIDTH elseif index == #route then outward = RIBBON_HALF_WIDTH end
        beforeX, beforeZ = beforeX or afterX, beforeZ or afterZ
        local reach = RIBBON_HALF_WIDTH / (1 + beforeX * afterX + beforeZ * afterZ)
        local sideX, sideZ = -(beforeZ + afterZ) * reach, (beforeX + afterX) * reach
        local middleX, middleZ = x + 0.5 + afterX * outward, z + 0.5 + afterZ * outward
        positions[#positions + 1] = worldPoint(middleX + sideX, middleZ + sideZ, height)
        positions[#positions + 1] = worldPoint(middleX - sideX, middleZ - sideZ, height)
        x, z, beforeX, beforeZ = nextX, nextZ, afterX, afterZ
    end
    local shape = ShapeData.new()
    shape.positions, shape.tris = positions, trisFor(#route - 1)
    return shape
end

-- Draws the outline and makes the ribbon, once the instance's heights are available.
local function makeShapes(x, z)
    level = Player.GetEntity().coordGrid.level
    local _, available = heightAt(x + 0.5, z + 0.5, HeightOffsetType.NONE)
    if not available then return end
    outline = newInstance(OUTLINE_NAME, OUTLINE_RGBA)
    outline.lineWidth = OUTLINE_WIDTH
    outline:SetShapeData(outlineShape(shownHabitat))
    ribbon = newInstance(RIBBON_NAME, RIBBON_RGBA)
    ribbon.visible = false
end

-- Called each tick of a game with the player's tile. After a move it draws the ribbon again, or hides the shapes while
-- the player is on one of the habitat's tiles.
function Navigation.update(x, z)
    if shownHabitat == nil then return end
    local tile, inside = Pathfinder.tileAt(x, z), Habitats.at(x, z) == shownHabitat
    if outline == nil and not inside then makeShapes(x, z) end
    if outline == nil or tile == drawnFrom then return end
    local route = not inside and Pathfinder.route(shownHabitat, tile) or nil
    if route ~= nil then ribbon:SetShapeData(ribbonShape(route)) end
    outline.visible, ribbon.visible = not inside, route ~= nil
    drawnFrom = (inside or route ~= nil) and tile or nil -- without a route yet, it is tried again next tick
end

function Navigation.clear()
    if outline ~= nil then outline:Destroy() end
    if ribbon ~= nil then ribbon:Destroy() end
    shownHabitat, outline, ribbon, drawnFrom = nil, nil, nil, nil
end

-- Leads the player to the habitat, or nowhere when it is nil.
function Navigation.showHabitat(habitat)
    if shownHabitat == habitat then return end
    Navigation.clear()
    shownHabitat = habitat
    Navigation.update(Habitats.playerTile())
end

function Navigation.release()
    Event.Logic.Unsubscribe(MAPS_CYCLE)
    Navigation.clear()
    Pathfinder.forgetMaps()
    standingHeights, tris = {}, {}
end

return Navigation
