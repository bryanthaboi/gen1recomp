-- Jumps, slides and emotes of the actor movement lists.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black actor movement")
local Binary=require("src.import.gen5.Binary")
local Movement=require("src.core.game5.field.Movement")

local function word(n) return string.char(n%256,math.floor(n/256)%256) end
local function play(...)
  local list=""
  for _,cmd in ipairs({...}) do list=list..word(cmd)..word(1) end
  local bytes=word(0x64)..word(255)..word(0)..word(0)..list..word(254)..word(0)
  local p={map="zone:337",x=10,y=10,dir="down",stage=6,flags={},vars={}}
  local a=Movement.new({actors=function() return {} end},p,{script=Binary.reader(bytes),commands={{id=255,at=0}}})
  local highest,ticks,icons,sound=0,0,{},a.markSound
  repeat
    local done=a:update(p,1/30)
    ticks=ticks+1
    highest=math.max(highest,a.player.lift or 0)
    if a.player.icon then icons[a.player.icon]=true end
  until done or ticks>400
  return p,highest,ticks,icons,sound
end

local p,highest,ticks=play(0x36)
T.eq(p.x..","..p.y,"9,10","one tile jump to the left")
T.eq(highest,12,"height of a jump")
T.eq(ticks,8,"length of a short jump")
p,highest=play(0x3b)
T.eq(p.x,12,"two tile jump to the right")
p,highest,ticks=play(0x2d)
T.eq(p.x..","..p.y,"10,10","a hop stays in place")
T.eq(highest,6,"height of a hop")
T.eq(ticks,16,"length of a hop")
p,highest,ticks=play(0x9a)
T.eq(p.x..","..p.y,"10,10","pickup stays in place")
T.eq(highest,4,"height of item pickup")
T.eq(ticks,20,"length of item pickup")
local spin={}
for i=1,32 do spin[i]=(i+1)%4 end
spin[33],spin[34]=0x31,0x31
p,highest,ticks=play(unpack(spin))
T.eq(p.dir,"down","transfer spin and hops face down")
T.eq(ticks,48,"transfer spin completes both hops")
p=play(1,71,0xa7,72)
T.eq(p.y..p.dir,"9down","a slide keeps the way it faces")
local _,_,_,icons,sound=play(0xa0)
T.eq(icons[52],true,"third emote")
T.eq(sound,0x731,"sound of the third emote")
for _,cmd in ipairs({0x2d,0x36,0x3b,0x9a,0xa0,0xa7,0xaa}) do T.eq(Movement.supports(cmd),true,"known movement "..cmd) end
T.eq(Movement.supports(0x1f0),false,"unknown movement")
T.finish()
