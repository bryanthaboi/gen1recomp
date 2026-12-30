-- The order an attack is told in: what is said, seen and lost, one after the
-- other, as battle_controller_player.c and its sub-scripts have it.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/pages_test.lua
-- HEARTGOLD_PAGES=1 prints every timeline.
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold pages of an attack")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then print("SKIP pages_test (set HEARTGOLD_ROM)") return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local Animation=require("src.core.game4.battle.Animation")
local Battle=require("src.core.game4.battle.Battle")
local Holding=require("src.core.game4.battle.Holding")
local Motion=require("src.core.game4.battle.MotionView")
local Report=require("src.core.game4.battle.Report")
local Rules=require("src.core.game4.battle.Rules")
local Run=require("tests.gen4.support.battle_run")
local Show=require("src.core.game4.battle.anim.Show")
local Trainer=require("src.core.game4.battle.Trainer")

-- Messages are known by their number.
local numbers={}
local function squeeze(text) return (text:gsub("%s+"," "):gsub(" $","")) end
local line,refusal,text=Report.line,Report.refusal,Battle._text
function Report.line(b,id,r)
  local words=line(b,id,r)
  if words and not (type(id)=="table" and id.lines) then numbers[squeeze(words)]=type(id)=="table" and id.id or id end
  return words
end
function Report.refusal(b,user,words,id,name)
  local said=refusal(b,user,words,id,name)
  numbers[squeeze(said)]=id
  return said
end
function Battle._text(self,id,...)
  local words=text(self,id,...)
  numbers[squeeze(words)]=numbers[squeeze(words)] or id
  return words
end
local new=Show.new
function Show.new(b,user,target,move,dealt,effect,dolls)
  local show=new(b,user,target,move,dealt,effect,dolls)
  if show then show.tag=effect and {"fx "..effect,user} or {"move "..move.id,user} end
  return show
end

local cries={effect=function() end,stopEffect=function() end,cry=function() end,cryPlaying=function() end}
setmetatable(cries,{__index=function() return function() end end})
local function plain(mon,name)
  mon.name=name
  mon.ability,mon.primary,mon.secondary=0,0,0
  mon.maxHp,mon.hp,mon.level=200,200,30
  mon.attack,mon.defense,mon.specialAttack,mon.specialDefense,mon.speed=50,50,50,50,50
  mon.stages,mon.volatile,mon.status,mon.sleep={},{},nil,nil
  Holding.give(cart,nil,mon,nil)
  return mon
end
-- Every chance comes up, nothing is critical and nobody misses.
local function sure(n) return n==100 and 1 or n end

local function who(b,mon)
  for i=1,2 do
    if b.double and mon==b.allies[i] then return "A"..i elseif b.double and mon==b.foes[i] then return "F"..i end
  end
  return mon==b.ally and "A" or mon==b.foe and "F" or "?"
end

