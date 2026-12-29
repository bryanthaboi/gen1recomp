local drawn=0
love=love or {}
love.graphics=setmetatable({draw=function() drawn=drawn+1 end,setColor=function() end},{__index=love.graphics})
local T=require("tests.harness").suite("HeartGold field shadow")
local Shadow=require("src.core.game4.field.Shadow")
local Hud=require("src.core.game4.Hud")
local Memo=require("src.core.game4.summary.Memo")

T.same({Shadow.rest(2)},{4,0.875,0.875},"late at night")
T.same({Shadow.rest(12)},{18,1.25,1.25},"by day")

-- src/field/field_shadow.c:173
local shadow=Shadow.new()
T.same({shadow:at(10,16)},{18,1.25,1.25},"the first tick has no fade")
T.same({shadow:at(10,17)},{18,1.25,1.25},"nothing moves within a tick")
T.same({shadow:at(10+1/30,17)},{18,1.25,1.25-1/256},"evening: only its depth shrinks, slowly")
T.same({shadow:at(10+63/30,17)},{18,1.25,1+1/256},"one step from the end")
T.same({shadow:at(10+64/30,17)},{18,1.25,1},"64 updates in all")
T.same({shadow:at(20,17)},{18,1.25,1},"and it rests")
T.same({shadow:at(20+1/30,20)},{17,1.25-1/256,1},"night: the opacity is cut to whole steps")
T.same({shadow:at(20+8/30,20)},{17,1.25-8/256,1},"an eighth of a step each update")
T.same({shadow:at(20+80/30,20)},{8,1.125,1},"80 updates")
T.same({shadow:at(5,12)},{18,1.25,1.25},"a clock that starts over does not fade")

-- src/field/field_shadow.c:414 and src/field/map_object_models.c:92
local ways={"up","down","left","right"}
local want={{0,2},{0,-2},{6,0},{-6,0}}
local small={{0,0},{0,0},{2,0},{-2,0}}
local large={{0,1},{0,-1},{10,0},{-10,0}}
for i,dir in ipairs(ways) do
  T.same({Shadow.offset(581,dir)},{0,0},"the shadow of Chikorita stays on its tile, "..dir)
  T.same({Shadow.offset(711,dir)},want[i],"that of a very large one does not, "..dir)
  T.same({Shadow.lean(581,dir)},small[i],"Chikorita's picture "..dir)
  T.same({Shadow.lean(711,dir)},large[i],"a very large one "..dir)
  T.same({Shadow.lean(0,dir)},{0,0},"nobody else moves, "..dir)
end

-- src/palette_blink.c:118
local hud=setmetatable({focus={}},{__index=Hud})
local function marks(tick) drawn=0;hud:focusIndicator(tick);return drawn end
local all=marks()
T.check(all>0,"marks that do not blink")
T.same({marks(0),marks(23),marks(24),marks(31),marks(32)},{all,all,0,0,all},"24 updates on, 8 off")

-- src/pokemon_summary_text.c:493
local text={}
setmetatable(text,{__index=function() return function(_,_,id) return tostring(id) end end})
local lines=Memo.lines(text,{trainerId=1,name="A"},{species=152,level=5,pid=77,metLevel=5,metLocation=126,metDate="2010-03-14"})
T.eq(#lines,3,"nature, meeting and characteristic: no line about its taste")
T.finish()
