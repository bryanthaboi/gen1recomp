-- Columns are in ../Maps.lua. tools/heartgold_maps.py wrote the rows.
local Mahogany={
  open=true,
  rows={
    [44]={"Route 42",0,8,41,252,497,399,1037,190,3,0,0,52,"bftios",0,2,0,0,11},
    [45]={"Route 43",0,8,42,254,499,401,1037,191,3,0,0,57,"bftios",0,2,0,0,11},
    [87]={"Mahogany Town",0,8,84,930,703,620,1026,134,2,0,0,false,"bftios",0,1,0,0,10},
    [88]={"Lake of Rage",0,8,85,938,711,626,1037,135,8,0,0,58,"bftios",1,2,0,0,9},
    [116]={"Mahogany Souvenir Shop",138,27,113,88,349,111,1026,134,9,4,6,false,"ios",0,4,16,5,10},
    [132]={"Route 42 Gate",70,63,128,253,498,400,1037,190,9,4,6,false,"bios",0,4,13,5,10},
    [133]={"Mahogany East House",95,25,129,937,710,625,1026,134,9,4,6,false,"ios",0,4,16,5,10},
    [140]={"Mahogany Gym Leader's Room",229,34,136,932,705,622,1065,134,9,0,7,false,"os",0,4,16,5,10},
    [142]={"Mahogany Gate",69,63,138,255,500,402,1037,191,9,4,6,false,"bios",0,4,16,4,10},
    [245]={"Route 43 Gate",69,63,231,256,501,403,1037,191,9,4,6,false,"bios",0,4,16,4,10},
    [246]={"Mahogany Pokémon Center 1F",73,26,232,935,708,624,1063,134,9,4,6,false,"ios",0,4,16,5,10},
    [294]={"Lake of Rage Hidden Power House",66,25,265,939,712,627,1037,135,9,4,6,false,"ios",0,4,15,1,9},
    [295]={"Fishing Guru's House",95,25,266,940,713,628,1037,135,9,4,6,false,"ios",0,4,16,2,9},
    [368]={"Mahogany Pokémon Center B1F",77,26,325,936,709,3,1063,134,9,4,6,false,"ios",0,4,16,5,10},
    [396]={"Mahogany Gym Room 2",228,34,353,139,399,3,1065,134,9,0,7,false,"os",0,4,16,5,10},
    [397]={"Mahogany Gym Room 1",93,34,354,934,707,623,1065,134,9,0,7,false,"os",0,4,16,5,10},
  },
}

local LAKE,ROUTE,TOWN,wednesday=88,45,87,4
local TREE,WATER,CLEARED="16438","16439",tostring(0xCA) -- variables 0x4036 and 0x4037, a flag
local tree,low=25096,61993 -- what op 530 and the game itself write to them

-- Once the hideout is beaten the lake drains on Wednesdays. That is decided on
-- every warp to the lake or the Route before it, and kept until the next one:
-- not at a border between maps, nor on Continue.
local function drains(p)
  return p.flags[CLEARED]==true and (p.map==LAKE or p.map==ROUTE) and os.date("*t").wday==wednesday
end

-- The antenna in Mahogany Town that looks like a tree, and the lake.
function Mahogany.edit(world,p,via)
  if type(p.flags)~="table" or type(p.vars)~="table" then return end
  if via~="connection" and via~="saved" and type(p.actors)~="table" then
    p.vars[WATER]=drains(p) and low or 0
  end
  local function set(map,cx,cz,model)
    local cell=world:renderCell(map,cx*32,cz*32)
    if cell then cell.model=model end
  end
  set(TOWN,16,5,p.vars[TREE]==tree and 86 or 85)
  local dry=p.vars[WATER]==low
  for i=0,5 do set(LAKE,15+i%3,1+math.floor(i/3),(dry and 95 or 89)+i) end
  -- It doesn't rain on that day either.
  require("src.core.game4.Maps").all[LAKE].weather=dry and 0 or Mahogany.rows[LAKE][15]
end

return Mahogany
