-- The walks on a Battle Subway platform, from member 882 of a/0/5/7.
-- The attendant stands on (12,15) and the train's door is at (16,13).
local Binary=require("src.import.gen5.Binary")
local Scenes=require("src.core.game5.Scenes")
local Train=require("src.core.game5.field.SubwayTrain")
local Platform={}

-- +0x3139 numbers the four sides of the attendant. Movement commands:
-- the partner's approach (+0x200c), the turns towards and away from
-- the partner (+0x209b, +0x219c) and everyone's way to the door (+0x23f4).
local sides={
  {x=12,y=14,approach=0x2043,turn=0x20b0,back=0x21b5,guide=0x240d,player=0x2415,partner=0x2430},
  {x=12,y=16,approach=0x2064,turn=0x20d1,back=0x21d6,guide=0x2451,player=0x2459,partner=0x2474},
  {x=11,y=15,approach=0x2085,turn=0x20f2,back=0x21f7,guide=0x2495,player=0x249d,partner=0x24b8},
  {x=13,y=15,approach=0x2093,turn=0x2100,back=0x2205,guide=0x24d9,player=0x24e1,partner=0x24ff,
    pairGuide=0x24ef,pairPlayer=0x24f7},
}

local function side(p)
  for _,s in ipairs(sides) do if p.x==s.x and p.y==s.y then return s end end
  error("no path from this side of the attendant")
end

local function play(g,commands,spawn)
  Scenes.field(g,{script=Binary.reader(g.cart:member("a/0/5/7",882)),commands=commands,spawn=spawn})
end

-- Models 1 and 4 are Hilbert and Hilda.
local function friend(g,x,y)
  local model=g.player.gender=="girl" and 1 or 4
  return {id="partner",x=x,y=y,dir="right",lift=0,kind="actor",model=model,texture=assert(g.field.models[model])}
end

function Platform.approach(g)
  local s=side(g.player)
  play(g,{{id="partner",at=s.approach}},friend(g,2,12))
  play(g,{{id=255,at=s.turn}})
end

function Platform.turnBack(g)
  play(g,{{id=255,at=side(g.player).back}})
end

function Platform.clear(g)
  g.field:clearAnimation()
end

-- +0x1fb8: off the tiles that call the attendant again.
function Platform.aside(g)
  local p=g.player
  if p.x==12 and (p.y==14 or p.y==16) then play(g,{{id=255,at=0x1fef},{id=0,at=0x1ff7}}) end
end

-- The profile keeps the tile beside the attendant during the ride, so
-- every save between cars loads back onto the platform. +0x2505.
function Platform.board(g,partner)
  local p=g.player
  local s,dir=side(p),p.dir
  local commands={{id=0,at=partner and s.pairGuide or s.guide},
    {id=255,at=partner and s.pairPlayer or s.player}}
  if partner then commands[3]={id="partner",at=s.partner} end
  play(g,commands)
  Train.depart(g)
  g.audio:effect(0x7b3)
  Scenes.timed(g,"wipe",20/30)
  g.audio:effect(0x7b4)
  Scenes.timed(g,"wipe",30/30)
  Scenes.cover(g,"field",8)
  Train.park(g)
  p.x,p.y,p.dir=s.x,s.y,dir
  Platform.clear(g)
end

-- +0x268c.
function Platform.leave(g,partner,farewell,home)
  if home then g:place({map="zone:"..home,x=11,y=15,dir="right"})
  else
    Scenes.cover(g,"field",8)
    require("src.core.game5.activities.SubwayCar").exit(g)
  end
  Platform.clear(g)
  Scenes.reveal(g,8)
  local door={{id=255,x=16,y=13,dir="down",hidden=true},{id=255,at=0x275c}}
  if partner then
    door[3]={id="partner",x=16,y=13,dir="down",hidden=true}
    door[4]={id="partner",at=0x2777}
  end
  play(g,door,partner and friend(g,16,13))
  if partner then
    play(g,{{id=255,at=0x27a8}})
    farewell()
    play(g,{{id="partner",at=0x27c6}})
    play(g,{{id=255,at=0x27d6}})
  end
  Platform.clear(g)
end

return Platform
