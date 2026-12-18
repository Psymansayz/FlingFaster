-- Development only: the zones drawn around each habitat, as polygons in world tiles of map square 40,55 (the
-- real Isla Anglerine), which the competition's instance copies; each point is a tile corner, { x, z }, and the docks
-- are two zones. The plugin used them as the habitats until the Cast test mapped which habitat Cast fishes from each
-- tile (src/data/island_tiles.lua, by dev/tools/export_island_tiles.py). That map is still worked out with them
-- (dev/cast_map.lua): the unwalked tiles inside a zone are its water, and the docks' zone is their planks.

local Tackle = require("src/data/tackle")

local DrawnZones = {}

local HABITAT = Tackle.HABITAT
-- The world tile of the real island that the instance's south-west corner copies.
local WORLD_X_OF_OFFSET_0, WORLD_Z_OF_OFFSET_0 = 2528, 3488

local POLYGONS = {
    -- East docks
    { habitat = HABITAT.DOCKS, points = {
        { 2600, 3521 }, { 2600, 3525 }, { 2590, 3525 }, { 2590, 3527 }, { 2597, 3527 }, { 2597, 3531 },
        { 2600, 3531 }, { 2600, 3528 }, { 2606, 3528 }, { 2606, 3525 }, { 2603, 3525 }, { 2603, 3521 },
    } },
    -- West docks
    { habitat = HABITAT.DOCKS, points = {
        { 2563, 3528 }, { 2568, 3528 }, { 2568, 3532 }, { 2571, 3532 }, { 2571, 3527 }, { 2576, 3527 },
        { 2576, 3525 }, { 2563, 3525 },
    } },
    -- Beach
    { habitat = HABITAT.BEACH, points = {
        { 2603, 3569 }, { 2624, 3569 }, { 2624, 3584 }, { 2603, 3583 },
    } },
    -- Lake
    { habitat = HABITAT.LAKE, points = {
        { 2594, 3553 }, { 2594, 3564 }, { 2580, 3563 }, { 2569, 3550 }, { 2569, 3543 }, { 2580, 3537 },
        { 2591, 3538 }, { 2591, 3553 },
    } },
    -- River. The north-west corner is square, at 2595, 3560 beside the lake's east edge, so the north bank's tiles are
    -- inside.
    { habitat = HABITAT.RIVER, points = {
        { 2595, 3536 }, { 2603, 3536 }, { 2612, 3540 }, { 2612, 3560 }, { 2595, 3560 },
    } },
}

local function isInPolygon(points, x, z)
    local inside = false
    for index, point in ipairs(points) do
        local nextPoint = points[index % #points + 1]
        if (point[2] > z) ~= (nextPoint[2] > z)
            and x < point[1] + (z - point[2]) * (nextPoint[1] - point[1]) / (nextPoint[2] - point[2]) then
            inside = not inside
        end
    end
    return inside
end

-- Each zone's habitat and corners in tiles counted from the instance's corner.
local zones = {}
for index, polygon in ipairs(POLYGONS) do
    local corners = {}
    for pointIndex, point in ipairs(polygon.points) do
        corners[pointIndex] = { point[1] - WORLD_X_OF_OFFSET_0, point[2] - WORLD_Z_OF_OFFSET_0 }
    end
    zones[index] = { habitat = polygon.habitat, corners = corners }
end

-- The habitat of the zone holding the tile's centre, or nil. The zones don't overlap.
function DrawnZones.at(x, z)
    for _, zone in ipairs(zones) do
        if isInPolygon(zone.corners, x + 0.5, z + 0.5) then return zone.habitat end
    end
    return nil
end

return DrawnZones
