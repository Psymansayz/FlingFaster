-- Which habitat Cast fishes from each walkable tile (src/data/island_tiles.lua, mapped from casts in game), in tiles
-- counted from the instance's south-west corner, and the player's tile. Navigation's outline of a habitat
-- (src/data/habitat_outlines.lua) is traced round its outlined tiles, which it takes its heights and route ends from,
-- and the advice keeps to the habitat the player walks into.

local IslandTiles = require("src/data/island_tiles")
local Tackle = require("src/data/tackle")

local Habitats = {}

local TILES_PER_MAP_SQUARE = 64
-- By byte, the habitat Cast fishes from the tile (its name's first letter, lower case outside the habitat's outline),
-- and the habitat whose outline the tile is in (the upper-case letter, or the habitat's number for a tile no one
-- stands on that the outline encloses).
local HABITAT_OF_BYTE, OUTLINE_OF_BYTE = {}, {}
for habitat, name in ipairs(Tackle.HABITATS) do
    local letter = string.sub(name, 1, 1)
    HABITAT_OF_BYTE[string.byte(string.upper(letter))] = habitat
    HABITAT_OF_BYTE[string.byte(string.lower(letter))] = habitat
    OUTLINE_OF_BYTE[string.byte(string.upper(letter))] = habitat
    OUTLINE_OF_BYTE[string.byte(tostring(habitat))] = habitat
end

-- string.byte counts a negative position from the end of the row, so columns left of the first are checked first.
local function byteAt(x, z)
    local row, column = IslandTiles.rows[IslandTiles.northZ - z + 1], x - IslandTiles.originX + 1
    return row ~= nil and column >= 1 and string.byte(row, column) or nil
end

-- The habitat Cast fishes from the tile, or nil where it fails or off the map.
function Habitats.at(x, z)
    return HABITAT_OF_BYTE[byteAt(x, z)]
end

-- Whether someone can stand on the tile: one of a habitat's, or one where Cast fails.
local FAILED_BYTE = string.byte("#")
function Habitats.isWalkable(x, z)
    local byte = byteAt(x, z)
    return byte == FAILED_BYTE or HABITAT_OF_BYTE[byte] ~= nil
end

-- Whether the tile is in the outline navigation draws round the habitat.
function Habitats.isOutlined(habitat, x, z)
    return OUTLINE_OF_BYTE[byteAt(x, z)] == habitat
end

Habitats.cornerX, Habitats.cornerZ = nil, nil -- the instance's south-west corner in tiles, during a game

function Habitats.findCorner()
    local bounds = World.GetMapSquareBounds()
    Habitats.cornerX = math.floor(bounds.x) * TILES_PER_MAP_SQUARE
    Habitats.cornerZ = math.floor(bounds.y) * TILES_PER_MAP_SQUARE
end

-- The player's tile, counted from the instance's corner.
function Habitats.playerTile()
    local tile = Player.GetEntity().coordGrid
    return tile.x - Habitats.cornerX, tile.z - Habitats.cornerZ
end

return Habitats
