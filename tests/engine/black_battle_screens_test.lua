-- Black and White battles: HP bars in the party list and the Ball that was
-- thrown (issue 3283).
package.path="./?.lua;./?/init.lua;"..package.path
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black battle screens")
local Party=require("src.core.game5.battle.BattleParty")
local Effects=require("src.core.game5.battle.Effects")
local Capture=require("src.core.game5.battle.Capture")
local function noop() end

-- The gauge's cell has a black trough, so the fill has to come after it.
local drawn={}
local art=setmetatable({digits={width=function() return 8 end,draw=noop},screen=noop,
  cell=function(id) if id==2 then drawn[#drawn+1]="gauge" end end},{__index=function() return {} end})
local font={width=function() return 8 end,draw=noop}
local controls={roster=art,view={font=font},drawPart=noop,cursor=noop,icons={}}
local rectangle=love.graphics.rectangle
love.graphics.rectangle=function(_,x,y,w) drawn[#drawn+1]=("%d,%d,%d"):format(x,y,w) end
local Icon=require("src.core.game5.battle.PartyIcon")
local draw,condition=Icon.draw,Icon.condition
Icon.draw,Icon.condition=noop,function() end
local mon={id=504,level=9,hp=18,maxHp=18,gender=0,moves={}}
local b={p={party={mon}},hero=mon,cursor=1,roster={page="party",order={1}},allies={mon},label=function() return "Patrat" end,msg=function() return "" end}
Party.draw(controls,b,0)
T.eq(drawn[1],"gauge","the gauge first")
T.eq(drawn[2],"64,27,48","then a full bar")
T.eq(drawn[3],"64,28,48","two rows high")
love.graphics.rectangle=rectangle
Icon.draw,Icon.condition=draw,condition

-- BTLV_EFFVM_ResolveParticleKey in White: release, suction, closing flash,
-- flying Ball and opening of a Great Ball, a Poké Ball and a Dream Ball.
for ball,keys in pairs({[3]={5,31,54,56,57},[4]={6,32,58,60,61},[25]={27,45,142,144,145}}) do
  for i,id in ipairs({6,32,58,60,61}) do T.eq(Effects.ball(id,ball),keys[i],"effect "..id.." of Ball "..ball) end
end
T.eq(Effects.ball(32,20),32,"a Ball without its own suction")
T.eq(Effects.ball(6),6,"a Pokémon without a Ball uses the standard one")

-- The last Great Ball is gone from the Bag, which selects the Poké Ball.
local shown
local actor=Capture.actor
Capture.actor=function(_,id) shown=id return noop end
local effects=Effects.new({})
effects.draw=noop
effects:capture({caught=true,ballId=4,foe={ball=3},elapsed=0},{foeX=0,foeY=0,foeW=18.6})
T.eq(shown,3,"the caught Ball stays a Great Ball")
effects:capture({ballId=4,foe={},effect={ballId=2,shakes=1},elapsed=Capture.fall/60+1},{foeX=0,foeY=0,foeW=18.6})
T.eq(shown,2,"an Ultra Ball shakes")
Capture.actor=actor
T.finish()
