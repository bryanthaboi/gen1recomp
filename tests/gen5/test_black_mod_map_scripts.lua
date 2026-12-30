-- Scripts of a mod for the people and tiles of a real Black map.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black map scripts skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Support=require("tests.support.ds_map_scripts")
local Lifecycle=require("src.core.game5.Lifecycle")
local Story=require("src.core.game5.Story")
Support.write("black","ZONE_319",{PERSON="1",FULL="8",BROKEN="0",REFUSED="9",SIGN="753,646",STREET="ZONE_319"})
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then require("src.mods.DSHost").start(game,"black") end
local p=game.player
p.stage,p.starter,p.name,p.season,p.townMap,p.gender=5,495,"Test",1,true,"boy"
p.party[1]=game.battle:mon(497,50,20)
game:scene("field")
game:place({map="zone:319",x=754,y=650,dir="up"})
Lifecycle.enter(game,true)
local function object(id)
  for _,o in ipairs(game.field:actors(p)) do if o.id==id then return o end end
end
local function settle()
  local pages,last={}, nil
  for _=1,9000 do
    if not game.script and game.mode=="field" and not game.moving then return table.concat(pages," ") end
    if game.mode=="dialogue" or game.mode=="confirm" or game.mode=="services" then
      local text=game.page and table.concat(game.page," ")
      if text and text~=last then last=text pages[#pages+1]=text end
      game:keypressed("z") game:keyreleased("z")
    end
    game:step(1/60)
  end
  error("the script never ends")
end
local stepped=0
local native=Story.step
Story.step=function(...) stepped=stepped+1 return native(...) end
local toward={left={1,0},right={-1,0},up={0,1},down={0,-1}}
local function beside(o,dir) p.x,p.y,p.dir=o.x+toward[dir][1],o.y+toward[dir][2],dir end
Support.run(T,game,{person=1,full=8,broken=0,refused=9,toward="left",object=object,
  talk=function(id)
    beside(object(id),"right")
    game:interact()
    return settle()
  end,
  sign=function()
    beside({x=753,y=646},"up")
    game:interact()
    return settle()
  end,
  empty=function()
    p.x,p.y,p.dir=754,650,"down"
    game:interact()
    settle()
    return 754,651
  end,
  walk=function()
    local before=stepped
    game:walk(p.dir=="down" and "up" or "down")
    for _=1,60 do game:step(1/60) end
    settle()
    return stepped>before
  end,
  won=function()
    game.adopted.battle=game.battle
    local result,trainer=game.battle.result,game.battle.trainer
    game.battle.result,game.battle.trainer="win",{}
    Lifecycle.battleChanged(game)
    game.battle.result,game.battle.trainer=result,trainer
  end})
T.finish("Black map scripts")
