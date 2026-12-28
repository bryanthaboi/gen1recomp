-- One record per map. Everything that depends on the map header is read from
-- here, so an area is opened by its file in maps/, not by editing the camera,
-- music, banner, message and encounter code separately.
--
-- Numbers follow the US pokeheartgold src/data/map_headers.h. Layouts, tiles,
-- actors, warps, levels and dialogue are still read from the imported data.
--
--   Maps[id]         the row of an open map, or nil. A row opens its map at
--                    once from every side, and saves are made there, so a
--                    region that has been open never closes again
--   Maps.all[id]     the row of any map that has land
--   Maps.region[id]  the name of its file in maps/
--   Maps.regions     that file, by name: open, rows and an optional
--                    edit(world,p,via), which changes land models
-- Header 0 is the sea and forest between the maps. It has no row.
local Maps = {all={},region={},regions={}}

-- The columns, in order:
--   name       label for the save file and menus
--   matrix     a/0/4/1 member. All of Johto and Kanto outdoors shares 0
--   area       a/0/4/2 member: textures, props and light
--   events     a/0/3/2 member: signs, actors, warps and coordinate events
--   script     a/0/1/2 member
--   header     a/0/1/2 member with the scripts run on arrival
--   message    a/0/2/7 member
--   music      sndseq.h number. Day and night are the same on every map
--   section    mapsec, the location name in message bank 279
--   icon       areaIcon, the arrival banner. 9 marks a building without one
--   camera     field_camera.c preset, see maps/Cameras.lua
--   backdrop   battle scenery (BATTLE_BG_*)
--   land       a/0/3/7 member with the wild encounters, or false
--   flags      b: Bicycle, r: Escape Rope, f: Fly, t: tall partners allowed,
--              n: no partner at all, i: calls come in, o: calls go out,
--              s: radio signal, k: Kanto
--   weather    0 is clear
--   kind       1 town, 2 route, 3 cave, 4 building
--   worldX, worldY  place on the town map, for maps off the outdoor matrix
--   mom        the line Mom opens a call with
local columns = {"name","matrix","area","events","script","header","message","music",
  "section","icon","camera","backdrop","land","flags","weather","kind","worldX","worldY","mom"}
local letters = {bicycle="b",escapeRope="r",fly="f",tallPartner="t",noPartner="n",
  callIn="i",callOut="o",radio="s",kanto="k"}

for _, name in ipairs(require("src.core.game4.maps.Index")) do
  local region = require("src.core.game4.maps."..name)
  Maps.regions[name] = region
  for id, values in pairs(region.rows) do
    assert(not Maps.all[id], "Map in two regions")
    local row = {id=id}
    for i, column in ipairs(columns) do row[column] = values[i] end
    local flags = row.flags
    row.flags = nil
    for field, letter in pairs(letters) do row[field] = flags:find(letter,1,true) ~= nil end
    row.indoors = row.kind == 4
    Maps.all[id], Maps.region[id] = row, name
    if region.open then Maps[id] = row end
  end
end

Maps.cameras = require("src.core.game4.maps.Cameras")

-- Graphics member of the arrival banner in a/1/6/3, or nil inside buildings.
function Maps.banner(id)
  local row = Maps[id]
  return row and row.kind ~= 4 and row.icon > 0 and row.icon < 9 and (row.icon-1)*2 or nil
end

return Maps
