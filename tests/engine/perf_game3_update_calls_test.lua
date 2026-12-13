_G.love=require("tests.love_stub")
local G=require("src.core.Game3")
local fixed=require("src.core.FixedStep")
local orig, active, order, seen, fail=pcall,nil,{},{}
local function mark(name)
  table.insert(order,name)
end
fixed.catchupLimit=function() return 1 end
fixed.update=function() mark("fixed") end
G.logicSpeed=function() return 1 end
G.stepGC=function() mark("gc") end
require("src.core.DeferredWrite").tick=function() mark("tick") end
require("src.core.game3.audio").update=function() mark("audio") end
require("src.core.game3.warm").step=function() mark("warm") end
for _,name in ipairs({"Tilt","Pipelines","DiscordPresence"}) do
  local mod=name=="DiscordPresence" and "src.core." or "src.render."
  seen[name]={}
  package.loaded[mod..name]={update=function(dt)
    if dt==1/60 then mark(name) end
    table.insert(seen[name],active)
    if name==fail then error(name) end
  end}
end
_G.pcall=function(f,...)
  active=f
  return orig(f,...)
end
local ok,err=orig(function()
  for _,name in ipairs({"Tilt","Pipelines","DiscordPresence"}) do
    order,fail={},name
    G:update(1/60)
    assert(table.concat(order,",")=="tick,fixed,audio,Tilt,Pipelines,DiscordPresence,warm,gc")
  end
end)
_G.pcall=orig
assert(ok,err)
for name,list in pairs(seen) do
  assert(#list==3 and list[1]==list[2] and list[2]==list[3],name.." changed callback")
end
