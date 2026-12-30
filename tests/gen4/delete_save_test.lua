-- B, Select and Up on the title: both questions, and what is gone afterwards.
-- Set HEARTGOLD_ROM or SOULSILVER_ROM before running.
package.path="./?.lua;./?/init.lua;"..package.path
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." deleting the save")
local cart=Johto.open()
if not cart then return T.finish() end
local version=cart.version
love=require("tests.gen4.support.screens").love()
local files,changed={},0
love.filesystem={
  getInfo=function(name) return files[name] and {type="file",size=#files[name]} or nil end,
  read=function(name) return files[name] end,
  write=function(name,data) files[name],changed=data,changed+1 return true end,
  remove=function(name) files[name]=nil return true end,
  createDirectory=function() return true end,
  getDirectoryItems=function() return {} end,
  getSaveDirectory=function() return "/nowhere" end,
}
local Input=require("src.core.Input")
Input:init(true)
local SaveData=require("src.core.SaveData")
local Title=require("src.core.game4.Title")
local text=require("src.core.game4.Dialogue").new(cart)
local eq,check=T.eq,T.check
local folder="saves/"..version.."/"
local other=version=="soulsilver" and "heartgold" or "soulsilver"
local protected="saves/"..other.."/slot1.lua"

local function setup(slots,active)
  files={}
  SaveData.invalidateOptionsCache()
  SaveData.resetSlotState()
  local options=SaveData.defaultOptions()
  options.saveSlots={[version]={list=slots,active=active or slots[1]},[other]={list={"slot1"},active="slot1"}}
  files[protected]="keep"
  SaveData.saveOptions(options)
  for _,id in ipairs(slots) do files[folder..id..".lua"],files[folder..id..".lua.bak"]="save "..id,"spare "..id end
end
local function title(tick)
  local game={cart=cart,version=version,time=(tick or 100)/30,sounds={},screen=function() end,font=require("src.core.game4.Font").new(cart)}
  game.audio={play=function() end,cry=function() end,titleFade=function() end,stopMusic=function() game.quiet=true end,
    effect=function(_,id) game.sounds[#game.sounds+1]=id end}
  function game:restart() self.restarted=true end
  game.title=setmetatable({mode="title",index=1,since=0},Title)
  return game
end
local function run(game,n) for _=1,n or 1 do game.time=game.time+1/30 game.title:update(game,1/30) end end
local combo={"x","tab","up"}
local function hold(keys) for _,key in ipairs(keys) do Input:keypressed(key) end end
local function release() for _,key in ipairs(combo) do Input:keyreleased(key) end end
-- Everything it says, with an answer to each question.
local function play(game,answers)
  local said,last={},nil
  for _=1,60*60 do
    if game.restarted then break end
    local screen=game.title.delete
    if screen.message and screen.message~=last then
      last=screen.message
      said[#said+1]=last.text:gsub("\n"," ")
    end
    if screen.question and not screen.question.seen then
      screen.question.seen=true
      check(screen.question.no,"NO comes first")
      if answers.touch then game.title:pointer(game,2*220,2*(answers[1] and 110 or 126)) table.remove(answers,1)
      else for _,key in ipairs(table.remove(answers,1)) do game.title:action(game,key) run(game) end end
    elseif last and last.shown and last.shown>=#last.text and not screen.question then game.title:action(game,"z") end
    run(game)
    if _%30==0 and not game.restarted then screen:draw(game) end
  end
  check(game.restarted,"the console starts anew")
  eq(files[protected],"keep","the other cartridge's save is untouched")
  return said
end
local function start()
  local game=title()
  hold(combo)
  run(game,2)
  check(game.title.wipeAt and game.title.mode=="title","it fades to black")
  run(game,18)
  release()
  check(game.title.delete and game.title.mode=="delete" and game.quiet,"and the music stops")
  return game
end
local pages={}
for id=0,2 do
  for page in (text:message(7,id,nil,true).."\r"):gmatch("(.-)\r") do pages[#pages+1]=page:gsub("\n"," ") end
end
eq(#pages,5,"three messages, one of them on three pages")

do
  setup({"slot1"})
  -- Not all of the keys, and not too early.
  for skip=1,3 do
    local game=title()
    for i,key in ipairs(combo) do if i~=skip then Input:keypressed(key) end end
    run(game,30)
    release()
    check(not game.title.wipeAt and game.title.mode=="title","two keys are not enough")
  end
  local early=title(0)
  hold(combo)
  run(early,40)
  check(not early.title.wipeAt,"the title listens after a second")
  run(early,60)
  check(early.title.delete,"when the keys are still held")
  release()
end
do
  setup({"slot1"})
  local before=files[folder.."slot1.lua"]
  T.same(play(start(),{{"z"}}),{pages[1]},"A right away is NO")
  T.same(play(start(),{{"x"}}),{pages[1]},"so is B")
  T.same(play(start(),{{"up","z"},{"up","down","z"}}),{pages[1],pages[2],pages[3],pages[4]},"NO at the second question")
  T.same(play(start(),{false,touch=true}),{pages[1]},"NO by touch")
  eq(files[folder.."slot1.lua"],before,"nothing has happened to the save")
  T.same(play(start(),{{"up","z"},{"up","z"}}),pages,"YES twice")
  check(not files[folder.."slot1.lua"] and not files[folder.."slot1.lua.bak"],"the save and its spare are gone")
end
do
  setup({"slot1","slot2"},"slot2")
  play(start(),{true,true,touch=true})
  check(files[folder.."slot1.lua"] and not files[folder.."slot2.lua"],"only the open slot, by touch")
end
do
  -- A new adventure right after the only one was deleted.
  setup({"slot1"})
  play(start(),{{"up","z"},{"up","z"}})
  check(SaveData.save({name="Lyra",version=version,meta={}}),"the new one is saved")
  local function kept()
    for name,data in pairs(files) do if name:match("^save") and data:find("Lyra",1,true) then return name end end
  end
  check(kept(),"it is on the disk")
  play(start(),{{"up","z"},{"up","z"}})
  eq(kept(),nil,"and can be deleted without a restart")
  T.same(play(start(),{{"up","z"},{"up","z"}}),pages,"with nothing left it says the same")
end
-- The ink of a message is the one its screen loads: 11/31 and 10/31 for its red.
for name,red in pairs({["field.Saving"]=11,["title.Delete"]=11,Signature=10}) do
  local ink
  local screen=setmetatable({cart=cart,art={},hud={},player={},message={text="A",width=27},
    ui={partyMessage=function(_,_,_,_,_,colors) ink=colors end}},require("src.core.game4."..name))
  screen:drawMessage(4)
  eq(math.floor(ink.color[1]*31+0.5),red,name.." has its own ink")
end
T.finish()
