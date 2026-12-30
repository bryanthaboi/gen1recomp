-- Where Fly lands and where a lost battle ends, by the number that is saved in
-- player.spawn (sSpawnPoints in spawn_warp.c). Each entry has:
--   flag      set by the first visit to land.map, and asked by the Fly map
--   blackout  center is a place to wake up in, and becomes player.spawn there
--   fly       land can be flown to, and entering its map sets the flag
--   center    map, x and z inside the Pokémon Center, facing up
--   land      map, x and z outside it, facing down
--   special   the same place on the outdoor map, for the way out of a building.
--             It differs from land only at the Frontier and the Pokéathlon Dome
-- The flag numbers are those of the cartridge, whose order is not that of the
-- spawns: 15 is Cianwood, 16 Goldenrod and 18 Ecruteak.
local rows = {
  -- flag, blackout, fly, center map, x, z, land map, x, z, special map, x, z
  {11,1,1,63,6,8,60,695,397},
  {12,1,1,69,8,13,67,564,392},
  {13,1,1,158,8,13,73,497,272},
  {14,1,1,166,8,13,74,410,461},
  {15,1,1,236,8,13,75,187,370},
  {16,1,1,185,8,13,76,352,369},
  {17,1,1,226,8,13,77,272,258},
  {18,1,1,81,8,13,78,397,184},
  {19,1,1,246,8,13,87,534,184},
  {20,0,1,88,8,13,88,536,90},
  {21,1,1,293,8,13,89,674,177},
  {22,1,1,514,8,13,90,820,266},
  {0,0,1,49,8,13,49,1033,364},
  {1,1,1,501,8,13,50,1032,263},
  {2,1,1,475,8,13,51,1048,107},
  {3,1,1,428,8,13,52,1309,132},
  {4,1,1,434,8,13,53,1418,235},
  {5,1,1,358,8,13,54,1297,295},
  {6,1,1,393,8,13,55,1231,238},
  {7,1,1,482,8,13,56,1209,440},
  {8,0,1,508,8,13,57,1039,503},
  {9,1,1,300,6,21,58,912,201},
  {10,1,1,407,8,13,59,1294,243},
  {30,1,1,534,8,13,174,82,303},
  {31,1,1,528,8,13,411,8,15,94,237,267},
  {35,0,0,280,8,13,280,42,23,39,362,267},
  {33,0,0,299,8,13,30,909,297},
  {27,1,0,169,8,13,36,468,419},
  {36,1,0,511,8,13,11,1167,107},
  {37,1,0,466,8,13,18,1426,164},
}
local Spawns = {}
for i, r in ipairs(rows) do
  local land = {map=r[7], x=r[8], z=r[9]}
  Spawns[i] = {flag=0x9B0+r[1], blackout=r[2] == 1, fly=r[3] == 1,
    center={map=r[4], x=r[5], z=r[6]}, land=land,
    special=r[10] and {map=r[10], x=r[11], z=r[12]} or land}
end

-- The spawn a Pokémon Center belongs to (MapHeader_GetSpawnIdForDeathWarp).
function Spawns.center(map)
  for id, spawn in ipairs(Spawns) do
    if spawn.blackout and spawn.center.map == map then return id end
  end
end

-- The spawn that can be flown to on a map (FlypointFlagAction).
function Spawns.town(map)
  for id, spawn in ipairs(Spawns) do
    if spawn.fly and spawn.land.map == map then return id end
  end
end

return Spawns
