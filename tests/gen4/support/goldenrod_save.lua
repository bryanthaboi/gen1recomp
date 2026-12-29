-- The Route 33 save continued to the Goldenrod Pokémon Center, as
-- azalea_story_test plays it: the Hive Badge, HM01 and the Day Care done.
local route33=require("tests.gen4.support.route33_save")
local set={119,123,124,125,126,127,128,293,294,415,425,426,439,442,443,466,469,557,573,1075}
local clear={414,427,428,430,440,441,465,746}
local vars={{0x4075,2},{0x4080,4},{0x408E,3},{0x4099,2},{0x409A,2},{0x409B,2},{0x409C,2},{0x409D,2},
  {0x409E,2},{0x40E9,1},{0x40F4,0}}
local beaten={10,12,13,65,66,67,68,69,101}

return function(sprite,starter)
  local p=route33(sprite,starter)
  p.map,p.x,p.z,p.dir,p.spawn=185,8,13,"up",6
  p.badges,p.badgeSet=2,{["0"]=true,["1"]=true}
  for _,id in ipairs(set) do p.flags[tostring(id)]=true end
  for _,id in ipairs(clear) do p.flags[tostring(id)]=false end
  for _,v in ipairs(vars) do p.vars[tostring(v[1])]=v[2] end
  for _,id in ipairs(beaten) do p.trainers[tostring(id)]=true end
  for _,id in ipairs({4,5,6,7}) do p.contacts[tostring(id)]=true end
  for _,id in ipairs({416,420,492}) do p.inventory[tostring(id)]=1 end
  p.taken["177:8"]=true
  return p
end
