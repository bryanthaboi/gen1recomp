-- What mods do to an adventure: which one is open, changes that are kept or
-- refused as a whole, and saves that must not reach the disk. Everything here
-- is in memory. The last part needs HEARTGOLD_ROM for records and real maps.
local T=require("tests.harness").suite("HeartGold mod state")
local original=love
love=setmetatable({},{__index=require("tests.love_stub")})
local files={}
local full,writing -- a path that can't be written, and a function to call first
love.filesystem={
  getInfo=function(name) return files[name] and {type="file",size=#files[name]} or nil end,
  read=function(name) return files[name] end,
  write=function(name,data)
    if writing then writing(name) end
    if full and name:find(full,1,true) then return false,"disk full" end
    files[name]=data
    return true
  end,
  remove=function(name) files[name]=nil;return true end,
  createDirectory=function() return true end,
  getDirectoryItems=function(dir)
    local list={}
    for name in pairs(files) do list[#list+1]=name:match("^"..dir.."/([^/]+)$") end
    return list
  end,
  getSaveDirectory=function() return "/nowhere" end,
}
local SaveData=require("src.core.SaveData")
local Encoder=require("src.core.SaveSerializer")
local Game=require("src.core.Game4")
local Title=require("src.core.game4.Title")
local State=require("src.core.game4.State")
local SaveCheck=require("src.core.game4.SaveCheck")
local Actors=require("src.core.game4.Actors")
local Intro=require("src.core.game4.field.Intro")
local function noop() end
local newIntro,place=Intro.new,Game.place
Intro.new=function(game,title) return setmetatable({game=game,title=title,update=noop},Intro) end
-- The rest of place needs a scene and sound.
Game.place=function(game)
  State.adopt(game)
  SaveCheck.prepare(game.cart,game.player)
end

local stub={setPlayer=noop,resetObjects=noop,restore=noop,snapshot=function() return {} end,
  canStand=function(_,map,x,z) return map==64 and x+z==12 end}
local world,cart=stub,nil

local function snapshot()
  local copy={}
  for name,data in pairs(files) do copy[name]=data end
  return copy
end
local function untouched(before,label)
  T.same(files,before,label..": no file is written, moved or removed")
end
local function copy(value)
  if type(value)~="table" then return value end
  local out={}
  for k,v in pairs(value) do out[k]=copy(v) end
  return out
end

local function newSlot() SaveData.setActiveSlot("heartgold",SaveData.createSlot("heartgold")) end
local function boot(loader)
  SaveData.resetSlotState()
  local game=Game.new()
  game.cart,game.world,game.options,game.mods=cart,world,SaveData.loadOptions(),loader
  game.audio={play=noop,cry=noop,titleFade=noop}
  game.effect=noop
  game.say=function(_,text) game.said=text end
  game.title=setmetatable({mode="title",index=1,since=0,exitAt=0,save=game:openSlot()},Title)
  game.time=100
  game.title:update(game,0)
  function game.press(key) game.title:action(game,key) end
  return game
end
local function begin(game,name)
  if game.title.mode=="menu" then
    for _,key in ipairs({"down","z","up","z"}) do game.press(key) end
  end
  T.eq(game.title.mode,"tutorial","New Game starts the introduction")
  if name then
    game.title=nil
    game:newGame(Actors.male,name)
  end
  return game
end
local function continue(game)
  T.eq(game.title.mode,"menu","the slot can be continued")
  game.title.index=1
  game.press("z")
  return game
end

-- ------- each adventure has its own mod data
do
  local loader={modSave={alpha={quest={done={},stage=1}}}}
  newSlot()
  local game=boot(loader)
  T.check(game.adopted==nil,"nothing is open on the title")
  T.check(not State.setMoney(game,5),"so nothing can be changed")
  local quest=begin(game,"ONE") and loader.modSave.alpha.quest
  local one,token=game.player,game.adopted
  T.check(token.player==one and loader.modSave==one.modData,"New Game opens its own data")
  quest.stage,quest.done.a,loader.modSave.beta=9,true,{only=1}
  T.check(game:save(),"it saves")

  newSlot()
  game=begin(boot(loader),"TWO")
  local two=game.player
  T.same(two.modData,{alpha={quest={done={},stage=1}}},"the next New Game has the starting values")
  T.check(game.adopted~=token and two.meta.playthroughId~=one.meta.playthroughId,"and another identity")
  loader.modSave.alpha.quest.stage=2
  T.eq(one.modData.alpha.quest.stage,9,"without a table in common")
  T.check(game:save(),"it saves too")
  T.eq(SaveData.load("heartgold").meta.playthroughId,two.meta.playthroughId,"under the identity it started with")

  -- What mods set on the title is for the New Game started there, if any.
  game=boot(loader)
  local revision=game.titleRevision
  T.eq(loader.modSave.alpha.quest.stage,1,"the title shows no save's values")
  loader.modSave.alpha.hard=true
  begin(game);loader.modSave.alpha.chosen=true
  game.press("escape")
  T.check(game.title.mode=="menu" and game.titleRevision>revision,"Start gives the New Game up")
  T.same(loader.modSave,{alpha={quest={done={},stage=1}}},"with what was chosen for it")
  loader.modSave.alpha.hard=true
  continue(game)
  T.same(game.player.modData,{alpha={quest={done={},stage=2}}},"Continue has only its own values")
  T.check(loader.modSave==game.player.modData,"which mods now use")
  game=boot(loader)
  loader.modSave.alpha.hard=true
  begin(game,"HARD")
  T.eq(game.player.modData.alpha.hard,true,"New Game takes what was chosen on the title")

  -- The same save opened again is another adventure to code that waits.
  game=continue(boot(loader))
  token=game.adopted
  T.check(not State.adopt(game) and game.adopted==token,"a door keeps the adventure")
  game:openSlot()
  T.check(game.adopted==nil,"the title closes it")
  T.check(State.adopt(game) and game.adopted~=token,"and Continue is a new one")

  -- A mod that is new to a save starts with its values. One that is gone
  -- keeps its data.
  local save=game.player
  save.modData={ghost={kept={1,2}}}
  T.check(game:save(),"a save with a missing mod's data is written")
  game=continue(boot(loader))
  T.same(game.player.modData,{ghost={kept={1,2}},alpha={quest={done={},stage=1}}},"both have their data")
end

-- ------- what mods store outside the save follows the adventure in the slot
do
  local storage=require("src.mods.Storage").new("alpha")
  local loader={modSave={}}
  local function mapped()
    local options=Encoder.decode(files["options.lua"])
    return options.playthroughIds and options.playthroughIds.heartgold[SaveData.activeSlot("heartgold")]
  end
  local function counter(game)
    local value=storage:read(game,"counter")
    return value and value.n
  end
  local function fails(label,want,ok,code,message)
    T.check(not ok and code==want and type(message)=="string",label.." fails with "..want..": "..tostring(code))
  end
  -- What a mod's title page finds after a restart, and Continue after that.
  local function reopened(id,count,label)
    local game=boot(loader)
    fails(label..": storage without an adventure","not_in_playthrough",storage:read(game,"counter"))
    local options=files["options.lua"]
    local title=storage:selected(game)
    local value=title and title:read("counter")
    T.eq(value and value.n,count,label..": the title finds its data")
    T.check(title and title:context().playthroughId==id and files["options.lua"]==options,label..": under its ID, without writing")
    continue(game)
    fails(label..": the title's storage once it is played","not_in_playthrough",title:write("counter",{n=0}))
    fails(label..": asking for it then","not_at_title",storage:selected(game))
    T.eq(game.player.meta.playthroughId,id,label..": Continue opens it")
    T.eq(counter(game),count,label..": with its data")
    return game
  end
  local function replace(name)
    local game=begin(boot(loader),name)
    T.eq(counter(game),nil,name.." starts without data")
    storage:write(game,"counter",{n=42})
    return game,game.player.meta.playthroughId
  end

  newSlot()
  local game=begin(boot(loader),"OLD")
  local old=game.player.meta.playthroughId
  storage:write(game,"counter",{n=9})
  T.check(game:save() and mapped()==old,"a first save says whose slot it is")
  local options=files["options.lua"]
  game=reopened(old,9,"the first game")
  T.check(game:save() and files["options.lua"]==options,"saving it again leaves the options alone")

  replace("ABANDONED")
  reopened(old,9,"after a New Game that was never saved")

  local slot=SaveData.saveFilename("heartgold")
  local new
  game,new=replace("NEW")
  full=slot
  writing=function(name) if name:find(slot,1,true) then T.eq(mapped(),old,"while "..name.." is written, the slot is the old game's") end end
  T.check(game:save()==false and game:save()==false,"a full disk is reported")
  full,writing=nil,nil
  local player,token=game.player,game.adopted
  reopened(old,9,"after a first save that failed")
  -- The player frees some space and tries again.
  game.player,game.adopted,loader.modSave=player,token,player.modData
  full="options.lua"
  T.check(game:save(),"the save counts although the options can't be written")
  full=nil
  T.check(game:save() and mapped()==new,"the next one corrects them")
  reopened(new,42,"after a save that worked")
  T.eq(storage:read({save={version="heartgold",meta={playthroughId=old}}},"counter").n,9,
    "what the old game stored is still there")

  -- Beside a save that can't be opened, the new game gets another slot.
  newSlot()
  files[SaveData.saveFilename("heartgold")]=Encoder.encode({engine="game4",version="heartgold",schema=2})
  game=boot(loader)
  T.eq(game.title.mode,"refused","a later save is refused")
  fails("a refused save's storage","no_selected_playthrough",storage:selected(game))
  game.title=nil
  game:newGame(Actors.male,"APART")
  storage:write(game,"counter",{n=5})
  T.check(game:save(),"the new game saves")
  reopened(game.player.meta.playthroughId,5,"in another slot")

  -- A save from before mods gets an ID when it is played, not on the title.
  newSlot()
  T.check(begin(boot(),"PLAIN"):save() and mapped()==nil,"a game without mods needs no entry")
  game=boot(loader)
  fails("a save without an ID","no_selected_playthrough",storage:selected(game))
  T.check(mapped()==nil and game.title.save.meta.playthroughId==nil,"the title gives it none")
  continue(game)
  local id=mapped()
  T.check(id and game.player.meta.playthroughId==id,"Continue does")
  storage:write(game,"counter",{n=1})
  T.check(reopened(id,1,"without saving in between"):save(),"and it saves")
  reopened(id,1,"after saving")

  -- The title's storage belongs to the slot that is shown.
  game=boot(loader)
  local shown=storage:selected(game)
  game.title.save=game:changeSlot()
  fails("the storage of a slot that isn't shown any more","not_in_playthrough",shown:read("counter"))
end

-- ------- changes are kept as a whole or not at all
do
  local loader={modSave={}}
  newSlot()
  local game=begin(boot(loader),"PLAYER")
  local p=game.player
  T.check(State.setMoney(game,1234) and State.addItem(game,17,3) and State.removeItem(game,17)
    and State.giveBadge(game,2) and State.setFlag(game,500,true) and State.setFlag(game,0x550+7,true)
    and State.setVar(game,0x4100,65535),"valid changes are accepted")
  T.check(game.player==p and p.trainers["7"]==true and State.flag(p,0x557),"in the player the game uses")
  T.check(game:save(),"and saved")
  game=continue(boot(loader))
  p=game.player
  T.same({p.money,p.inventory["17"],p.badges,p.badgeSet["2"],p.flags["500"],p.trainers["7"],p.vars["16640"]},
    {1234,2,1,true,true,true,65535},"Continue brings them all back")

  local flags,before,kept=p.flags,snapshot(),copy(p)
  local function refused(label,want,ok,why)
    T.check(not ok and type(why)=="string" and why:find(want,1,true),label.." is refused: "..tostring(why))
    T.same(p,kept,label.." changes nothing")
  end
  refused("too much money","money",State.setMoney(game,1000000))
  refused("half a coin","money",State.setMoney(game,0.5))
  refused("a full pocket","no room",State.addItem(game,17,998))
  refused("an item that doesn't exist","no room",State.addItem(game,120,1))
  refused("taking what isn't there","not enough",State.removeItem(game,17,3))
  refused("a ninth Kanto Badge","badge",State.giveBadge(game,16))
  refused("flag 0","flag",State.setFlag(game,0,true))
  refused("a flag that is a number","true or false",State.setFlag(game,500,1))
  refused("a large variable","vars.16640",State.setVar(game,0x4100,65536))
  -- Everything before the mistake goes too.
  refused("an edit with one mistake","flags.501",State.change(game,function(e)
    e.money,e.flags["500"],e.inventory["18"],e.flags["501"]=1,nil,5,"yes"
  end))
  refused("an edit that fails","oops",State.change(game,function(e) e.money=1;error("oops") end))
  refused("an edit that gives up","changed my mind",State.change(game,function(e)
    e.money=1
    return false,"changed my mind"
  end))
  refused("another place","place",State.change(game,function(e) e.x=7 end))
  refused("another floor","place",State.change(game,function(e) e.y=16 end))
  refused("another game's version","version",State.change(game,function(e) e.version="emerald" end))
  refused("another mod's data","modData",State.change(game,function(e) e.modData={} end))
  refused("an adventure that is closed meanwhile","another adventure",State.change(game,function(e)
    e.money=1
    game.adopted={player=p}
  end))
  game.battle={}
  refused("a change during a battle","busy",State.setMoney(game,1))
  game.battle=nil
  untouched(before,"after refused changes")
  T.check(State.change(game,function(e) e.flags["502"]=true end) and p.flags==flags and flags["502"],
    "a change keeps the tables that are in use")
end

-- ------- a save that can't be continued never reaches the disk
local mods={modSave={}}
local function savedTwice(p)
  files={}
  SaveData.invalidateOptionsCache()
  newSlot()
  local game=begin(boot(mods),"GOOD")
  if p then
    game.player=p
    game:place()
  end
  for money=1,2 do
    game.player.money=money
    local ok,why=game:save()
    T.check(ok,"a good save is written "..tostring(why))
  end
  return game,snapshot()
end
-- edit changes the player behind State's back, as a mod with the table can.
local function blocked(game,before,label,want,edit)
  local p=game.player
  local kept=copy(p)
  edit(p,p.party[1])
  p.meta.savedAt=1
  local meta,party=copy(p.meta),copy(p.party)
  game.said=nil
  local ok,why=game:save()
  T.check(ok==false and tostring(why):find(want,1,true),label.." blocks the save: "..tostring(why))
  if game.battle then T.check(not game.said and game.toast,label.." only gets a short notice")
  else T.check(game.said and game.said:find(want,1,true),label.." is explained to the player") end
  T.check(p.actors==nil,label.." leaves nothing behind")
  T.same(p.meta,meta,label.." doesn't count as a save")
  T.same(p.party,party,label.." isn't repaired behind the player's back")
  untouched(before,label)
  for key in pairs(p) do p[key]=nil end
  for key,value in pairs(kept) do p[key]=value end
  mods.modSave=p.modData
end
do
  local game,before=savedTwice()
  local function bad(...) blocked(game,before,...) end
  T.check(SaveData.saveFilename("heartgold")..".bak"~=nil and before[SaveData.saveFilename("heartgold")..".bak"],
    "there is a backup to lose")
  local function stored(value) return function(p) p.modData.alpha={deep={value}} end end
  local loop={}
  loop.me=loop
  local deep={}
  for _=1,200 do deep={deep} end
  bad("a stored function","mod alpha: deep.1 is a function",stored(noop))
  bad("a stored cycle","mod alpha: deep.1.me contains itself",stored(loop))
  bad("a stored NaN","mod alpha: deep.1 is not a finite number",stored(0/0))
  bad("a stored infinity","mod alpha: deep.1 is not a finite number",stored(math.huge))
  bad("a table as a key","mod alpha: deep.1 has a table as a key",stored({[{}]=1}))
  bad("a number that loses digits","mod alpha: deep.1 is too large",stored(2^53+2))
  bad("very deep data","nested too deeply",stored(deep))
  bad("mod data that is text","modData is not a table",function(p) p.modData="x" end)
  bad("another version","version must stay heartgold",function(p) p.version="emerald" end)
  bad("a later schema","schema must stay 1",function(p) p.schema=2 end)
  bad("a wall","can't be continued at 7, 6 on map 64",function(p) p.x=7 end)
  bad("a direction that isn't one","dir must be up",function(p) p.dir="sideways" end)
  bad("a height that is text","y is not a number",function(p) p.y="16" end)
  bad("a player without a sprite","Continue refuses",function(p) p.sprite=5 end)
  bad("too much money","money would become 3000",function(p) p.money=1000000 end)
  bad("a wrong Badge count","badges would become 0",function(p) p.badges=8 end)
  bad("an item by name","inventory.POTION is not an item",function(p) p.inventory.POTION=1 end)
  bad("too many Potions","inventory.17 must be 1 to 999",function(p) p.inventory["17"]=5000 end)
  bad("a flag that is a number","flags.500 must be true or false",function(p) p.flags["500"]=1 end)
  bad("a large variable","vars.16416 must be 0 to 65535",function(p) p.vars["16416"]=70000 end)
  bad("a party that is text","party is not a list",function(p) p.party="gone" end)
  bad("flags that are text","flags is not a table",function(p) p.flags="gone" end)
  game.battle={}
  bad("a battle","middle",noop)
  game.battle=nil
  game.player.modData.alpha={fine={1,"two",true}}
  game.player.inventory["mod:orb"]=2
  T.check(game:save(),"saving works again once it is repaired")
  local name=SaveData.saveFilename("heartgold")
  T.eq(files[name..".bak"],before[name],"and the last good save becomes the backup")
  T.same(continue(boot(mods)).player.modData,{alpha={fine={1,"two",true}}},"Continue restores it")

  -- A vanilla replacement must not reuse the previous mod's storage.
  local old=SaveData.selectedPlaythroughId({version="heartgold"})
  local replacement=begin(boot(),"NEW")
  T.check(old and replacement.player.meta.playthroughId~=old,"vanilla replacement starts independently")
  T.check(replacement:save(),"vanilla replacement saves")
  T.eq(SaveData.selectedPlaythroughId({version="heartgold"}),replacement.player.meta.playthroughId,
    "a successful replacement publishes its own storage identity")

  -- Without mods or prior storage nothing is checked or added.
  newSlot()
  local plain=begin(boot(),"PLAIN")
  T.check(plain.player.modData==nil and plain.player.meta==nil,"a game without mods has no mod data")
  plain.player.money=-1
  T.check(plain:save(),"and saves as it always did")
end

-- ------- Pokémon and the real maps
local rom=os.getenv("HEARTGOLD_ROM")
if rom then
  local file=assert(io.open(rom,"rb"))
  cart=require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  world=require("src.core.game4.World").new(cart)
  local route33=require("tests.gen4.support.route33_save")
  local Rules=require("src.core.game4.battle.Rules")
  local Roster=require("src.core.game4.battle.Roster")
  -- As Continue leaves it, with a Boxed and a boarded Pokémon.
  local function adventure()
    local p=route33(Actors.male,155)
    p.box={{species=19,level=5,moves={33},hp=1,pp={}}}
    p.daycare={mons={{species=16,level=7,moves={33},hp=1,pp={}}}}
    SaveCheck.prepare(cart,p)
    world:setPlayer(p)
    return p
  end
  local game,before=savedTwice(adventure())
  world:setPlayer(game.player)
  local function bad(...) blocked(game,before,...) end
  bad("a species by name","party.1.species must be 1 to 493, not MEW",function(_,m) m.species="MEW" end)
  bad("level 101","party.1.level must be 1 to 100",function(_,m) m.level=101 end)
  bad("a level without its experience","party.1.",function(_,m) m.level=30 end)
  bad("experience without its level","party.1.experience must be",function(_,m) m.experience=1 end)
  bad("a move by name","party.1.moves has a bad move number: TACKLE",function(_,m) m.moves={"TACKLE"} end)
  bad("a move twice","party.1.moves has move 52 twice",function(_,m) m.moves={52,52} end)
  bad("no moves","party.1.moves must be a list",function(_,m) m.moves={} end)
  bad("a gap in the moves","party.1.moves must be a list",function(_,m) m.moves={[1]=33,[3]=45} end)
  bad("too much HP","party.1.hp must be",function(_,m) m.hp=999 end)
  bad("no highest HP","party.1.maxHp is missing",function(_,m) m.maxHp=nil end)
  bad("too much PP","party.1.pp of move",function(_,m) m.pp[tostring(m.moves[1])]=64 end)
  bad("a status that isn't one","party.1.status is unknown",function(_,m) m.status="XYZ" end)
  bad("a held Bicycle","party.1.item can't be held",function(_,m) m.item=450 end)
  bad("seven in the party","party must be a list of up to 6",function(p,m)
    for i=#p.party+1,7 do p.party[i]=copy(m) end
  end)
  bad("one Pokémon in two places","is the same record as",function(p,m) p.box[1]=m end)
  bad("a second starter","isStarter is already set",function(p) p.box[1].isStarter=true end)
  bad("a bad Pokémon in the Box","box.1.level",function(p) p.box[1].level=0 end)
  bad("a bad Pokémon at the Day Care","daycare.1.moves",function(p) p.daycare.mons[1].moves={} end)
  bad("a Box cell twice","box.2.pcSlot is cell 3",function(p)
    p.box[2]=copy(p.box[1])
    p.box[1].pcSlot,p.box[2].pcSlot=3,3
  end)
  bad("a level only the starter's copy has","level doesn't match",function(p) p.level=40 end)
  bad("a map that isn't open","can't be continued",function(p) p.map=39 end)

  local p,mon=game.player,game.player.party[1]
  local kept=copy(p)
  local ok,why=State.change(game,function(e)
    e.money=1
    e.party[1].nickname="ACE"
    e.party[1].hp=999
  end)
  T.check(not ok and why:find("party.1.hp",1,true),"a change to a Pokémon is checked too: "..tostring(why))
  T.same(p,kept,"and refused as a whole")
  local need=Rules.mon(cart,mon.species,40,{},{}).growth.u32(160)
  local maxHp=Roster.mon(cart,{species=mon.species,level=40,moves={33},pp={},ivs=mon.ivs,iv=mon.iv}).maxHp
  ok,why=State.change(game,function(e)
    local record=e.party[1]
    record.level,record.experience,record.maxHp,record.hp=40,need,maxHp,10
    e.party[1],e.party[2]=e.party[2],record
  end)
  T.check(ok,"a sound one is accepted "..tostring(why))
  T.check(p.party[2]==mon and mon.level==40 and p.maxHp==maxHp and p.level==40 and p.hp==10,
    "in the same record, with the starter's copy")
  T.check(game:save(),"and saved")
  local again=continue(boot(mods)).player
  T.check(again.party[2].level==40 and again.party[2].hp==10 and again.level==40,"Continue brings it back")
end
Intro.new,Game.place=newIntro,place
love=original
T.finish()
