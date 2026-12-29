-- What the tests of the event scenes share: a party for them, the order of
-- the messages, and the shared field with these scenes' commands in it.
local Maps=require("src.core.game4.Maps")
local Event={}

-- Regions to test with. World looks at the open ones only once, so this comes
-- before anything else is loaded.
function Event.open(...)
  assert(not package.loaded["src.core.game4.World"],"Too late to open maps")
  for _,name in ipairs({...}) do
    for id,row in pairs(Maps.all) do if Maps.region[id]==name then Maps[id]=row end end
  end
end

-- Whether the shared files have what this piece asked for.
function Event.hooked() return require("src.core.game4.field.ops.Index").ops[816]~=nil end

function Event.mon(cart,species,level,extra)
  local mon=require("src.core.game4.Identity").new(cart,species)
  mon.species,mon.level,mon.ball,mon.metLocation,mon.metLevel=species,level,4,2,level
  mon.friendship=70
  for k,v in pairs(extra or {}) do mon[k]=v end
  return mon
end

function Event.start(cart,mons,map,x,z,dir,opts)
  local Run=require("tests.gen4.support.field_run")
  local p=require("tests.gen4.support.goldenrod_save")(opts and opts.sprite or 0,155)
  -- The starter is in a Box, and what is noted about it stays.
  p.party,p.level,p.experience,p.maxHp,p.hp,p.pp=mons,5,135,20,20,{}
  require("src.core.game4.battle.Roster").prepare(cart,p)
  p.version,p.map,p.x,p.z,p.dir=cart.version,map,x,z,dir
  for id,on in pairs(opts and opts.flags or {}) do p.flags[tostring(id)]=on end
  for id,value in pairs(opts and opts.vars or {}) do p.vars[tostring(id)]=value end
  local r
  local order,sounds={},{}
  r=Run.new(cart,p,{onMessage=function(_,bank,id) order[#order+1]=bank.."/"..id end})
  r.order,r.effects=order,sounds
  function r.game.effect(_,id) sounds[#sounds+1]=id end
  r.dt=1/30
  function r:said() local text=table.concat(self.order," ");for i=#self.order,1,-1 do self.order[i]=nil end return text end
  return r
end

return Event
