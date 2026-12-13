local Q = require("src.core.game3.quest_log")
local S = require("src.core.SaveSerializer")
local function scene()
  return {map="test", frames={{x=0,y=0,extra={{1}},actors={{id=255,x=200,y=0,surf={x=1,y=2}}}}},
    events={{key="event",args={}}},tiles={}}
end
local expected = {version=1, scenes={scene()}, final=scene()}
local log = {version=1, scenes={scene()}, final=scene()}
local f = log.scenes[1].frames[1]
local actors = f.actors
local tagged = actors[1]
actors[2] = {id="bad",x=0,y=0}
for i=1,26 do
  actors[i+2] = {id=i,x=i,y=0,surf={x=i}}
  if i<24 then expected.scenes[1].frames[1].actors[i+1] = {id=i,x=i,y=0} end
end
local orig, count = pairs, 0
_G.pairs = function(t)
  if t == tagged then count = count+1 end
  return orig(t)
end
local ok, out = pcall(Q.export, {questLog=log})
_G.pairs = orig
assert(ok, out)
local result = out.scenes[1].frames[1]
assert(result.extra[1] ~= f.extra[1] and result.actors[1].surf ~= tagged.surf)
assert(S.encode(out) == S.encode(expected))
assert(count == 1, "actor traversals " .. count)
