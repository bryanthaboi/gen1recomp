-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/offline_test.lua
-- The desks of the wireless club, the Wi-Fi Club, the Global Terminal and Pal
-- Park, on a system nobody else can reach. Each one is talked to with the real
-- scripts, is left again, and answers once more.
local T=require("tests.harness").suite("HeartGold closed online desks")
love=require("tests.love_stub")
local rom=os.getenv("HEARTGOLD_ROM")
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="offline" then Maps[id]=row end end
local Profile=require("src.core.game4.Profile")
local Rules=require("src.core.game4.field.LinkRules")
local check,eq=T.check,T.eq
local deep=T.same or T.eq

-- 1. What a save may hold.
do
  local p=Profile.new(0,"Ethan")
  for name,good in pairs({favourite={species=155,form=0,egg=false},greeting={bank=4,number=3,words={1,2}},
      geonet={country=3,region=0}}) do
    p[name]=good
    check(Profile.fields==nil or Profile.fields[name],"the save knows "..name)
  end
end
if not rom or rom=="" then T.finish();return end

local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Geonet=require("src.core.game4.field.Geonet")
local LinkList=require("src.core.game4.field.LinkList")
local Run=require("tests.gen4.support.field_run")
local Script=require("src.core.game4.field.Script")
local UnionRoom=require("src.core.game4.field.UnionRoom")
local EasyChat=require("src.core.game4.mail.EasyChat")
local WifiClub=require("src.core.game4.field.WifiClub")

-- 2. The Cups.
do
  local function mon(species,level,extra)
    local out={species=species,level=level}
    for k,v in pairs(extra or {}) do out[k]=v end
    return out
  end
  local function team(index,...) return {Rules.check(cart,index,{...})} end
  local three={mon(16,20),mon(19,20),mon(74,20)}
  eq(Rules.check(cart,0,three),0,"three different Pokémon form a team")
  deep(team(0,mon(16,20),mon(16,21),mon(74,20)),{1,3},"two of a kind count once")
  deep(team(0,mon(16,20),mon(19,51),mon(74,20)),{1,3},"level 51 is too high for the Standard Cup")
  deep(team(0,mon(16,20),mon(19,20,{egg=true}),mon(74,20)),{1,3},"an Egg can't take part")
  deep(team(1,mon(16,30),mon(19,30),mon(74,30)),{2,80},"the Fancy Cup limits the levels together")
  deep(team(1,mon(17,20),mon(19,20),mon(74,20)),{1,3},"the Fancy Cup takes nobody who has evolved")
  deep(team(0,mon(150,50),mon(19,20),mon(74,20)),{1,3},"Mewtwo is not allowed")
end

local r=Run.new(cart,(function()
  local p=Profile.new(0,"Ethan")
  p.starter,p.spawn=155,7
  p.party={{species=155,level=20,moves={33,43},isStarter=true},{species=16,level=20,moves={33}},
    {species=74,level=20,moves={33}}}
  require("src.core.game4.battle.Roster").prepare(cart,p)
  p.map,p.x,p.z,p.dir=81,8,12,"up"
  return p
end)())
local p,saves,broken=r.p,0,false
r.game.save=function(game)
  check(game.saveDesk,"the desk asks for the save")
  saves=saves+1
  return not broken
end
local plan,keys={},{}
r.choose=function() return table.remove(plan,1) end
local seen={}
function r.menu(self,menu)
  local class=getmetatable(menu)
  seen[class]=(seen[class] or 0)+1
  if seen[class]>5000 then error("a screen never ends") end
  local ready=class==Rules.Window or class==LinkList and menu:ready()
    or class==WifiClub and not menu.shading and (menu.question and not menu.question.chosen
      or menu.window and not menu.question and not menu.pause)
    or class==Geonet and (menu.list or menu.waiting or menu.globe and not menu.key)
  if ready then menu:keypressed(table.remove(keys,1) or "x") end
  if self.game.menu==menu then menu:update(1/30) end
end
-- The word picker: away from it, and yes, really. With a sentence to say, its
-- first word and done.
local typed,written={},nil
function r.pc(_,screen)
  if getmetatable(screen)~=EasyChat then return "z" end
  if #typed==0 then typed=written or {"x","up","z"} end
  return table.remove(typed,1)
end
local function visit(map,x,z,face,choices,pressed)
  plan,keys,r.messages,r.sounds,seen=choices or {},pressed or {},{},{},{}
  r:go(map,x,z,face)
  p=r.p
end
local function said(id,title) check(r.messages[id],title.." ("..id..")") end

