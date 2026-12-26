-- The waiting area's fence, the only walls on the island.
-- The fenced tiles are x = west to east and z = south to north, both ends included.
-- The four 2-tile wide gates are the only ways out.

return {
    west = 48, east = 61, south = 37, north = 44,
    gates = {
        { 48, 37, -1, 0 }, { 48, 38, -1, 0 }, -- west
        { 61, 37, 1, 0 }, { 61, 38, 1, 0 }, -- east
        { 51, 44, 0, 1 }, { 52, 44, 0, 1 }, -- north west
        { 57, 44, 0, 1 }, { 58, 44, 0, 1 }, -- north east
    },
}
