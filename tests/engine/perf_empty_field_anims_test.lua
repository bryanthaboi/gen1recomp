local F=require("src.core.game3.field_effects")
local events={}
local function log(name)
  return function() events[#events+1]=name end
end
F.groundEffects=log("ground")
F._manifest={family="rse"}
for path,name in pairs({warp_arrow="arrow",field_effects_rse="rse",pokecenter_heal="heal",field_move_show_mon="show"}) do
  package.loaded["src.core.game3."..path]={step=log(name)}
end
F.isFieldEffectActive=function() return false end
F._waiters={{id=1,done=log("done")}}
local list=F._anims
F.step()
F.step()
assert(table.concat(events,",")=="ground,arrow,rse,done,heal,show,ground,arrow,rse,heal,show")
local same=F._anims==list
local child={kind="flash",timer=0,maxDur=2,onDone=log("child")}
F._anims[1]={kind="flash",timer=0,maxDur=1,onDone=function()
  F._anims[#F._anims+1]=child
end}
F.step()
assert(F._anims[1]==child and child.timer==1)
F.step()
assert(#F._anims==0 and events[#events-3]=="child")
assert(same,"empty list replaced")
