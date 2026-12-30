-- The Trainer Card: its stars, both sides, how it turns, and the signature
-- by stylus and by pad. Played frame by frame. Needs HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold Trainer Card")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then return T.finish() end
love=setmetatable({},{__index=require("tests.love_stub")})
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Input=require("src.core.Input")
Input:init()
love.mouse={isDown=function() return false end}
local Art=require("src.core.game4.UiArt")
local Card=require("src.core.game4.TrainerCard")
local Dialogue=require("src.core.game4.Dialogue")
local Graphics=require("src.import.gen5.Graphics")
local Profile=require("src.core.game4.Profile")
local Records=require("src.core.game4.Records")
local Signature=require("src.core.game4.Signature")
local check,eq=T.check,T.eq
local text=Dialogue.new(cart)

local function player()
  local p=Profile.new(0,"Ethan")
  p.trainerId,p.flags,p.vars,p.money,p.started,p.playtime,p.dex=42,{},{},12345,"Sep 07, 2026",3*3600+65,true
  p.caught,p.settings={},{2}
  return p
end
local function row(rows,word) for _,r in ipairs(rows) do if r[1]==word then return r end end end

-- ------- stars and colours
do
  local p=player()
  eq(Card.stars(p),0,"a new card has no star")
  p.flags["2404"]=true
  eq(Card.stars(p),1,"the Hall of Fame gives one")
  for id=1,493 do p.caught[tostring(id)]=true end
  p.caught["10"]=nil
  eq(Card.stars(p),1,"one Pokémon short of the National Pokédex")
  p.caught["10"]=true
  for _,id in ipairs({151,251,385,386,489,490,491,492,493}) do p.caught[tostring(id)]=nil end
  eq(Card.stars(p),2,"the mythical ones don't count")
  local frontier=Profile.get(p,"frontier")
  frontier.stats={["2"]=99,["3"]=100}
  eq(Card.stars(p),2,"99 wins on end are too few, and odd numbers are something else")
  frontier.stats["8"]=100
  frontier.stats["0"]=150
  eq(Card.stars(p),3,"the Frontier gives one star, however many streaks")
  p.flags["241"]=true
  p.flags["388"]=true
  eq(Card.stars(p),5,"five stars at most")
  -- The palettes really differ, and only in the rows that the card uses.
  local seen={}
  for _,flags in ipairs({{},{["2404"]=true},{["2404"]=true,["241"]=true}}) do
    p=player()
    p.flags=flags
    local pal=Card.palette(cart,p)
    eq(#Graphics.nclr(pal).colors,256,"a whole palette")
    check(not seen[pal],"another star has other colours")
    seen[pal]=true
  end
  p=player()
  p.dex=nil
  check(not seen[Card.palette(cart,p)],"and so has a card without a Pokédex")
end

-- ------- what it says
do
  local p=player()
  Records.score(p,25)
  local front,back=Card.rows(p,text)
  eq(row(front,"ID No.")[4],"00042","the ID")
  eq(row(front,"MONEY")[4],"$12345","the money")
  eq(row(front,"SCORE")[4],"500","the score is record 2")
  eq(row(front,"POKéDEX")[4],"0","the Pokédex")
  eq(row(front,"ADVENTURE STARTED")[4],"Sep. 07, 2026","the day it began")
  p.dex=nil
  eq(row((Card.rows(p,text)),"POKéDEX"),nil,"no Pokédex, no row")
  eq(back[1][4],"--- --, ----","no debut yet")
  eq(back[2][4],"--:--","at no time")
  p.flags["2404"]=true
  Profile.get(p,"hallOfFame").teams={{mons={},date="2026-12-05"}}
  front,back=Card.rows(p,text)
  eq(back[1][4],"Dec. 05, 2026","the oldest team tells the day")
  eq(back[2][4],"--:--","but not the time")
  p.debut="2026-11-30 09:07"
  front,back=Card.rows(p,text)
  eq(back[1][4].." "..back[2][4],"Nov. 30, 2026 9:07","the debut")
  local r=Profile.get(p,"records")
  r["20"],r["21"],r["22"],r["23"],r["26"],r["28"],r["33"]=3,5,2,3,1,1,2
  front,back=Card.rows(p,text)
  eq(row(back,"TIMES LINKED")[4],"11","links")
  eq(row(back,"LINK BATTLES")[4],"2","won")
  eq(row(back,"W")[4],"4","lost")
  eq(row(back,"LINK TRADES")[4],"3","trades")
  p.started="--"
  eq(row((Card.rows(p,text)),"ADVENTURE STARTED")[4],"--","an old save")
end

-- ------- turning it
local function game(p,single)
  local self={cart=cart,player=p,sounds={},volumes={},dualScreen=not single,stylus=false}
  self.audio={effect=function(_,id) self.sounds[#self.sounds+1]=id end,
    fadeMusic=function(_,to) self.volumes[#self.volumes+1]=to end}
  return self
end
local function run(g,n) for _=1,n or 1 do if g.pc then g.pc:update(1/30) end end end
local function key(g,k,n) g.pc:action(k); run(g,n or 1) end
local function touch(g,x,y,n) g.pc:pointer(x,y); run(g,n or 1) end
do
  local g=game(player())
  local closed
  local card=Card.open(g,function() closed=true end)
  run(g,3)
  check(card.uncovered[2]>0 and card.uncovered[1]==0,"the lower screen comes first")
  run(g,12)
  eq(card.uncovered[1],192,"then the upper one")
  eq(g.sounds[1],1684,"with a sound")
  eq(g.volumes[1],42,"and softer music")
  check(not card.back,"the front")
  key(g,"z",30)
  check(not card.back,"A does nothing on the front")
  key(g,"right",1)
  eq(g.sounds[2],1685,"the sound of turning")
  run(g,7)
  check(card.scale[1]<0.1 and not card.back,"8 frames squeeze it to nothing")
  run(g,4)
  check(card.back and card.label==2,"then it shows the other side")
  run(g,20)
  check(card.back and not card.scale,"and is whole again")
  touch(g,100,100,30)
  check(not card.back,"touching the card turns it too")
  touch(g,50,180,30)
  check(not card.back and not card.message,"nothing to sign on the front")
  local colon=0
  for _=1,30 do run(g); if card.colon then colon=colon+1 end end
  eq(colon,15,"the colon is there half of the time")
  key(g,"x",1)
  check(not closed,"it closes with both screens")
  run(g,14)
  check(closed and not g.pc,"and is gone")
  eq(g.sounds[#g.sounds],2368,"with a sound")
  eq(g.volumes[#g.volumes],127,"the music is as it was")
end
-- With one screen the case is the third side.
do
  local g=game(player(),true)
  local card=Card.open(g)
  run(g,14)
  key(g,"right",30)
  check(card.back and not card.above,"front, back")
  touch(g,100,100,2)
  check(card.above,"the badges")
  touch(g,100,180,2)
  check(not card.above and not card.back,"and the front again")
  key(g,"left",30)
  key(g,"left",2)
  key(g,"x",14)
  eq(g.pc,nil,"B closes it from the badges as well")
end

-- ------- the signature
local function dots(p) local n=0 for _ in pairs(Signature.unpack(p.signature)) do n=n+1 end return n end
do
  local set={}
  for i=1,400 do set[(i*7919)%(192*64)]=true end
  local packed=Signature.pack(set)
  check(Signature.valid(packed),"what is kept is valid")
  local same,back=true,Signature.unpack(packed)
  for i=0,192*64-1 do if set[i]~=back[i] then same=false end end
  check(same,"and comes back dot by dot")
  check(not Signature.exists({signature=Signature.pack({})}),"an empty one is none")
  local greens={}
  for tick=0,19 do greens[#greens+1]=Signature.green(tick) end
  eq(table.concat(greens," "),"15 18 21 23 24 24 23 21 18 15 12 9 7 6 6 7 9 12 15 15","the edge of DONE swells and fades")
  for _,bad in ipairs({"",3,packed:sub(2),packed:sub(2).."g",{}}) do
    check(not Signature.exists({signature=bad}),"a broken one is none")
  end

  local p=player()
  local g=game(p)
  local card=Card.open(g)
  run(g,14)
  key(g,"left",30)
  key(g,"z",1)
  local limit=0
  while not card.prompt and limit<400 do run(g); limit=limit+1 end
  check(card.prompt and card.bare,"it asks whether to sign, and hides its buttons")
  key(g,"x",12)
  check(g.pc==card and not card.bare and not card.message,"no")
  touch(g,50,180,200)
  key(g,"z",60)
  local sign=g.pc
  check(sign~=card and sign.dots,"yes opens the page to write on")
  local rest
  sign.touching=function() if rest then return rest[1],rest[2] end end
  local function stroke(list)
    touch(g,list[1][1],list[1][2])
    for i=2,#list do rest=list[i]; run(g) end
    rest=nil
    run(g,2)
  end
  g.sounds={}
  stroke({{60,90},{100,90}})
  local n=0
  for _ in pairs(sign.dots) do n=n+1 end
  eq(n,2*42,"a stroke is two dots high")
  check(sign.dots[(90-72+1)*192+(60-32+1)] and not sign.dots[(90-72)*192+(60-32)],"one below and beside the tip")
  eq(#g.sounds,1,"the pen scratches once on a straight line")
  stroke({{20,60},{28,68}})
  local after=0
  for _ in pairs(sign.dots) do after=after+1 end
  eq(after,n,"nothing is written beside the card")
  stroke({{60,120},{60,120}})
  after=0
  for _ in pairs(sign.dots) do after=after+1 end
  eq(after,n+4,"a tap leaves a dot")
  touch(g,230,180,200)
  check(sign.prompt,"DONE asks whether it is right")
  key(g,"x",200)
  check(sign.prompt,"if not, whether to rub it out")
  key(g,"x",12)
  check(next(sign.dots) and not sign.bare,"no goes on with it")
  key(g,"x",200)
  key(g,"x",200)
  key(g,"z",12)
  eq(next(sign.dots),nil,"yes clears it")
  eq(p.signature,nil,"nothing is kept so far")

  -- By pad: the first arrow brings the hand, and A writes.
  key(g,"right",2)
  check(sign.hand and not sign.hand.down,"the hand")
  local x=sign.hand.x
  key(g,"right",1)
  eq(sign.hand.x,x+2,"an arrow moves it")
  local isDown=Input.isDown
  Input.isDown=function(_,k) return k=="a" or k=="right" end
  run(g,20)
  Input.isDown=isDown
  run(g,2)
  check(next(sign.dots),"and A writes as long as it is held")
  key(g,"x",200)
  key(g,"z",60)
  check(g.pc==card and card.back,"back on the back side")
  check(Signature.exists(p) and dots(p)>30,"signed")
  eq(Records.get(p,115),1,"a card that was signed")
  eq(Records.get(p,2),1,"counts for the score")
  check(card.uncovered[1]==192,"the card is out again")
  key(g,"z",200)
  key(g,"z",9)
  local kept=p.signature
  run(g,200)
  check(card.prompt and card.message.text:find("erased",1,true),"signing again warns")
  key(g,"x",12)
  eq(p.signature,kept,"and no leaves it")
end

-- ------- its pictures are all there
for id=0,15 do
  local cells=require("src.import.gen5.Cells").parse(Art.member(cart,"a/0/4/9",58))
  local moves=assert(require("src.import.gen5.Animation").nanr(Art.member(cart,"a/0/4/9",59)))
  for _,frame in ipairs(moves.animations[id+1].frames) do
    check(cells.cells[frame.cell_id+1]~=nil,"badge "..id.." has its cell")
  end
end
return T.finish()
