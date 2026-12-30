-- Party, naming, list and item hooks in the real Black game.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod menus skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local DSHost=require("src.mods.DSHost")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Art","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  local out=mod.exports
  out.ui=mod.ui
  out.calls,out.force={}, {}
  for _,name in ipairs({"ui.party.submenu","ui.party.grid_navigation","ui.naming.grid","ui.list_menu","item.use"}) do
    mod.hooks:wrap(name,function(nextLink,...)
      out.calls[name]={...}
      if out.force[name] then return out.force[name](nextLink,...) end
      return nextLink(...)
    end)
  end
]])
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then DSHost.start(game,"black") end
local probe=assert(game.mods and game.mods.exports.probe)
local function force(name,fn) probe.force[name]=fn end
local Services=require("src.core.game5.menu.Services")
local p=game.player
p.party[1]=game.battle:mon(497,50,20)
local Member=require("src.core.game5.menu.Member")
local function rows() return Member.rows(game,p.party[1]) end
local list=rows()
local call=probe.calls["ui.party.submenu"]
T.eq(call[2][1].action,"SUMMARY","the port's rows have names")
T.eq(call[3].species,"SERPERIOR","the Pokemon as a record")
T.eq(list[1].label,"SUMMARY","an untouched list")
T.eq(#list,4,"SUMMARY, SWITCH, ITEM and QUIT")
local got
force("ui.party.submenu",function(nextLink,...)
  local out=nextLink(...)
  table.remove(out,3)
  table.insert(out,1,{label="PET",onSelect=function(mon,g) got={mon.species,g} end})
  return out
end)
list=rows()
T.eq(list[1].label,"PET","an added row")
T.eq(#list,4,"a removed row is gone")
list[1].onSelect(p.party[1],game)
T.eq(got and got[1],"SERPERIOR","the callback gets the Pokemon")
T.eq(got and got[2],game,"and the game")
T.eq((list[3].native or list[3]).action,"SWITCH","a moved row keeps what it does")
force("ui.party.submenu",function() return {{label="X",move="CUT"}} end)
T.eq(rows()[1].label,"X","a field move can be added")
force("ui.party.submenu",function() return {{label="X",move="TACKLE"}} end)
T.eq(rows()[1].label,"SUMMARY","a move the menu can't run keeps the port's list")
force("ui.party.submenu",nil)
p.badges[1]=true
p.party[1].moves={{id=15,pp=30},{id=19,pp=15}}
list=rows()
T.eq(list[1].label,"Cut","field moves come first")
T.eq(list[2].label,"Fly","in their order")
p.badges[1]=nil
local function menu()
  local co=coroutine.create(function() Services.choose(game,"List",{"1","2","3"}) end)
  assert(coroutine.resume(co))
end
menu()
Services.press(game,"up")
T.eq(game.service.index,#game.service.rows,"the port's lists wrap")
force("ui.list_menu",function() return {wrap=false,pageJump=false} end)
menu()
Services.press(game,"up")
T.eq(game.service.index,1,"unless a mod stops them")
Services.press(game,"right")
T.eq(game.service.index,1,"and their page keys")
force("ui.list_menu",nil)

local Naming=require("src.core.game5.Naming")
local function board()
  local screen=Naming.new(cart,game.font,game.small)
  screen:begin(p)
  screen:press("a")
  return screen
end
T.eq(board().chars[1],"A","the cartridge's first letter")
T.eq(probe.calls["ui.naming.grid"][2].maxLen,7,"the length of a name")
force("ui.naming.grid",function(nextLink,grid,ctx) grid=nextLink(grid,ctx) grid[1][1]="Z" return grid end)
T.eq(board().chars[1],"Z","another letter")
force("ui.naming.grid",function() return {{"A"}} end)
T.eq(board().chars[1],"A","a grid of another shape is refused")

local b=game.battle
b.p,b.hero,b.ballId=p,p.party[1],4
local ran={}
local function run(potion) ran[#ran+1]=potion or b.ballId return "done" end
T.eq(b:useItem(17,b.hero,run),"done","an item is used in battle")
T.eq(probe.calls["item.use"][3],"POTION","the item has its name")
T.eq(probe.calls["item.use"][4].species,"SERPERIOR","and who it is for")
force("item.use",function(nextLink,g,battle,id,target) return nextLink(g,battle,"GREAT_BALL",target) end)
b:useItem(4,nil,run)
T.eq(ran[2],3,"another Ball can take its place")
force("item.use",function() end)
T.eq(b:useItem(17,b.hero,run),nil,"a mod can claim the use")
T.eq(#ran,2,"and nothing runs")

for i=2,4 do p.party[i]=b:mon(504,5) end
b.script,b.mode,b.count,b.cursor=true,"party",4,1
b:press("down")
T.eq(b.cursor,3,"the battle party is a grid")
force("ui.party.grid_navigation",function() return false end)
b.cursor=1
b:press("down")
T.eq(b.cursor,2,"or a list")
local list=probe.ui.ListMenu.new(game,"PICK",{{label="A"},{label="B"}},{})
T.eq(probe.calls["ui.list_menu"][2].title,"PICK","mod lists ask for their options")
T.check(list~=nil,"and open")
DSHost.close(game)
T.finish()