-- 3. The Colosseum: a cancel at each step, a save that fails, both lists.
do
  local desk={81,11,6,"up"}
  local function talk(choices,pressed) visit(desk[1],desk[2],desk[3],desk[4],choices,pressed);said("46/29","the lady says goodbye") end
  talk()
  eq(saves,0,"nothing is saved for a cancel")
  talk({1})
  talk({1,1})
  talk({1,1,1,1},{"down","z","x"})
  eq(saves,1,"the desk saves once")
  eq(seen[LinkList] and seen[LinkList]>0,true,"the list of groups opens")
  said("46/139","wireless is started")
  talk({1,1,1,2},{"z"})
  check(seen[LinkList],"a leader waits for others")
  talk({2,1})
  broken=true
  talk({1,1,1,1})
  said("40/18","the failed save is told")
  check(not seen[LinkList],"nobody goes on without a save")
  broken=false
  r.refuse[9001]=true
  talk({1,1,1,1})
  r.refuse[9001]=nil
  check(not seen[LinkList],"nobody goes on after a No")
  talk({1,1,2,2})
  check(seen[Rules.Window],"the rules of a Cup wait for a button")
  talk({1,1,1})
  eq(p.map,81,"the player is still there")
end

-- 4. The Union Room, empty.
local function rest()
  for _=1,2000 do
    if not r.game.motion then return r:drain() end
    r.game.fade=nil
    r.game:updateMotion(1/30)
  end
  error("the walk never ends")
