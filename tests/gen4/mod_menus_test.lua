-- Party, naming, list and item hooks in the real HeartGold game.
package.path="./?.lua;./?/init.lua;"..package.path
local version=require("tests.gen4.support.johto").version
local path=os.getenv(version:upper().."_ROM")
if not path then print("HeartGold mod menus skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local DSHost=require("src.mods.DSHost")
require("src.core.GameVersion").set(version)
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"),version)
f:close()
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Art","version":"1.0",
  "api":3,"games":["gen4"],"entry":"main.lua"}]])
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
local r=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155))
local game=r.game
DSHost.start(game,version)
local probe=assert(game.mods and game.mods.exports.probe)
local function force(name,fn) probe.force[name]=fn end
local PartyMenu=require("src.core.game4.Party")
local p=game.player
local closed=0
local function open()
  local menu=PartyMenu.new(cart,p,function() closed=closed+1 end)
  menu.game=game
  menu:keypressed("z")
  return menu
end
local menu=open()
local call=probe.calls["ui.party.submenu"]
T.eq(call[2][1].action,"SUMMARY","the cartridge's rows have names")
T.eq(call[2][#call[2]].action,"CANCEL","and end with Quit")
T.eq(call[3].species,"CYNDAQUIL","the Pokemon as a record")
T.eq(menu.buttons[1][1],128,"an untouched list keeps its layout")
T.check(not menu.buttons[1].label,"and its own buttons")

local got
force("ui.party.submenu",function(nextLink,...)
  local rows=nextLink(...)
  table.insert(rows,1,{label="PET",onSelect=function(mon,g) got={mon.species,g} mon.nickname="Ash" end})
  rows[#rows+1]={label="LIGHT",move="FLASH"}
  return rows
end)
menu=open()
T.eq(menu.buttons[1].label,"PET","an added row")
T.eq(menu.buttons[#menu.buttons][5],135,"Quit stays in its corner")
local field
for _,button in ipairs(menu.buttons) do field=field or button.field end
T.eq(field and field.move,148,"a field move by name")
menu:keypressed("z")
T.eq(got[1],"CYNDAQUIL","the callback gets the Pokemon")
T.eq(got[2],game,"and the game")
T.eq(p.party[1].nickname,"Ash","what it changed is kept")
T.check(not menu.buttons,"the list closes")
for i=1,12 do
  menu=open()
  menu.choice=math.min(i,#menu.buttons)
  for _,key in ipairs({"up","down","left","right"}) do
    menu:keypressed(key)
    T.check(menu.buttons[menu.choice],"the cursor stays on a button")
  end
end
force("ui.party.submenu",function() return {{label="X",action="NOPE"}} end)
T.check(not open().buttons[1].label,"an unknown action keeps the cartridge's list")
force("ui.party.submenu",nil)

local Bag=require("src.core.game4.Bag")
local Inventory=require("src.core.game4.Inventory")
local Naming=require("src.core.game4.field.Naming")
local function board() return Naming.new(game,"player",nil,function() end) end
local screen=board()
screen:action("z")
T.eq(screen.name[1],"A","the cartridge's first letter")
T.eq(probe.calls["ui.naming.grid"][2].maxLen,7,"the length of a name")
force("ui.naming.grid",function(nextLink,grid,ctx)
  grid=nextLink(grid,ctx)
  if not ctx.lower then grid[1][1]="Z" end
  return grid
end)
screen=board()
screen:action("z")
T.eq(screen.name[1],"Z","another letter")
force("ui.naming.grid",function() return {{"A"}} end)
screen=board()
screen:action("z")
T.eq(screen.name[1],"A","a grid of another shape is refused")

local DSMenus=require("src.mods.DSMenus")
local ran={}
local function run(id) ran[#ran+1]=id return "done" end
T.eq(DSMenus.useItem(game,nil,17,nil,run),"done","an item is used")
T.eq(probe.calls["item.use"][3],"POTION","the item has its name")
force("item.use",function(nextLink,g,battle,id,target) return nextLink(g,battle,"ANTIDOTE",target) end)
DSMenus.useItem(game,nil,17,nil,run)
T.eq(ran[2],18,"another item can take its place")
force("item.use",function() end)
local _,claimed=DSMenus.useItem(game,nil,17,nil,run)
T.check(claimed and #ran==2,"a mod can claim the use")
Inventory.add(p,450)
p.registered={450}
local Registered=require("src.core.game4.field.Registered")
local travel=p.travel
T.eq(Registered.use(game,1),true,"a registered item asks too")
T.eq(p.travel,travel,"and does nothing when it is claimed")
T.eq(probe.calls["item.use"][3],"BICYCLE","the Bicycle by name")

local Panels=require("src.core.game4.battle.Panels")
local b={game=game,kind="wild"}
local panel=setmetatable({page="party",cursor=1,battle=b,mons={{},{},{}}},Panels)
panel:_move(0,1)
T.eq(panel.cursor,3,"the battle party is a grid")
force("ui.party.grid_navigation",function() return false end)
panel.cursor=1
panel:_move(0,1)
T.eq(panel.cursor,2,"or a list")
panel.cursor=3
panel:_move(0,1)
T.eq(panel.cursor,7,"that ends with the way back")
local list=probe.ui.ListMenu.new(game,"PICK",{{label="A"},{label="B"}},{})
T.eq(probe.calls["ui.list_menu"][2].title,"PICK","mod lists ask for their options")
T.check(list~=nil,"and open")
DSHost.close(game)
T.finish()
