-- A saved game that this version can't continue must stay as it was, whatever
-- the player does next. Everything here is in memory. The last part needs
-- HEARTGOLD_ROM or SOULSILVER_ROM for the real maps, records and title font.
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." save guard")
local cartridge=Johto.open()
local version=cartridge and cartridge.version or "heartgold"
local Encoder=require("src.core.SaveSerializer")
local original=love
love=setmetatable({},{__index=require("tests.love_stub")})
local files,broken={},{}
local changed={} -- every file written or removed, in order
-- Stops the game at one disk operation, perhaps halfway through a file.
local function operation(name,data)
  if not broken.stop then return end
  broken.stop=broken.stop-1
  if broken.stop==0 then
    if broken.torn and data then files[name]=data:sub(1,math.floor(#data/2)) end
    error("power cut",0)
  end
end
love.filesystem={
  getInfo=function(name) return files[name] and {type="file",size=#files[name]} or nil end,
  read=function(name) if broken.read~=name then return files[name] end end,
  write=function(name,data)
    operation(name,data)
    if broken.throw and name:find(broken.throw,1,true) then error("volume removed") end
    if broken.write and name:find(broken.write,1,true) then files[name]=data:sub(1,9);return false,"disk full" end
    files[name],changed[#changed+1]=data,name
    return true
  end,
  remove=function(name)
    if files[name] then operation(name);changed[#changed+1]=name end
    files[name]=nil
    return true
  end,
  createDirectory=function() return true end,
  getDirectoryItems=function(dir)
    local list={}
    for name in pairs(files) do list[#list+1]=name:match("^"..dir.."/([^/]+)$") end
    return list
  end,
  getSaveDirectory=function() return "/nowhere" end,
}
local SaveData=require("src.core.SaveData")
local Game=require("src.core.Game4")
local Profile=require("src.core.game4.Profile")
local Title=require("src.core.game4.Title")
local Actors=require("src.core.game4.Actors")
local function noop() end
assert(not SaveData.isPortable())
-- The introduction without its pictures and messages.
local Intro=require("src.core.game4.field.Intro")
local newIntro=Intro.new
Intro.new=function(game,title) return setmetatable({game=game,title=title,update=noop},Intro) end
local folder="saves/"..version.."/"
local flat="save_"..version..".lua"

-- Home is the only map here, and map 600 has lost its data.
local stub={setPlayer=noop,resetObjects=noop,restore=noop,snapshot=function() return {} end,
  canStand=function(_,map,x,z)
    assert(map~=600,"missing member")
    return map==64 and x+z==12
  end}
local world,cart=stub,nil

local function player(name,changes)
  local p=Profile.new(Actors.male,name,version)
  p.party,p.box={},{}
  for key,value in pairs(changes or {}) do p[key]=value end
  return p
end
local function bytes(name,changes) return Encoder.encode(player(name,changes)) end

local function reset(slots,active)
  files,broken={},{}
  SaveData.invalidateOptionsCache()
  SaveData.resetSlotState()
  if slots then
    local options=SaveData.defaultOptions()
    options.saveSlots={[version]={list=slots,active=active or slots[1]}}
    SaveData.saveOptions(options)
  end
end

-- Starting the game again forgets everything that isn't in a file.
local function boot()
  SaveData.resetSlotState()
  local game=Game.new(version)
  game.cart,game.world,game.options=cart,world,SaveData.loadOptions()
  game.audio={play=noop,cry=noop,titleFade=noop}
  game.effect,game.place=noop,noop
  game.returnToLauncher=function() game.left=true end
  local save=game:openSlot()
  game.title=setmetatable({mode="title",index=1,since=0,exitAt=0,save=save},Title)
  game.time=100
  game.title:update(game,0)
  function game.press(key) game.title:action(game,key) end
  return game
end

local function snapshot()
  local copy={}
  for name,data in pairs(files) do if not name:find("options.lua",1,true) then copy[name]=data end end
  return copy
end
local function untouched(before,label)
  for name,data in pairs(before) do T.check(files[name]==data,label..": "..name.." is unchanged") end
end
local function begin(game,name)
  game.press("up")
  game.press("z")
  T.eq(game.title.mode,"tutorial","New Game starts the introduction")
  game.player=player(name)
end

-- ------- saves that can't be continued
local mon={species=155,level=18,hp=40,pp={},moves={33}}
local function with(key,value)
  local copy={}
  for k,v in pairs(mon) do copy[k]=v end
  copy[key]=value
  return copy
end
local good=bytes("OLD")
local refusals={
  {"a map from another version","place",bytes("KEEP",{map=39})},
  {"a map without its data","place",bytes("KEEP",{map=600})},
  {"a mod's map","place",bytes("KEEP",{map="mod:island"})},
  {"no coordinates","place",(bytes("KEEP"):gsub("  x = 6,\n",""))},
  {"water or a wall","place",bytes("KEEP",{x=7})},
  {"a later species","content",bytes("KEEP",{party={with("species",494)}})},
  {"a mod's species","content",bytes("KEEP",{party={mon,with("species","mod:beast")}})},
  {"a mod's species in the Box","content",bytes("KEEP",{box={with("species","mod:beast")}})},
  {"a mod's species at the Day Care","content",bytes("KEEP",{daycare={mons={with("species","mod:beast")}}})},
  {"a later move","content",bytes("KEEP",{party={with("moves",{33,468})}})},
  {"a mod's move","content",bytes("KEEP",{box={with("moves",{"mod:beam"})}})},
  {"a party that isn't one","content",bytes("KEEP",{party="gone"})},
  {"flags that can't be read","content",bytes("KEEP",{flags="gone"})},
  {"a Day Care that can't be read","content",bytes("KEEP",{daycare=7})},
  {"metadata that is text","content",bytes("KEEP",{meta="gone"})},
  {"metadata that is a number","content",bytes("KEEP",{meta=5})},
  {"later field flags","content",bytes("KEEP",{fieldVersion=3})},
  {"a later schema","content",bytes("KEEP",{schema=2})},
  {"another game's save","content",bytes("KEEP",{version="red",engine="gen1"})},
  {"the paired cartridge's save","content",bytes("KEEP",{version=version=="soulsilver" and "heartgold" or "soulsilver"})},
  {"a cut-off file","unreadable",good:sub(1,60)},
  {"an empty file","unreadable",""},
  {"something else entirely","unreadable","\0\1\2 not a save"},
}
for _,case in ipairs(refusals) do
  local label,reason,data=case[1],case[2],case[3]
  -- An unreadable main file falls back to a good .bak, so give it a bad one.
  reset({"slot1","slot2"})
  files[folder.."slot1.lua"]=data
  files[folder.."slot1.lua.bak"]=reason=="unreadable" and "older, also bad" or good
  files[folder.."slot2.lua"]=bytes("OTHER")
  local before=snapshot()
  local game=boot()
  T.eq(game.refused,reason,label.." is refused")
  T.check(not game.hasSave and game.title.save==nil,label..": nothing to continue")
  T.eq(game.title.mode,"refused",label.." is not shown as an empty slot")
  untouched(before,label.." after loading")
  game.press("x");T.eq(game.title.mode,"title",label..": back to the title")
  game.title.exitAt=-1000;game.title:update(game,0)
  T.eq(game.title.mode,"refused",label..": and refused again")
  game.press("z");T.check(game.left,label..": the launcher is the first choice")
  begin(game,"NEW")
  for _=1,3 do T.check(game:save(),label..": the new game saves") end
  untouched(before,label.." after three saves")
  T.eq(SaveData.activeSlot(version),"slot3",label..": the new game has its own slot")
  T.check(files[folder.."slot3.lua"]:find('name = "NEW"',1,true) and files[folder.."slot3.lua.bak"],
    label..": where saves rotate as usual")
  game=boot()
  T.eq(game.title.save and game.title.save.name,"NEW",label..": which continues next time")
end

-- ------- recovery must not write over what it can't use
for _,case in ipairs({
  {"a damaged save with an incompatible backup",{[""]="damaged",[".bak"]=bytes("KEEP",{map=39})}},
  {"a damaged save with bad backup metadata",{[""]="damaged",[".bak"]=bytes("KEEP",{meta="gone"})}},
  {"an incompatible backup alone",{[".bak"]=bytes("KEEP",{map=39})}},
  {"an incompatible staged save",{[".tmp"]=bytes("KEEP",{map=39}),[".bak"]=good}},
  {"a cut-off first save",{[".tmp"]="return {"}},
  {"a save that can't be read at the moment",{[""]=bytes("KEEP"),[".bak"]=good},true},
}) do
  reset({"slot1"})
  for suffix,data in pairs(case[2]) do files[folder.."slot1.lua"..suffix]=data end
  local before=snapshot()
  if case[3] then broken.read=folder.."slot1.lua" end
  local game=boot()
  T.check(game.refused and game.title.mode=="refused",case[1].." is refused")
  untouched(before,case[1].." after loading")
  begin(game,"NEW")
  T.check(game:save() and game:save(),case[1]..": the new game saves")
  untouched(before,case[1].." after two saves")
  local count=0
  for name in pairs(files) do if name:find("slot1",1,true) then count=count+1 end end
  local kept=0
  for _ in pairs(before) do kept=kept+1 end
  T.eq(count,kept,case[1]..": no file is added beside it")
  if case[3] then
    broken={}
    SaveData.setActiveSlot(version,"slot1")
    T.eq(boot().title.save.name,"KEEP",case[1]..": it opens once it can be read")
  end
end

-- An older copy never replaces a newer save that this version can't use.
for _,changes in ipairs({{map=39},{map=600},{schema=2},{fieldVersion=3},{party={with("species",494)}}}) do
  reset({"slot1"})
  files[folder.."slot1.lua"]=bytes("KEEP",changes)
  files[folder.."slot1.lua.tmp"],files[folder.."slot1.lua.bak"]=bytes("STAGED"),good
  local before=snapshot()
  local game=boot()
  T.check(game.refused and not game.recovered and game.title.save==nil,"good older copies don't stand in for a newer save")
  begin(game,"NEW")
  T.check(game:save() and game:save(),"the new game saves")
  untouched(before,"a newer save with good older copies")
end

-- ------- flat saves from before slots
for _,data in ipairs({bytes("KEEP",{map=39}),"damaged"}) do
  reset()
  files[flat]=data
  local game=boot()
  T.eq(game.title.mode,"refused","a flat save is refused too")
  begin(game,"NEW")
  T.check(game:save() and game:save(),"the new game saves")
  local kept=false
  for _,body in pairs(files) do kept=kept or body==data end
  T.check(kept,"the flat save is intact, here or in a slot")
  T.eq(boot().title.save.name,"NEW","and the new game continues")
end

-- ------- failed saves
do
  reset()
  files[flat]="damaged"
  local game=boot()
  begin(game,"NEW")
  broken.write="options.lua.tmp"
  T.check(game:save()==false and game.refused,"a refused flat save survives failed first registration")
  T.eq(files[flat],"damaged","the original is untouched")
  broken={}
  T.check(game:save(),"the first registration can be retried")
  T.eq(boot().title.save.name,"NEW","the retry is available on restart")
end

local function refusedSlot()
  reset({"slot1"})
  files[folder.."slot1.lua"],files[folder.."slot1.lua.bak"]=bytes("KEEP",{map=39}),good
  local game=boot()
  begin(game,"NEW")
  return game,snapshot()
end
do
  local game,before=refusedSlot()
  broken.write="slot2"
  for _=1,3 do T.check(game:save()==false,"a full disk is reported") end
  T.check(game.refused=="place" and not game.hasSave,"the refused save is still protected")
  T.eq(SaveData.activeSlot(version),"slot1","the unused slot is given back")
  T.check(not files[folder.."slot2.lua.tmp"],"with nothing left in it")
  untouched(before,"after failed saves")
  T.eq(boot().title.mode,"refused","so the next launch shows the refused save")
  broken={}
  T.check(game:save(),"saving works once there is space")
  untouched(before,"after the retry")

  game,before=refusedSlot()
  broken.throw="slot2"
  for _=1,2 do T.check(not pcall(game.save,game),"an error is not hidden") end
  T.check(game.refused=="place" and game.player.actors==nil,"the refused save is protected after an error")
  T.eq(SaveData.activeSlot(version),"slot1","and the unused slot is given back")
  untouched(before,"after errors")
  broken={}
  T.check(game:save() and SaveData.activeSlot(version)=="slot2","then saving works")
  untouched(before,"after the errors and a save")

  -- A slot nobody can find again is no place for a save.
  game,before=refusedSlot()
  broken.write="options.lua"
  T.check(game:save()==false and game.refused,"a slot that can't be registered isn't used")
  untouched(before,"when options can't be written")
  broken={}
  T.check(game:save(),"saving works once they can")
  T.eq(boot().title.save.name,"NEW","and the save is found")

  -- The new game is saved, but there is no room left to say which slot it is in.
  local write=love.filesystem.write
  for _,file in ipairs({"options.lua","options.lua.tmp","options.lua.bak"}) do
    game,before=refusedSlot()
    love.filesystem.write=function(name,data)
      local ok,err=write(name,data)
      if name==folder.."slot2.lua" then broken.write=file end
      return ok,err
    end
    T.check(game:save(),"the save lands without "..file)
    love.filesystem.write=write
    T.check(game:save(),"so does the next one")
    untouched(before,"while "..file.." can't be written")
    broken={}
    T.check(game:save() and game:save(),"with space again the new game saves")
    untouched(before,"after "..file.." can be written again")
    T.eq(#SaveData.loadOptions().saveSlots[version].list,2,"no other slot is used")
    game=boot()
    T.eq(game.title.save and game.title.save.name,"NEW","and the next launch opens it")
    T.eq(game.nextSlot,"slot1","with the refused save one row away")
  end

  -- After a stop at any point the old save is refused again or, once the new
  -- game is saved, one row away. It never disappears behind the introduction.
  local total=0
  repeat
    local reached
    for _,torn in ipairs({false,true}) do
      game,before=refusedSlot()
      broken={stop=total+1,torn=torn}
      local done=0
      pcall(function() for _=1,2 do if game:save() then done=done+1 end end end)
      reached=broken.stop>0
      broken={}
      SaveData.invalidateOptionsCache()
      local label=(torn and "torn" or "clean").." stop at "..total+1
      untouched(before,label)
      game=boot()
      local mode,name=game.title.mode,game.title.save and game.title.save.name
      T.check(mode=="refused" and game.refused=="place" or mode=="menu" and name=="NEW" and game.nextSlot=="slot1",
        label.." opens "..mode)
      if done>0 then T.check(name=="NEW" or game.nextSlot=="slot2",label.." keeps the new game in reach") end
    end
    total=total+1
  until reached
  T.check(total>10,"every operation was stopped")
end

-- ------- choosing the new slot
do
  local game,before=refusedSlot()
  files[folder.."slot2.lua"]=bytes("LOST")
  files[folder.."slot3.lua.bak"]=bytes("LOST")
  before=snapshot()
  T.check(game:save() and game:save(),"the new game saves")
  T.eq(SaveData.activeSlot(version),"slot4","files without a registered slot are skipped")
  untouched(before,"after skipping them")

  local list={}
  for i=1,120 do list[i]="slot"..i end
  reset(list,"slot60")
  for i=1,120 do files[folder.."slot"..i..".lua"]=bytes("SLOT"..i,i==60 and {map=39} or nil) end
  before=snapshot()
  game=boot()
  T.eq(game.title.mode,"refused","slot 60 of 120 is refused")
  begin(game,"NEW")
  T.check(game:save() and game:save(),"with 120 slots the new game saves")
  T.eq(SaveData.activeSlot(version),"slot121","in slot 121")
  untouched(before,"with 120 slots")
end

-- ------- changing slots from the title
do
  reset({"slot1","slot2","slot3","slot4"},"slot4")
  files[folder.."slot1.lua"]=bytes("KEEP",{map=39})
  files[folder.."slot3.lua.bak"]=bytes("THIRD")
  files[folder.."slot4.lua"]=bytes("FOURTH")
  local before=snapshot()
  local game=boot()
  T.eq(game.title.mode,"menu","slot 4 continues")
  T.eq(game.nextSlot,"slot1","after the last slot comes the first")
  for _=1,5 do game.press("down") end
  T.eq(game.title.index,4,"changing slots is the last row")
  game.press("z")
  T.eq(game.title.mode,"refused","slot 1 is refused")
  T.check(game.nextSlot=="slot3" and not game.hasSave,"the empty slot 2 is skipped")
  game.press("down");game.press("down")
  T.eq(game.title.index,3,"changing slots is the last row here too")
  game.press("z")
  T.check(game.title.mode=="menu" and game.title.save.name=="THIRD" and game.recovered=="bak",
    "slot 3 continues from its backup")
  T.check(not game.refused and game.hasSave,"and is no longer protected from its own saves")
  untouched(before,"after changing slots")
  T.check(game:writeOptions(),"a speed change writes the options")
  T.eq(boot().title.save.name,"THIRD","the choice is kept")

  -- A choice that couldn't be written is, once that slot has been saved to.
  game=boot()
  broken.write="options.lua"
  game:changeSlot()
  T.eq(SaveData.activeSlot(version),"slot4","the choice counts for this session")
  game.player=player("FOURTH")
  T.check(game:save(),"and slot 4 saves")
  T.eq(SaveData.loadOptions().saveSlots[version].active,"slot3","while the options still name slot 3")
  broken={}
  T.check(game:save(),"slot 4 saves again")
  T.eq(SaveData.activeSlot(version),"slot4","in the same place")
  T.eq(boot().title.save.name,"FOURTH","and now the next launch opens it")
  T.eq(#SaveData.loadOptions().saveSlots[version].list,4,"with no slot added")
  T.check(files[folder.."slot1.lua"]==before[folder.."slot1.lua"]
    and files[folder.."slot3.lua.bak"]==before[folder.."slot3.lua.bak"],"the other slots are unchanged")

  game=refusedSlot()
  T.check(game:save() and game:writeOptions(),"options are written after a new slot is used")
  game=boot()
  T.check(game.title.save and game.title.save.name=="NEW" and game.nextSlot=="slot1",
    "which keeps both slots")

  reset({"slot1"})
  files[folder.."slot1.lua"]=good
  game=boot()
  for _=1,5 do game.press("down") end
  T.check(game.nextSlot==nil and game.title.index==3,"one slot keeps the usual three rows")
  game.press("z")
  T.check(game.left,"ending with the launcher")
end

-- ------- looking around writes nothing but the chosen slot
do
  local function quiet(label,options)
    local seen={}
    for _,name in ipairs(changed) do
      if not (options and name:find("options.lua",1,true)) then seen[#seen+1]=name end
    end
    T.eq(table.concat(seen," "),"",label.." writes nothing"..(options and " but the chosen slot" or ""))
    changed={}
  end
  reset({"slot1","slot2","slot3"},"slot1")
  files[folder.."slot1.lua"],files[folder.."slot1.lua.bak"]=bytes("KEEP",{map=39}),good
  files[folder.."slot2.lua"]=bytes("ALSO",{schema=2})
  files[folder.."slot3.lua"],files[folder.."slot3.lua.tmp"]=bytes("THIRD"),"return {"
  local before=snapshot()
  changed={}
  local game=boot()
  local function again()
    game.title.exitAt=-1000
    game.title:update(game,0)
  end
  quiet("a refusal")
  for _=1,3 do
    game.press("x");again()
    begin(game);game.press("escape")
    T.eq(game.title.mode,"title","Start leaves the introduction")
    again()
  end
  T.eq(game.title.mode,"refused","backing out of New Game returns to the refusal")
  quiet("backing out of New Game")
  game.press("z")
  quiet("leaving for the launcher")
  local function tap(y) game.title:pointer(game,256,y*2) end
  for _,y in ipairs({50,96,124,156,190}) do tap(y) end
  T.eq(game.title.mode,"refused","touches outside the buttons do nothing")
  quiet("touching the page")
  for _=1,2 do
    tap(176)
    T.check(game.title.mode=="refused" and game.refused=="content","slot 2 is refused as well")
    tap(176)
    T.check(game.title.mode=="menu" and game.title.save.name=="THIRD","slot 3 can continue")
    tap(176)
    T.check(game.title.mode=="refused" and game.refused=="place","and slot 1 comes round again")
  end
  quiet("going through the slots",true)
  tap(176);tap(176)
  changed={}
  game.press("x");again()
  T.eq(game.title.mode,"menu","slot 3 stays open")
  tap(112);T.eq(game.title.mode,"replace","New Game there warns first")
  game.press("x")
  quiet("backing out of the warning")
  game.place=function() error("missing scene") end
  game.title.index=1
  T.check(not pcall(game.press,"z"),"Continue can still fail")
  quiet("a failed Continue")
  untouched(before,"after looking around")
  T.eq(boot().title.save.name,"THIRD","and the save opens next time")
  quiet("opening it")
  game=boot()
  tap(144);T.check(game.left,"the launcher is where it is drawn")
end

-- ------- what must keep working
do
  reset()
  local game=boot()
  T.check(game.title.mode=="tutorial" and not game.refused,"without a save the introduction starts")
  game.player=player("NEW")
  T.check(game:save() and game:save(),"a first game saves")
  T.check(files[flat] and files[flat..".bak"],"where it always did")
  T.eq(boot().title.save.name,"NEW","and continues")

  reset({"slot1","slot2"},"slot2")
  files[folder.."slot1.lua"]=good
  game=boot()
  T.eq(game.title.mode,"tutorial","an empty slot starts the introduction")
  game.player=player("NEW")
  T.check(game:save() and SaveData.activeSlot(version)=="slot2","and is used for the save")
  T.eq(files[folder.."slot1.lua"],good,"beside an untouched slot 1")

  for _,case in ipairs({{"tmp",{[".tmp"]=good,[".bak"]=bytes("OLDER")}},{"bak",{[".bak"]=good}},
      {"bak",{[""]="damaged",[".bak"]=good}}}) do
    reset({"slot1"})
    for suffix,data in pairs(case[2]) do files[folder.."slot1.lua"..suffix]=data end
    game=boot()
    T.check(game.recovered==case[1] and game.title.save.name=="OLD","a good "..case[1].." is recovered")
    T.check(Encoder.decode(files[folder.."slot1.lua"]).name=="OLD","and restored")
  end

  -- What recovery replaces may be a format from a later version. Keep it.
  reset({"slot1"})
  local later="-- format 9\n"..bytes("LATER")
  files[folder.."slot1.lua"],files[folder.."slot1.lua.bak"]=later,good
  broken.write=".damaged"
  game=boot()
  T.check(game.refused=="unreadable" and files[folder.."slot1.lua"]==later,"without a copy there is no recovery")
  broken={}
  for i,data in ipairs({later,later,"damaged"}) do
    files[folder.."slot1.lua"]=data
    game=boot()
    T.check(game.recovered=="bak" and game.title.save.name=="OLD","recovery "..i.." opens the backup")
    game.player=game.title.save
    T.check(game:save() and game:save(),"and it saves")
  end
  T.eq(files[folder.."slot1.lua.damaged2"],later,"the later file is kept beside a cut-off copy")
  T.eq(files[folder.."slot1.lua.damaged3"],"damaged","another one doesn't replace it")
  T.check(not files[folder.."slot1.lua.damaged4"],"and the same one is kept once")
  T.check(game.nextSlot==nil and SaveData.activeSlot(version)=="slot1","neither counts as a slot")

  -- Replacing a game that can be continued still needs the title's warning.
  reset({"slot1"})
  files[folder.."slot1.lua"]=good
  game=boot()
  game.press("down");game.press("z")
  T.eq(game.title.mode,"replace","New Game warns first")
  game.press("up");game.press("z")
  game.player=player("NEW")
  T.check(game:save() and SaveData.activeSlot(version)=="slot1","then uses the same slot")
  T.eq(files[folder.."slot1.lua.bak"],good,"with the old game as its backup")

  -- Mods that are gone don't make a save unusable, and their data stays.
  local extra={modData={["mod:a"]={deep={1,{name="x"}}}},inventory={["mod:orb"]=2,["17"]=1},
    meta={format=1,mods={{id="mod:a",version="1.0"}},playthroughId="abc"}}
  reset({"slot1"})
  files[folder.."slot1.lua"]=bytes("MODDED",extra)
  game=boot()
  T.eq(game.title.mode,"menu","a save from a missing mod continues")
  game.player=game.title.save
  T.check(game:save() and game:save(),"and saves")
  local saved=Encoder.decode(files[folder.."slot1.lua"])
  T.same(saved.modData,extra.modData,"keeping the mod's data")
  T.same(saved.inventory,extra.inventory,"and items")
  T.same(saved.meta.mods,extra.meta.mods,"and list of mods")
end

-- ------- the real game
if cartridge then
  cart=cartridge
  local World=require("src.core.game4.World")
  local Font=require("src.core.game4.Font")
  local Run=require("tests.gen4.support.field_run")
  local function route33(sprite)
    local p=require("tests.gen4.support.route33_save")(sprite,155)
    p.version=version
    return p
  end
  local Follower=require("src.core.game4.field.Follower")
  local Roster=require("src.core.game4.battle.Roster")
  local function starter(key,value)
    local record=with(key,value)
    record.isStarter=true
    return {record}
  end
  for _,sprite in ipairs({Actors.male,Actors.female}) do
    local function saved(changes)
      local p=Run.new(cart,route33(sprite)).p
      for key,value in pairs(changes) do p[key]=value end
      return Encoder.encode(p)
    end
    for _,case in ipairs({
      {"Route 33",nil,{}},
      {"a sea tile","place",{map=67,x=512,z=392}},
      {"a map that isn't open","place",{map=39}},
      {"a wall","place",{x=0,z=0}},
      {"a record that breaks Continue","content",{party={{species=155,level=18,hp=40,pp={},moves={33},ability="x"}}}},
      {"a record that breaks a battle","content",{party={{species=155,level=18,hp=40,pp={},moves={33},experience="x"}}}},
      -- These opened once. Saving then left a file that was refused.
      {"a starter with negative experience","content",{party=starter("experience",-1)}},
      {"a starter with half a point of experience","content",{party=starter("experience",0.5)}},
      {"a starter with too much experience","content",{party=starter("experience",1e9)}},
      {"a starter with half a PP","content",{party=starter("pp",{["33"]=0.5})}},
      {"a sound starter",nil,{party=starter("experience",5000)}},
      -- And these stopped the game at the first step.
      {"steps that are text",nil,{friendshipSteps="x"}},
      {"steps that are a table",nil,{friendshipSteps={}}},
      {"steps that are true",nil,{friendshipSteps=true}},
      {"steps between two numbers",nil,{friendshipSteps=0.5}},
      {"steps as saved",nil,{friendshipSteps=77}},
      {"a Repel that is text",nil,{repel="x"}},
      {"a Repel that is a table",nil,{repel={}}},
      {"a Repel that is true",nil,{repel=true}},
      {"a Repel in use",nil,{repel=100}},
    }) do
      reset({"slot1"})
      files[folder.."slot1.lua"],files[folder.."slot1.lua.bak"]=saved(case[3]),saved({name="OLDER"})
      local before=snapshot()
      world=World.new(cart)
      local game=boot()
      T.eq(game.refused,case[2],case[1].." on the real map")
      T.eq(game.title.mode,case[2] and "refused" or "menu",case[1].." on the title")
      untouched(before,case[1].." after loading")
      if case[2] then
        begin(game,"NEW")
        T.check(game:save() and game:save(),case[1]..": the new game saves")
        untouched(before,case[1].." after two saves")
        T.eq(boot().title.save.name,"NEW",case[1]..": and continues")
      else
        game.player=game.title.save
        local steps=game.player.friendshipSteps
        T.eq(steps,case[3].friendshipSteps==77 and 77 or steps and steps%1==0 and steps or nil,case[1]..": the step count is one")
        T.check(pcall(Follower.step,game),case[1]..": the first step works")
        T.eq(game.player.repel,case[3].repel==100 and 100 or nil,case[1]..": the Repel is a number of steps or gone")
        T.check(game:save() and game:save(),case[1]..": it saves twice")
        T.eq(boot().title.mode,"menu",case[1]..": and opens again")
        T.eq(boot().title.save.name,game.player.name,case[1]..": as the same game")
      end
    end
  end

  -- A starter that left the save stays gone. Another of its species, perhaps
  -- a newly hatched one, must not take its place or its level.
  local function marked(p)
    local count=0
    for _,record in ipairs(p.party) do if record.isStarter then count=count+1 end end
    return count
  end
  for _,level in ipairs({1,3,5,30}) do
    local young=with("level",level)
    reset({"slot1"})
    local p=Run.new(cart,route33(Actors.male)).p
    p.party,p.level={with("species",16),young},18
    files[folder.."slot1.lua"]=Encoder.encode(p)
    world=World.new(cart)
    local game,what=boot(),"without its starter, with one at level "..level
    T.eq(game.refused,nil,what..": the save opens")
    if not game.refused then
      game.player=game.title.save
      Roster.prepare(cart,game.player)
      T.eq(marked(game.player),0,what..": nobody is the starter")
      T.eq(game.player.level,18,what..": the starter's last level stays")
      T.check(game:save() and game:save(),what..": it saves twice")
      T.eq(boot().title.mode,"menu",what..": and opens again")
    end
  end
  -- The first versions saved the starter without a party.
  for _,empty in ipairs({false,{}}) do
    local p=Run.new(cart,route33(Actors.male)).p
    p.party=empty or nil
    Roster.prepare(cart,p)
    T.eq(#p.party,1,"a save without a party gets its starter")
    T.eq(marked(p),1,"and it is marked")
    T.eq(p.party[1].species,155,"as the one that was chosen")
  end

  -- The page has to fit the 256x192 screen in the cartridge's own font.
  local font,drawn=Font.new(cart),{}
  local page=setmetatable({mode="refused",index=2,since=0,labels={"CONTINUE","NEW GAME","LAUNCHER","CHANGE SAVE SLOT"},
    font={width=function(_,text) return font:width(text) end,
      draw=function(_,text,x,y) drawn[#drawn+1]={text,x,y} end},
    menu={window=noop,arrows={noop,noop}}},Title)
  for _,reason in ipairs({"unreadable","place","content"}) do
    drawn={}
    page:draw({time=1,refused=reason,nextSlot="slot2"})
    T.eq(#drawn,5,reason.." shows three buttons and the reason")
    for _,item in ipairs(drawn) do
      local y=item[3]
      for line in (item[1].."\n"):gmatch("(.-)\n") do
        T.check(item[2]+font:width(line)<=248,reason.." fits: "..line)
        for ch in line:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
          T.check(ch=="?" or font:width(ch)>0,"a glyph for "..ch)
        end
        y=y+16
      end
      T.check(y<=(item[3]<96 and 96 or 192),reason.." stays in its panel")
    end
  end
end
Intro.new=newIntro
love=original
T.finish()