end
do
  visit(81,6,6,"up",{3})
  eq(p.map,81,"CANCEL leaves the player outside")
  visit(81,6,6,"up",{1})
  check(r:at(UnionRoom.map,UnionRoom.x,UnionRoom.z),"the player gets in alone")
  check(r:flag(0x966),"the way back is remembered")
  local others=0
  for _,o in ipairs(r.w:objects(UnionRoom.map)) do if o.id>=1 and o.id<=50 then others=others+1 end end
  eq(others,0,"nobody else is there")
  plan={2,1,1}
  r:walk(UnionRoom.map,3,4,"up")
  said("738/157","the attendant welcomes the player")
  said("738/174","CONVERSE has an answer")
  said("738/160","INFO tells about battles")
  r.messages={}
  r:talk("up")
  said("738/158","the second talk is shorter")
  -- What the menu of the room adds.
  local game=r.game
  UnionRoom.open(game,"log")
  local log=game.menu
  eq(#log.entries,1,"the log holds the player's sentence")
  check(#log.entries[1].text>0,"and its text")
  log:keypressed("x")
  eq(game.menu,nil,"the log closes")
  UnionRoom.open(game,"log")
  eq(#game.menu.entries,1,"a sentence is written down once")
  game.menu:keypressed("escape")
  eq(UnionRoom.answer({game=game,p=p,cart=cart,buffers={}}),174,"the attendant hears the fifth sentence")
  game.union.line={bank=0,number=0,words={}}
  local s={game=game,p=p,cart=cart,buffers={}}
  eq(UnionRoom.answer(s),168,"another kind gets the general answer")
  check(#s.buffers[1]>0,"which names the Trainer's class")
  -- Out over the panel, with the scene at its real pace.
  r:walk(UnionRoom.map,8,13)
  r:press("down")
  rest()
  check(r:at(81,7,6),"the panel leads back to the counter")
  eq(r:flag(0x966),false,"and the visit is over")
  eq(r:var(0x4133),0,"the counter is free again")
  p.hidden=nil -- the doors leave it false, which a save drops
  check(r:continue(),"Continue brings back the same game")
  -- Saved at the desk and switched off inside: Continue walks out.
  local q=r.p
  q.flags[tostring(0x966)]=true
  q.dynamicWarp={map=81,warp=0,x=7,z=2,dir="down"}
  q.map,q.x,q.z,q.y=UnionRoom.map,3,8,nil
  r.game.adopted=nil -- as after the title
  r:load(q)
  p=r.p
  eq(p.map,81,"a game saved on the way in continues at the counter")
  eq(r:flag(0x966),false,"with the visit over")
end

-- 5. The basement of a Pokémon Center.
do
  visit(131,12,6,"up")
  if r.messages["267/1"] then
    said("40/28","Teala gives the Pal Pad")
  end
  visit(131,12,6,"up",{1,2})
  said("267/3","she explains friends")
  local before=saves
  visit(131,8,6,"up",{1},{"x"})
  said("267/11","no friend is registered")
  eq(saves,before+1,"the Wi-Fi Club saves")
  check(seen[WifiClub],"its screen opens")
  check(r:at(131,9,6),"and the player comes out again")
  visit(131,8,6,"up",{1},{"z","z","z","z","x"})
  eq(#keys,0,"yes, the error, again, the error and no")
  check(r:at(131,9,6),"the player comes out again")
  visit(131,8,6,"up",{2})
  visit(131,4,6,"up",{1})
  said("267/20","the Plaza lets the player in")
  said("212/0","its attendant sends the player on")
  check(r:at(131,5,6),"and nobody gets further")
  eq(r:var(0x4137),0,"the way back is over")
end

-- 6. The Global Terminal.
do
  visit(207,7,5,"up",{1},{"x"})
  said("600/7","the GTS opens its door")
  said("600/6","and says goodbye")
  check(r:at(207,8,5),"the player is outside")
  visit(207,7,5,"up",{1},{"x"})
  said("600/6","a second visit is the same")
  p.party={p.party[1]}
  visit(207,7,5,"up",{1})
  check(not seen[WifiClub],"one Pokémon is not enough")
  local function run(map,id,choices,pressed)
    plan,keys,r.messages,seen=choices or {},pressed or {},{},{}
    r.ev:begin(id)
    r:drain()
  end
  for _,at in ipairs({{207,12},{207,13},{412,12},{412,13},{413,12}}) do
    visit(at[1],12,12)
    run(at[1],at[2],{1},{"x"})
    check(seen[WifiClub],"machine "..at[2].." of map "..at[1].." tries to connect")
  end
  visit(207,12,12)
  p.favourite=nil
  run(207,16)
  eq(p.favourite and p.favourite.species,155,"the first Pokémon becomes the favourite")
  run(207,17)
  said("600/26","no greeting was written")
  -- The first word of the first subject in every gap, then done and yes.
  typed,written={},{}
  local function slow(key) written[#written+1]=key;for _=1,12 do written[#written+1]="" end end
  for _=1,2 do slow("z");slow("z");slow("z");slow("down") end
  slow("z");slow("z")
  run(207,17)
  if p.greeting then
    check(#require("src.core.game4.field.Chat").text(r.game,p.greeting)>0,"the greeting says something")
    check(r:continue(),"and is saved")
    p=r.p
  end
  check(p.greeting,"a greeting was written")
  typed,written={},nil
  -- Geonet: a look, then a home that stays.
  run(207,2015,{},{"z","x"})
  check(not p.geonet,"nothing is registered by leaving")
  run(207,2015,{},{"z","down","z","z","z","z","z","z","down","z","z","z","x"})
  check(p.geonet and Geonet.valid(cart,p.geonet),"a home is registered")
  local home=p.geonet
  check(r:continue(),"and saved")
  eq(r.p.geonet.country,home.country,"Continue knows it")
  p=r.p
  p.geonet={country=250,region=99}
  run(207,2015,{},{"z","x","x"})
  eq(p.geonet,nil,"a place that doesn't exist is forgotten")
end

-- 7. Pal Park: nobody has brought anyone from a Hoenn or Kanto cartridge.
if require("src.core.game4.Maps")[479] then -- in the region of Fuchsia City
  local function talk(choices)
    visit(479,7,12,"up",choices)
    eq(p.map,479,"nobody gets into the park")
  end
  talk({4})
  check(r.messages["516/0"] and r.messages["516/2"],"the attendant welcomes the player")
  said("516/12","there aren't six Pokémon")
  talk({2,1,2,3,4})
  check(not r.messages["516/0"],"the second talk is shorter")
  said("516/3","the rules")
  said("516/4","the show")
  said("516/5","how Pokémon get here")
  said("516/12","there still aren't six Pokémon")
end

-- 8. The screens with the stylus, in pixels of the double picture.
do
  local keyed=r.menu
  local taps
  function r.menu(self,menu)
    local class=getmetatable(menu)
    local ready=class==Rules.Window or class==LinkList and menu:ready()
      or class==WifiClub and not menu.shading and (menu.question and not menu.question.chosen
        or menu.window and not menu.question and not menu.pause)
      or class==Geonet and (menu.list or menu.waiting or menu.globe)
    local tap=ready and assert(table.remove(taps,1),"one touch too many")
    if tap then menu:mousepressed(tap[1],tap[2],1) end
    if self.game.menu==menu then menu:update(1/30) end
  end
  local function touch(title,list,map,x,z,choices)
    taps=list
    visit(map,x,z,"up",choices)
    eq(#taps,0,title)
  end
  touch("a touch closes the rules",{{200,200}},81,11,6,{1,1,2,2})
  r.game.dualScreen=true
  touch("QUIT leaves the list of groups",{{256,240}},81,11,6,{1,1,1,1})
  r.game.dualScreen=nil
  touch("CANCEL does on one screen",{{400,250}},81,11,6,{1,1,1,1})
  touch("NO leaves the Wi-Fi Club",{{440,250}},131,8,6,{1})
  touch("so do YES, the notice and NO",{{440,190},{100,100},{440,250}},131,8,6,{1})
  p.geonet={country=3,region=0}
  taps={{200,200},{450,360}}
  visit(207,12,12)
  r.ev:begin(2015)
  r:drain()
  eq(#taps,0,"QUIT leaves Geonet")
  r.menu=keyed
  local closed
  local log=require("src.core.game4.field.ChatLog").new(r.game,{},function() closed=true end)
  log:mousepressed(100,10)
  check(closed,"the bar at the top closes the log")
end

-- 9. The port knows every command of the people in these places.
-- The two that are missing hand out fashion items for a cartridge in the other
-- slot, and nobody has one.
local fashion={[403]=true,[404]=true,[406]=true,[407]=true,[516]=true,[531]=true}
for id in pairs(Maps.all) do
  if Maps.region[id]=="offline" and id~=109 then
    for _,o in ipairs(r.w:allObjects(id)) do
      if o.script and o.script>0 and o.script<20000 then
        local missing=assert(Script.missing(cart,id,o.script))
        for _,op in ipairs(missing) do
          check(fashion[op],("map %d, person %s: command %d"):format(id,tostring(o.id),op))
        end
      end
    end
  end
end
T.finish()
