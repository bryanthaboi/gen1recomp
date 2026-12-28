-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/move_pictures_test.lua
-- Runs the pictures of every move from both sides without a screen.
local T=require("tests.harness").suite("HeartGold move pictures")
local A=require("src.core.game4.battle.Animation")
local Show=require("src.core.game4.battle.anim.Show")
local System=require("src.core.game4.battle.anim.System")

T.check(Show.fails({category=2},57) and not Show.fails({category=0},57),"only a status move is refused")
T.check(Show.fails({category=0},27) and not Show.fails({category=0},762),"no effect, no pictures")

local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Rules=require("src.core.game4.battle.Rules")
local Art=require("src.core.game4.UiArt")
local Cells=require("src.import.gen5.Cells")
local Particles=require("src.core.game4.battle.Particles")

-- A battle as far as the timeline needs one. Any roll would be an error: the
-- pictures have random numbers of their own.
local function battle(double)
  local function mon(species) return Rules.mon(cart,species,30) end
  local b={cart=cart,animated=true,player={settings={1,0},party={{species=155},{species=158}}},active=1,followerSlot=1,
    random=function() error("the pictures used a battle roll") end}
  function b:isAlly(who) return who==self.ally or self.double and who==self.allies[2] end
  function b:position(who) return self:isAlly(who) and 1 or 2,1 end
  function b:recordAt(side,slot) return side==1 and self.player.party[slot] or nil end
  b.ally,b.foe=mon(155),mon(16)
  if double then
    b.double=true
    b.allies,b.foes={b.ally,mon(158)},{b.foe,mon(74)}
  end
  return b
end

-- What a run needs from the cartridge. Each is opened once.
local seen={}
local function once(key,open)
  if seen[key] then return end
  seen[key]=true
  local ok,problem=pcall(open)
  T.check(ok,key..": "..tostring(problem))
end
local function sources(record)
  for _,frame in ipairs(record) do
    for _,layer in ipairs({frame.bg2,frame.bg3}) do
      local image=layer.image
      if type(image)=="table" and image.char then
        once("background "..image.char.."/"..image.palette.."/"..image.screen,function()
          for _,id in ipairs({image.char,image.palette,image.screen}) do Art.member(cart,"a/0/0/7",id) end
        end)
      end
    end
    for _,s in ipairs(frame.sprites) do
      if s.cell then
        once("prop "..s.char.."/"..s.pal.."/"..s.cell.."/"..s.index,function()
          Art.member(cart,"a/0/2/2",s.char) Art.member(cart,"a/0/2/3",s.pal)
          assert(Cells.parse(Art.member(cart,"a/0/2/4",s.cell)).cells[s.index+1],"no such cell")
        end)
      end
    end
    for _,list in ipairs(frame.parts) do
      local bank=(list.path=="a/0/9/6" and 1000 or 0)+list.id
      for i=1,#list,14 do
        if not seen[bank*256+list[i]] then
          once(bank*256+list[i],function() assert(Particles.bank(cart,bank).textures[list[i]],"no such texture") end)
        end
      end
    end
  end
end

