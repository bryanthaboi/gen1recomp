-- Saving from the field menu: the questions, the words and what comes after.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/saving_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold saving")
local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=require("tests.gen4.support.screens").love()
require("src.core.Input"):init()
local FieldMenu=require("src.core.game4.FieldMenu")
local text=require("src.core.game4.Dialogue").new(cart)
local eq,check=T.eq,T.check

-- Opens the menu's SAVE and answers. Returns every line and the game.
local function save(saved,answers,ok,why,wait)
  local said,heard={},{}
  local p={name="Ethan",sprite=0,map=60,flags={},settings={2},party={},canSave=true}
  local game={player=p,cart=cart,dialogue=text,hasSave=saved,audio={effect=function(_,id) heard[#heard+1]=id end}}
  function game:effect() end
  function game:write() self.wrote=(self.wrote or 0)+1 return ok,why,wait end
  function game:unsaved(...) self.told={...} end
  local menu=setmetatable({icons={[6]={}},cursor=6,time=0},FieldMenu)
  game.menu=menu
  menu:action(game,"z")
  check(menu.saving,"SAVE asks first")
  local shown
  for frame=1,60*20 do
    local saving=menu.saving
    if game.menu~=menu or not saving then game.frames=frame break end
    if saving.message and saving.message~=shown then
      shown=saving.message
      said[#said+1]=shown.text:gsub("\n"," ")
    end
    if saving.ball and not game.wrote then game.ballFirst=true end
    if saving.prompt and saving.prompt~=saving.answered then
      saving.answered=saving.prompt
      local answer=table.remove(answers,1)
      if type(answer)=="table" then menu:pointer(game,answer[1],answer[2]) else menu:action(game,answer) end
    elseif said[#said]==text:message(40,18) and shown.shown>=#shown.text then menu:action(game,"z") end
    menu:update(1/60)
  end
  game.heard=heard
  return said,game,menu
end
local function line(id) return text:message(40,id,"Ethan") end

local said,game,menu=save(false,{"z"},true)
T.same(said,{line(81),line(15),line(16)},"a first save has one question")
check(game.wrote==1 and game.ballFirst,"the ball turns before it is written")
eq(game.heard[#game.heard],1562,"the chime")
check(not game.menu and not game.told,"and the field again")
said,game=save(true,{"z",{230,90}},true)
T.same(said,{line(81),line(82),line(15),line(16)},"later ones ask about the old one too")
eq(game.wrote,1,"Yes by touch")
said,game,menu=save(true,{"z","x"},true)
T.same({#said,game.wrote or 0},{2,0},"No keeps the old one")
check(game.menu==menu and not menu.saving,"and leads back to the menu")
said,game=save(true,{{230,120}},true)
T.same({#said,game.wrote or 0},{1,0},"so does No by touch at the first question")
said,game=save(true,{"z","z"},false)
eq(said[#said],line(18),"no space: Save error")
check(not game.menu and not game.told,"and that is all")
said,game=save(true,{"z","z"},false,"why",true)
T.same({said[#said],game.told},{line(18),{"why",true}},"when it is known why, it is told")
T.finish()
