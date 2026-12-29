-- Scripts of a mod for the people and tiles of a real HeartGold map.
package.path="./?.lua;./?/init.lua;"..package.path
local version=require("tests.gen4.support.johto").version
local path=os.getenv(version:upper().."_ROM")
if not path then print("HeartGold map scripts skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set(version)
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"),version)
f:close()
local Support=require("tests.support.ds_map_scripts")
local Lifecycle=require("src.core.game4.Lifecycle")
Support.write(version,"GOLDENROD_POKECENTER_1F",{PERSON="0",FULL="4",BROKEN="5",REFUSED="6",SIGN="362,356",STREET="GOLDENROD"})
local p=require("tests.gen4.support.goldenrod_save")(0,155)
p.map,p.x,p.z,p.dir=185,8,13,"up"
local r=require("tests.gen4.support.field_run").new(cart,p)
local game=r.game
game.scene.height=function(_,...) return game.world:height(...) end
for _,name in ipairs({"fanfarePlaying","effectPlaying","cryPlaying"}) do game.audio[name]=function() return false end end
game.adopted=nil
require("src.mods.DSHost").start(game,version)
local function object(id)
  for _,o in ipairs(game.world:objects(185)) do if o.id==id then return o end end
end
local function settle()
  local pages,last={}, nil
  for _=1,6000 do
    game.fade=nil
    if not game.motion and not game.events.thread and game:roaming() then return table.concat(pages," ") end
    game.time=(game.time or 0)+1/30
    if game.dialog then
      if last~=game.dialog then
        last=game.dialog
        pages[#pages+1]=type(last)=="table" and table.concat(last," ") or tostring(last)
      end
      game.textTime=1e7
      game:advance("z")
    elseif game.list then game:action("x")
    elseif game.motion then game:updateMotion(1/30)
    else game.events:update(1/30) end
  end
  error("the script never ends")
end
settle()
p.map,p.x,p.z=76,352,370
game:place()
settle()
p.map,p.x,p.z=185,8,13
game:place()
settle()
local stepped=0
local native=game.events.step
game.events.step=function(...) stepped=stepped+1 return native(...) end
Support.run(T,game,{person=0,full=4,broken=5,refused=6,toward="left",object=object,
  talk=function(id)
    local o=object(id)
    p.x,p.z,p.y,p.dir=o.x-1,o.z,o.y,"right"
    game.events:talk()
    return settle()
  end,
  sign=function()
    p.map,p.x,p.z,p.y,p.dir=76,362,357,nil,"up"
    game:place()
    settle()
    game.events:talk()
    local pages=settle()
    p.map,p.x,p.z,p.y=185,8,14,nil
    game:place()
    settle()
    return pages
  end,
  empty=function()
    p.x,p.z,p.dir=8,14,"down"
    game.events:talk()
    return 8,15
  end,
  walk=function()
    local before=stepped
    game:walk(p.dir=="down" and "up" or "down")
    settle()
    return stepped>before
  end,
  won=function()
    local b={game=game,player=p,trainer={id=1,class=1},foe={species=16,level=5},cart=cart,result="won",tutorialMode=true}
    game.battle=b
    Lifecycle.battleStarted(b)
    Lifecycle.battleEnded(b)
    game.battle=nil
  end})
T.finish("HeartGold map scripts")