-- Every move as a battle plays it, ours and theirs.
local b=battle()
local bad,quiet,longest={},0,0
for id=1,467 do
  local move=Rules.move(cart,id,{})
  for side=1,2 do
    local user,target=b.ally,b.foe
    if side==2 then user,target=target,user end
    b.anim=nil
    A.action(b,user,target,move,nil,user.hp,target.hp)
    local show=b.anim.shows and b.anim.shows[1]
    if not show or next(show.record.missing) then bad[#bad+1]=id..":"..side
    else
      sources(show.record)
      longest=math.max(longest,show.length)
      if #show.sounds==0 then quiet=quiet+1 end
    end
  end
end
T.same(bad,{},"all 467 moves from both sides")
T.check(longest>200 and longest<400,"the longest takes "..longest.." ticks")
T.check(quiet<12,quiet.." runs without a sound")

-- The other turn of a move, all weathers, and the scripts that belong to no
-- move. Double battles are in move_pictures_double_test.
local Pictures=require("tests.gen4.support.pictures")
local ctx=Pictures.ctx
local function sweep(label,...) T.same(Pictures.sweep(cart,...),{},label) end
sweep("the other variant","a/0/1/0",1,467,false,1)
for weather=1,4 do sweep("Weather Ball in weather "..weather,"a/0/1/0",311,311,false,0,weather) end
sweep("effects of no move","a/0/6/1",1,42,false)
sweep("effects of no move, doubles","a/0/6/1",1,42,true)

-- The same numbers every time, and another picture with another seed.
local function fingerprint(seed)
  local c=ctx(0) c.seed=seed
  local record=System.run(cart,"a/0/1/0",126,c)
  local sum=0
  for i,frame in ipairs(record) do
    for _,list in ipairs(frame.parts) do for k=1,#list,14 do sum=(sum*31+list[k+1]*i+list[k+2])%1e9 end end
  end
  return sum
end
T.eq(fingerprint(1),fingerprint(1),"a run repeats itself")
T.check(fingerprint(1)~=fingerprint(2),"particles use the seed")
local tackle=System.run(cart,"a/0/1/0",33,ctx(0))
T.same({tackle.hit,tackle.length},{9,32},"Tackle hits on tick 9 of 32")

-- A substitute goes away for its owner's move and comes back.
local function shows(anim)
  local list={}
  for i,show in ipairs(anim.shows or {}) do list[i]=show.length end
  return #list
end
local function image(show,battler,tick)
  local pic=show.record[tick].pics[battler].image
  return type(pic)=="table" and pic.mode or "own"
end
b.anim,b.ally.volatile.substitute=nil,10
A.action(b,b.ally,b.foe,Rules.move(cart,33,{}),nil,b.ally.hp,b.foe.hp)
T.eq(shows(b.anim),5,"out, back, Tackle, out and back")
T.same({image(b.anim.shows[1],0,1),image(b.anim.shows[2],0,1),image(b.anim.shows[3],0,1),image(b.anim.shows[5],0,1)},
  {2,"own","own",2},"who stands there")
b.anim=nil
A.action(b,b.foe,b.ally,Rules.move(cart,33,{}),nil,b.foe.hp,b.ally.hp)
T.eq(image(b.anim.shows[1],0,1),2,"the substitute takes the foe's Tackle")
b.ally.volatile.substitute,b.ally.volatile.shielded=nil,true
b.anim=nil
A.action(b,b.foe,b.ally,Rules.move(cart,33,{}),nil,b.foe.hp,b.ally.hp)
T.eq(shows(b.anim),3,"it breaks: Tackle, gone, and the owner returns")
b.ally.volatile.shielded=nil

b.anim,b.ally.volatile.substitute=nil,10
A.action(b,b.ally,b.foe,Rules.move(cart,164,{}),348,b.ally.hp,b.foe.hp)
T.eq(shows(b.anim),1,"a new substitute has no one to change places with")
T.eq(b.anim.shows[1].length,System.run(cart,"a/0/6/1",25,ctx(0)).length,"it uses the script for that")
b.ally.volatile.substitute=nil

-- Three hits, each with its pictures and its share of the damage.
local full=b.foe.hp
b.foe.hp,b.hits,b.anim=full-9,{2,3,4},nil
A.action(b,b.ally,b.foe,Rules.move(cart,154,{}),nil,b.ally.hp,full)
T.eq(shows(b.anim),3,"Fury Swipes three times")
local levels={(A.hp(b,b.foe))}
for _,show in ipairs(b.anim.shows) do
  b.anim.frame=show.at+show.length
  levels[#levels+1]=A.hp(b,b.foe)
end
b.anim.frame=b.anim.length
levels[#levels+1]=A.hp(b,b.foe)
T.same(levels,{full,full,full-2,full-5,full-9},"HP goes down after each")
b.foe.hp,b.hits=full,nil

-- Messages with pictures of their own.
local function count(outcome,move,user)
  b.anim=nil
  A.action(b,user or b.ally,b.foe,move and Rules.move(cart,move,{}),outcome,b.ally.hp,full)
  return shows(b.anim)
end
T.eq(count(63,77),2,"PoisonPowder, then poison")
T.eq(count(76,77),0,"already poisoned: nothing to see")
T.eq(count(130),1,"fully paralyzed")
T.eq(count(805),1,"the sandstorm rages")
T.eq(count(908),1,"Leftovers")
T.eq(count(false),0,"no pictures for a move that never came")
-- What the rules tell the pictures lasts for one action.
b.look,b.hits={variant=1},{1}
count(nil,33)
T.check(b.look==nil and b.hits==nil,"hints are used up")
b.look={about=b.ally}
count(762,276)
T.check(b.anim.stat==b.ally,"Superpower weakens its user")
-- Secret Power looks like another move on each ground, Tri Attack elsewhere.
local function secret(terrain)
  b.terrain=terrain
  count(nil,290)
  return b.anim.shows[1].length
end
local function plain(id) count(nil,id) return b.anim.shows[1].length end
T.same({secret(2),secret(7),secret(24)},{plain(302),plain(352),plain(161)},"Secret Power on grass, water and nowhere")
b.terrain=nil
b.player.settings[2]=1
T.eq(count(63,77),0,"Battle Scene off")
b.player.settings[2]=0
b=battle(true)
A.action(b,b.allies[2],b.foes[2],Rules.move(cart,89,{}),nil,b.allies[2].hp,b.foes[2].hp)
T.check(b.anim.shows and b.anim.shows[1].record[1].pics[3],"Earthquake in a double battle")
T.finish()