-- Plays one attack until the next action would start and writes down what
-- happened: "used", message numbers, "move 33 A", "fx 5 F" for other pictures,
-- "hit F", "F 150" for an HP bar on its way and "F sinks". "text" is any other
-- message, like what a trainer says.
local function watch(b,attack)
  local log,seen={},{}
  local function note(words) log[#log+1]=words end
  local said
  for _=1,20000 do
    local a=b.anim
    if a and a.frame>=0 then
      local due={}
      local function cue(at,words) due[#due+1]={at,words,#due} end
      for _,show in ipairs(a.shows or {}) do
        if show.at<=a.frame and not seen[show] then seen[show]=true cue(show.at,show.tag[1].." "..who(b,show.tag[2])) end
      end
      for i,at in ipairs(a.flickers or {}) do
        if at<=a.frame and not seen[a.flickers] then seen[a.flickers]={} end
        if at<=a.frame and not seen[a.flickers][i] then seen[a.flickers][i]=true cue(at,"hit "..who(b,a.target)) end
      end
      for mon,bar in pairs(a.bars or {}) do
        while bar do
          if bar.at<=a.frame and not seen[bar] then
            seen[bar]={}
            if bar.before~=bar.after then cue(bar.at,who(b,mon).." "..bar.after) end
          end
          if bar.faint and bar.faint<=a.frame and not seen[bar].sunk then seen[bar].sunk=true cue(bar.faint,who(b,mon).." sinks") end
          bar=bar.earlier
        end
      end
      table.sort(due,function(x,y) return x[1]<y[1] or x[1]==y[1] and x[3]<y[3] end)
      for _,row in ipairs(due) do note(row[2]) end
    end
    if b.printer and b.printer~=said and b.printer.done then
      said=b.printer
      local words=squeeze(b.message or "")
      local id=numbers[words]
      local rest
      for known,number in pairs(numbers) do
        if not id and words~="" and known:sub(1,#words)==words then id=number end
        rest=rest or known~=words and known:sub(-#words)==words
      end
      if id or not rest then note(id and tostring(id) or words:find(" used ",1,true) and "used" or "text") end
    end
    if b.phase=="choose" or b.phase=="done" then break end
    b:update(1/60)
  end
  return table.concat(log,", ")
end

local function player()
  local p={name="Ethan",gender=0,map=33,x=665,z=404,starter=155,level=30,inventory={},settings={1,0,0},money=1000}
  return p
end
local function finish(b)
  for _=1,20000 do if b.phase=="choose" then return b end b:update(1/30) end
  error("the battle did not begin")
end
local world={audio=cries,world={tile=function() return 0x102 end},followerVisible=function() return false end}
local function single(party)
  local p=player()
  p.party=party
  local b=Battle.new(cart,p,19,30)
  world.player=p
  b:start(world)
  finish(b)
  plain(b.ally,"MINE") plain(b.foe,"THEIRS")
  b.random=sure
  return b
end

local wanted=os.getenv("HEARTGOLD_PAGES")
-- setup can change the battle. The foe uses Splash after it, unless told.
local function check(name,id,expected,setup,foeMove)
  local b=single()
  b.ally.speed=80
  if setup then setup(b.ally,b.foe,b) end
  b.foe.moves={Rules.move(cart,foeMove or 150,b.foe.pp)}
  local ok,log=pcall(function()
    b:_act(Rules.move(cart,id,b.ally.pp))
    return watch(b)
  end)
  if wanted then print(name..": "..tostring(log)) end
  T.eq(log,expected,name)
  return b
end

-- Two against two. Only A1 does something; the others use Splash.
local twins
for id=1,700 do if not twins and Trainer.isDouble(cart,id) then twins=id end end
local function checkDouble(name,id,at,expected,setup)
  local p=player()
  p.party={{species=19,level=30,moves={33},pid=0,exp=1},{species=16,level=30,moves={33},pid=0,exp=1}}
  local b=Battle.trainer(cart,p,twins)
  world.player=p
  b:start(world)
  finish(b)
  for i=1,2 do plain(b.allies[i],"MINE"..i) plain(b.foes[i],"THEIRS"..i) end
  b.allies[1].speed,b.allies[2].speed,b.foes[1].speed,b.foes[2].speed=90,80,70,60
  b.random=sure
  if setup then setup(b.allies[1],b.allies[2],b.foes[1],b.foes[2],b) end
  b.allies[2].moves={Rules.move(cart,150,b.allies[2].pp)}
  for i=1,2 do b.foes[i].moves={Rules.move(cart,150,b.foes[i].pp)} end
  b.allies[1].moves={Rules.move(cart,id,b.allies[1].pp)}
  local ok,log=pcall(function()
    b:_act(b.allies[1].moves[1],at and b.foes[at] or b.foes[1])
    b:_act(b.allies[2].moves[1],b.allies[2])
    return watch(b)
  end)
  if wanted then print(name..": "..tostring(log)) end
  T.eq(log,expected,name)
  return b
end

local function crit(n) return (n==100 or n==16) and 1 or n end

-- ------- hits
check("a plain hit",33,"used, move 33 A, hit F, F 184, used, 795")
check("critical, then how effective",33,"used, move 33 A, hit F, F 187, 774, 779, used, 795",function(_,foe,b) foe.primary,foe.secondary,b.random=5,5,crit end)
check("a burn after the effectiveness",52,"used, move 52 A, hit F, F 174, 780, fx 3 F, 85, used, 795, 95, fx 3 F, F 149",function(_,foe) foe.primary,foe.secondary=12,12 end)
check("Anger Point",33,"used, move 33 A, hit F, F 173, 774, fx 12 F, 1093, used, 795",function(_,foe,b) foe.ability,b.random=83,crit end)
check("Endure",33,"used, move 33 A, hit F, F 1, 445, used, 795",function(_,foe) foe.hp,foe.volatile.enduring=5,true end)
check("Rage",33,"used, move 33 A, hit F, F 184, 363, used, 795",function(_,foe) foe.volatile.rage=true end)
check("Static",33,"used, move 33 A, hit F, F 184, fx 5 A, 123, used, 795",function(_,foe) foe.ability=9 end)
check("lower stats share their arrows",276,"used, move 276 A, hit F, F 130, 780, fx 13 A, 762, 762, used, 795")
check("several hits",3,"used, move 3 A, hit F, F 191, move 3 A, hit F, F 182, move 3 A, hit F, F 173, move 3 A, hit F, F 164, move 3 A, hit F, F 155, 46, used, 795")
check("several hits and a fall",3,"used, move 3 A, hit F, F 11, move 3 A, hit F, F 2, move 3 A, hit F, F 0, 46, F sinks, 31, 1",function(_,foe) foe.hp=20 end)
check("a miss",33,"used, 12, used, 795",function(_,_,b) b.random=function(n) return n end b.ally.stages.accuracy=-6 end)
check("Protect",33,"used, 15, used, 795",function(_,foe) foe.volatile.protected=true end)
check("the turn ends with a burn",33,"used, move 33 A, hit F, F 184, used, 795, 95, fx 3 F, F 159",function(_,foe) foe.status="burn" end)

-- ------- the user's own HP
check("recoil",36,"used, move 36 A, hit F, F 160, A 190, 279, used, 795")
check("recoil when both fall",36,"used, move 36 A, hit F, F 0, A 0, 279, F sinks, 31, A sinks, 30, 36, 34, 38, 37",function(ally,foe) ally.hp,foe.hp=1,10 end)
check("a drain",202,"used, move 202 A, hit F, F 182, A 29, 82, used, 795",function(ally) ally.hp=20 end)
check("a crash",26,"used, 12, 268, A 175, used, 795",function(_,_,b) b.random=function(n) return n end end)
check("Belly Drum",187,"used, move 187 A, A 100, fx 12 A, 449, used, 795")
check("Rest",156,"used, move 156 A, 205, A 200, 184, used, 795",function(ally) ally.hp=50 end)
check("Recover",105,"used, move 105 A, A 150, 184, used, 795",function(ally) ally.hp=50 end)
check("Pain Split",220,"used, move 220 A, A 125, F 125, 820, used, 795",function(ally) ally.hp=50 end)
check("Curse of a Ghost",174,"used, move 174 A, A 100, 417, used, 795, 424, fx 30 F, F 150",function(ally) ally.primary=7 end)
check("Explosion",153,"A 0, used, move 153 A, hit F, F 0, F sinks, 31, A sinks, 30, 36, 34, 38, 37")
check("Explosion against a Ghost",153,"A 0, used, move 153 A, 27, A sinks, 30, 36, 34, 38, 37",function(_,foe) foe.primary,foe.secondary=7,7 end)
check("Memento",262,"A 0, used, move 262 A, fx 13 F, 765, 765, A sinks, 30, 36, 34, 38, 37")
check("Destiny Bond and Grudge",33,"used, move 33 A, hit F, F 0, 391, A 0, 568, A sinks, 30, F sinks, 31, 36, 34, 38, 37",function(_,foe) foe.hp,foe.volatile.bond,foe.volatile.grudge=5,true,true end)

-- ------- substitutes, Magnitude and what is held
check("making a substitute",164,"used, fx 25 A, A 150, 348, used, 795")
check("a substitute holds",33,"used, move 33 A, hit F, 354, used, 795",function(_,foe) foe.volatile.substitute=100 end)
check("a substitute breaks at the first of two",24,"used, move 24 A, hit F, 354, fx 26 F, fx 16 F, 357, move 24 A, hit F, F 180, 780, 46, used, 795",function(_,foe) foe.volatile.substitute=3 end)
check("Magnitude",222,"used, 448, move 222 A, hit F, F 196, used, 795")
check("a Sitrus Berry",33,"used, move 33 A, hit F, F 85, fx 10 F, F 135, 899, used, 795",function(_,foe) foe.hp=101 Holding.give(cart,nil,foe,158) end)
check("a Lum Berry",79,"used, move 79 A, fx 1 F, 47, fx 10 F, 887, used, 795",function(_,foe) Holding.give(cart,nil,foe,157) end)

-- What is held, before and after the HP bar.
check("a Wacan Berry",85,"used, move 85 A, hit F, fx 10 F, 1131, F 172, 780, fx 5 F, 120, used, 795",function(_,foe) foe.primary=11 Holding.give(cart,nil,foe,186) end)
check("a Focus Sash",33,"used, move 33 A, hit F, F 1, fx 10 F, 912, used, 795",function(_,foe) foe.maxHp,foe.hp=5,5 Holding.give(cart,nil,foe,275) end)
check("Shell Bell",33,"used, move 33 A, hit F, F 184, fx 10 A, A 102, 908, used, 795",function(mon) mon.hp=100 Holding.hold(cart,mon,253) end)
check("Life Orb",33,"used, move 33 A, hit F, F 179, A 180, used, 795",function(mon) Holding.hold(cart,mon,270) end)
check("a Jaboca Berry",33,"used, move 33 A, hit F, F 184, fx 10 F, A 175, 1160, used, 795",function(_,foe) Holding.give(cart,nil,foe,211) end)
check("Rough Skin",33,"used, move 33 A, hit F, F 184, A 175, 672, used, 795",function(_,foe) foe.ability=24 end)
check("Synchronize",86,"used, move 86 A, fx 5 F, 120, fx 5 A, 123, used, 795",function(_,foe) foe.ability=28 end)
check("Volt Absorb",85,"used, F 150, 635, used, 795",function(_,foe) foe.ability,foe.hp=10,100 end)
check("Motor Drive",85,"used, fx 12 F, 622, used, 795",function(_,foe) foe.ability=78 end)
check("Levitate",89,"used, 21, used, 795",function(_,foe) foe.ability=26 end)
check("a Quick Claw",33,"fx 10 A, used, move 33 A, hit F, F 184, used, 795",function(mon,_,b)
  mon.speed=1 Holding.hold(cart,mon,217)
  b.random=function(n) return n==5 and 1 or sure(n) end
end)
check("a Custap Berry",33,"fx 10 A, 1254, used, move 33 A, hit F, F 184, used, 795",function(mon) mon.speed,mon.hp=1,20 Holding.hold(cart,mon,210) end)
check("a Flame Orb",150,"used, 795, used, 795, 1171, fx 3 F",function(_,foe) Holding.give(cart,nil,foe,273) end)
check("Leftovers",150,"used, 795, used, 795, 908, fx 10 F, F 112",function(_,foe) foe.hp=100 Holding.give(cart,nil,foe,234) end)
check("Rain Dish",150,"used, 795, used, 795, 801, fx 19 A, 635, F 112",function(_,foe,b) foe.ability,foe.hp,b.weather=44,100,"rain" end)
checkDouble("Lightningrod",85,1,"used, 724, move 85 A1, hit F2, F2 172, fx 5 F2, 120, used, 795, used, 795, used, 795",function(_,_,_,b) b.ability=31 end)

-- ------- no damage
check("Growl",45,"used, move 45 A, fx 13 F, 762, used, 795")
check("Cosmic Power",322,"used, move 322 A, fx 12 A, 750, 750, used, 795")
check("Toxic",92,"used, move 92 A, fx 2 F, 79, used, 795, 73, fx 2 F, F 188")
check("Swagger",207,"used, move 207 A, fx 12 F, 753, fx 6 F, 156, 150, fx 6 F, used, 795")
check("asleep already",79,"used, 57, 299, fx 1 F",function(_,foe) foe.status,foe.sleep="sleep",3 end)
check("fast asleep",33,"299, fx 1 A, used, 795",function(ally) ally.status,ally.sleep="sleep",3 end)
check("frozen",33,"111, fx 4 A, used, 795",function(ally) ally.status="freeze" end)
check("in love",33,"165, fx 7 A, 172, used, 795",function(ally,foe,b) ally.volatile.infatuated=foe b.random=function(n) return n==2 and 1 or sure(n) end end)
check("hurt in confusion",33,"150, fx 6 A, 797, hit A, A 187, used, 795",function(ally,_,b) ally.volatile.confused=4 b.random=function(n) return n==2 and 1 or sure(n) end end)

-- ------- moves that wait, hide or change hands. The second turn follows.
local function checkTurns(name,id,first,second,setup,foeMove)
  local b=check(name,id,first,setup,foeMove)
  if not second then return b end
  local ok,log=pcall(function()
    if b.phase=="choose" then b:_act(b.ally.volatile.rolling and b.ally.volatile.rolling.move) end
    return watch(b)
  end)
  if wanted then print(name.." 2: "..tostring(log)) end
  T.eq(log,second,name..", the second turn")
  return b
end
checkTurns("Fly",19,"move 19 A, 223, used, 795","used, move 19 A, hit F, F 173, used, 795")
checkTurns("Dig against the foe's attack",91,"move 91 A, 226, used, 12","used, move 91 A, hit F, F 176, used, move 33 F, hit A, A 184",nil,33)
checkTurns("Solar Beam",76,"move 76 A, 214, used, 795","used, move 76 A, hit F, F 165, used, 795")
checkTurns("Skull Bash",130,"move 130 A, 217, fx 12 A, 750, used, 795","used, move 130 A, hit F, F 155, used, 795")
checkTurns("Solar Beam with a Power Herb",76,"move 76 A, 214, fx 10 A, 1251, used, move 76 A, hit F, F 165, used, 795",nil,function(ally,_,b) b.player.party[1].item=271 ally.item=271 end)
checkTurns("Bide",117,"used, move 117 A, used, move 33 F, hit A, A 184","332, used, move 33 F, hit A, A 168",nil,33)
check("Snore",173,"299, fx 1 A, used, move 173 A, hit F, F 181, 181",function(ally) ally.status,ally.sleep="sleep",3 end)
check("Magic Coat",92,"used, 574, move 92 F, fx 2 A, 79, used, 795, 73, fx 2 A, A 188",function(_,foe) foe.volatile.coated=true end)
check("Snatch",14,"used, 580, move 14 F, fx 12 F, 753, used, 795",function(_,foe) foe.volatile.snatching=true end)
check("Focus Punch without focus",264,"move 264 A, 497, used, move 33 F, hit A, A 184, 600",nil,33)
check("Bide lets go",117,"335, move 117 A, hit F, F 140, used, 795",function(ally) ally.volatile.rolling={kind="bide",turn=1,left=1,stored=30,move=Rules.move(cart,117,ally.pp)} end)
check("Weather Ball in the rain",311,"used, move 311 A, hit F, F 156, used, 795, 801, fx 19 A",function(_,_,b) b.weather="rain" end)
do
  -- Once it has taken off it isn't seen again before its strike.
  local b=single()
  b.ally.speed=80
  b.foe.moves={Rules.move(cart,33,b.foe.pp)}
  b:_act(Rules.move(cart,19,b.ally.pp))
  local before,after,said=0,0,false
  for _=1,20000 do
    if b.phase=="choose" then break end
    said=said or numbers[squeeze(b.message or "")]==223 and b.phase=="action"
    local hidden=Animation.hidden(b,b.ally)
    if not said and not hidden then before=before+1 elseif said and not hidden then after=after+1 end
    b:update(1/60)
  end
  T.check(before>10,"it is seen as it takes off")
  T.eq(after,0,"and hidden from then on")
end

-- ------- two against two
checkDouble("one of two",33,2,"used, move 33 A1, hit F2, F2 184, used, 795, used, 795, used, 795")
checkDouble("Earthquake",89,nil,"used, move 89 A1, hit A2, A2 177, hit F1, F1 177, hit F2, F2 177, used, 795, used, 795, used, 795")
checkDouble("the first to fall sinks before the next is hit",89,nil,"used, move 89 A1, hit A2, A2 0, A2 sinks, 30, hit F1, F1 177, hit F2, F2 177, used, 795, used, 795",function(_,partner) partner.hp=5 end)
checkDouble("Rock Slide",157,nil,"used, move 157 A1, hit F1, F1 183, hit F2, F2 166, 780, used, 795, 181, 181",function(_,_,_,second) second.primary,second.secondary=2,2 end)
checkDouble("Explosion hits three",153,nil,"A1 0, used, move 153 A1, hit A2, A2 40, hit F1, F1 40, hit F2, F2 40, A1 sinks, 30, used, 795, used, 795, used, 795")
checkDouble("Explosion when three fall",153,nil,"A1 0, used, move 153 A1, hit A2, A2 40, hit F1, F1 0, F1 sinks, 32, hit F2, F2 0, F2 sinks, 32, A1 sinks, 30, 1, 1, 839, text, text, 33",function(_,_,first,second) first.hp,second.hp=5,5 end)
checkDouble("Magnitude at three",222,nil,"used, 448, move 222 A1, hit A2, A2 197, hit F1, F1 197, hit F2, F2 197, used, 795, used, 795, used, 795")
checkDouble("Growl at two",45,nil,"used, move 45 A1, fx 13 F1, 762, fx 13 F2, 762, used, 795, used, 795, used, 795")
checkDouble("a substitute among them",89,nil,"used, move 89 A1, hit A2, A2 177, hit F1, 354, fx 26 F1, fx 16 F1, 357, hit F2, F2 177, used, 795, used, 795, used, 795",function(_,_,first) first.volatile.substitute=5 end)
checkDouble("the first one is not affected",89,nil,"used, 27, move 89 A1, hit F1, F1 177, hit F2, F2 177, used, 795, used, 795, used, 795",function(_,partner) partner.primary=2 end)

-- Pursuit catches the one that has been called back, before the next is sent out.
for _,row in ipairs({{200,"987, used, move 228 F, hit A, A 176, 979"},{5,"987, used, move 228 F, hit A, A 0, A sinks, 30"}}) do
  local b=single({{species=19,level=30,moves={33},pid=0,exp=1},{species=16,level=30,moves={33},pid=0,exp=1}})
  b.ally.hp=row[1]
  b.foe.moves={Rules.move(cart,228,b.foe.pp)}
  T.check(b:switch(2,false),"called back")
  T.eq(watch(b):sub(1,#row[2]),row[2],"Pursuit against "..row[1].." HP")
end

-- ------- what is on screen meanwhile
do
  local b=single()
  b.ally.speed=80
  b.foe.moves={Rules.move(cart,150,b.foe.pp)}
  b:_act(Rules.move(cart,92,b.ally.pp))
  local early,late
  for _=1,20000 do
    if b.phase=="choose" then break end
    local id=numbers[squeeze(b.message or "")]
    if id==79 and b.foe.status=="toxic" and b.printer then
      if b.printer.done then late=late or Animation.status(b,b.foe) else early=early or Animation.status(b,b.foe) or "none" end
    end
    b:update(1/60)
  end
  T.eq(early,"none","the icon waits for the message")
  T.eq(late,"toxic","and is there with it")
  T.eq(next(b.held),nil,"nothing is held back after the turn")
  T.eq(Animation.fallen(b,b.foe),false,"the foe stands")
end
do
  local b=single()
  b.foe.hp=5
  b:_act(Rules.move(cart,36,b.ally.pp))
  local gone
  while b.phase~="done" and b.phase~="result" do
    local id=numbers[squeeze(b.message or "")]
    if id==279 then
      T.check(b.foe.hp==0 and Animation.hp(b,b.foe)==0,"no HP is left")
      if not b.anim then T.check(Motion.pose(b,b.foe),"but it stands through the recoil") end
    elseif id==31 then gone=Motion.pose(b,b.foe)==nil end
    b:update(1/20)
  end
  T.eq(gone,true,"it is gone when it is said to have fainted")
end

-- ------- the same battles, watched or not
local function watched(pictures)
  return function(b)
    b.animated,b.audio=true,cries
    b.player.settings[2]=pictures and 0 or 1
  end
end
Run.steps=6000
for _,row in ipairs({{"wild",12},{"trainer",12},{"double",14},{"roamer",3}}) do
  for seed=1,row[2] do
    local plainly=Run.digest(Run.play(cart,row[1],seed))
    T.eq(Run.digest(Run.play(cart,row[1],seed,watched(seed==1))),plainly,row[1].." "..seed.." ends the same when watched")
  end
end
Run.steps=nil
T.finish()
