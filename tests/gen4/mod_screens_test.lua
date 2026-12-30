-- Mod screens, start menu rows and options rows in the real HeartGold game.
package.path="./?.lua;./?/init.lua;"..package.path
local version=require("tests.gen4.support.johto").version
local path=os.getenv(version:upper().."_ROM")
if not path then print("HeartGold mod screens skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local DSHost=require("src.mods.DSHost")
require("src.core.GameVersion").set(version)
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"),version)
f:close()
local MOD=[[
  local mod=...
  local out=mod.exports
  out.log,out.events,out.force={}, {}, {}
  local function note(text) out.log[#out.log+1]=text end
  mod.content.screens:register("ProbeScreen",{new=function(game,word)
    return {game=game,isOpaque=true,enter=function() note("enter "..word) end,exit=function() note("exit") end,
      update=function(self) if self.game.input:wasPressed("b") then self.game.stack:pop() end end,
      draw=function() note("draw") end}
  end})
  for _,name in ipairs({"screen.pushed","screen.popped"}) do
    mod.events:on(name,function(ev) out.events[#out.events+1]={name,ev.state} end)
  end
  for _,name in ipairs({"screen.render_visible","ui.start_menu.items","ui.options.rows"}) do
    mod.hooks:wrap(name,function(nextLink,...)
      if out.force[name] then return out.force[name](nextLink,...) end
      return nextLink(...)
    end)
  end
  out.ui=mod.ui
]]

love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Screens","version":"1.0",
  "api":3,"games":["gen4"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",MOD)
local r=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155))
local game=r.game
DSHost.start(game,version)
local DSScreens=require("src.mods.DSScreens")
local probe=assert(game.mods and game.mods.exports.probe)

local function key(name)
  game.input:keypressed(name)
  game:step(1/60)
  game.input:keyreleased(name)
  game:step(1/60)
end
local function draw()
  probe.log={}
  DSScreens.draw(game)
  return #probe.log
end
T.check(not DSScreens.isOpen(game),"nothing is open at first")
T.check(not pcall(probe.ui.push,game,"NoSuchScreen"),"an unregistered id is refused")
probe.ui.push(game,"ProbeScreen","hello")
local state=game.stack:top()
T.eq(probe.log[1],"enter hello","push arguments reach enter")
T.check(state and probe.events[1][1]=="screen.pushed" and probe.events[1][2]==state,"screen.pushed")
T.eq(draw(),1,"the screen draws")
probe.force["screen.render_visible"]=function(_,s) return s.screenId~="ProbeScreen" end
T.eq(draw(),0,"screen.render_visible hides the drawing")
probe.force["screen.render_visible"]=nil
local clock=game.time
game:step(1/60)
T.eq(game.time,clock,"the game waits behind a screen")
probe.log={}
key("x")
T.check(not DSScreens.isOpen(game) and probe.log[1]=="exit","the screen still gets input and closes")
T.check(probe.events[2][1]=="screen.popped" and probe.events[2][2]==state,"screen.popped")
game:step(1/60)
T.check(game.time>clock,"the game goes on after it")

local done
local box=probe.ui.TextBox.new(game,"One.\nTwo.\fThree.",function() done=true end)
game.stack:push(box)
T.same(box.pages,{"One.\nTwo.","Three."},"a form feed starts a page")
for _=1,60 do game:step(1/60) end
key("z")
T.eq(box.page,2,"A turns the page")
for _=1,60 do game:step(1/60) end
key("z")
T.check(done and not DSScreens.isOpen(game),"A closes the last page")
T.check(not pcall(probe.ui.TextBox.new,game,"?",nil,{choice=true}),"choice is refused")

local picked
game.stack:push(probe.ui.Menu.new(game,{{label="ONE",onSelect=function() picked=1 end},
  {label="TWO",onSelect=function() picked=2 end}},{tx=1,ty=1,tw=8}))
key("down")
key("z")
T.check(picked==2 and not DSScreens.isOpen(game),"mod.ui.Menu picks a row")
T.eq(probe.ui.Font.width("AB"),game.font:width("AB"),"text is measured in the cartridge font")

probe.force["ui.options.rows"]=function(nextLink,_,rows)
  rows=nextLink(_,rows)
  for i=#rows,1,-1 do if rows[i].id=="controls" then table.remove(rows,i) end end
  rows[#rows+1]={id="probe.row",label="PROBE",value=function(gm) return gm==game and "YES" or "NO" end,
    step=function(gm,dir) probe.stepped={gm,dir} return true end}
  return rows
end
local called
probe.force["ui.start_menu.items"]=function(nextLink,gm,items)
  items=nextLink(gm,items)
  for i=#items,1,-1 do
    if items[i].id=="options" then table.remove(items,i)
    elseif items[i].id=="party" then items[i].label="TEAM" end
  end
  items[#items+1]={label="QUESTS",onSelect=function() called=true end}
  return items
end

local function thing()
  return setmetatable({getDimensions=function() return 256,256 end},{__index=function() return function() end end})
end
love.image={newImageData=thing}
for _,name in ipairs({"newImage","newQuad","newCanvas"}) do love.graphics[name]=thing end
local p=game.player
p.dex,p.starter,p.bag,p.gear,p.trainerCard,p.canSave,p.optionsButton=true,155,true,true,true,true,true
game.options=game.options or require("src.core.SaveData").defaultOptions()
local FieldMenu=require("src.core.game4.FieldMenu")
game.menu=FieldMenu.new(game)
T.check(game.menu.icons[7],"Options stays while a mod row is on its page")
T.eq(game.menu.icons[2].caption,"TEAM","a renamed row")
game.menu.cursor=7
game.menu:action(game,"z")
local page=game.menu.recomp:top()
T.eq(page.view[1].label,"QUESTS","a mod row heads the Options page")
local seen={}
for _,row in ipairs(page.view) do seen[row.id or row.label]=row end
T.check(not seen.controls and seen["probe.row"],"options rows are removed and added")
T.eq(seen["probe.row"].value({}),"YES","a mod row gets the game")
seen["probe.row"].step({},1)
T.check(probe.stepped[1]==game and probe.stepped[2]==1,"and its step too")
page.index=1
game.menu:action(game,"z")
T.check(called and not game.menu,"choosing the row closes the menu and calls the mod")
probe.force["ui.start_menu.items"]=function(nextLink,gm,items)
  items=nextLink(gm,items)
  for i=#items,1,-1 do if items[i].id=="options" then table.remove(items,i) end end
  return items
end
T.check(not FieldMenu.new(game).icons[7],"a removed row loses its button")
probe.force["ui.start_menu.items"]=function() return "bad" end
p.optionsButton=nil
T.check(FieldMenu.new(game).icons[7],"Options is there before the story gives it")
p.optionsButton=true
T.check(FieldMenu.new(game).icons[7],"an invalid answer keeps the vanilla rows")
probe.force["ui.start_menu.items"]=function(nextLink,gm,items)
  for _,item in ipairs(items) do
    if item.id=="bag" then item.onSelect=function() called="bag" end end
  end
  return nextLink(gm,items)
end
game.menu=FieldMenu.new(game)
game.menu.cursor=3
game.menu:action(game,"z")
T.eq(called,"bag","a replaced onSelect runs instead")

probe.ui.push(game,"ProbeScreen","last")
DSHost.close(game)
T.check(game.stack==nil and probe.log[#probe.log]=="exit","closing the game closes its screens")
T.check(require("src.render.Font").drawBox,"the shared font is back")
T.finish()
