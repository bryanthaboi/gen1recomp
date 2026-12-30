-- The five courses with the three events each has on the cartridge: played
-- well, played not at all, by touch and with the pad.
package.path="./?.lua;"..package.path
if not os.getenv("HEARTGOLD_ROM") then print("SKIP pokeathlon_courses_test: HEARTGOLD_ROM is not set");return end
local Throw=require("tests.gen4.support.pokeathlon_throw")
local Support=require("tests.gen4.support.pokeathlon")
local Players=require("tests.gen4.support.pokeathlon_players")
local Run=require("tests.gen4.support.pokeathlon_run")
local Course=require("src.core.game4.pokeathlon.Course")
local Data=require("src.core.game4.pokeathlon.Data")
local Save=require("src.core.game4.pokeathlon.Save")
local cart=Throw.cart
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end

local runs={PennantCapture=true,RelayRun=true,DiscCatch=true}
-- Whoever knows the event that is on.
local function hands()
  local each={}
  return function(ui,n)
    local scene=ui.scene
    local number=scene and scene.hud and scene.hud.event
    local name=number and Data.events[number]
    if not name then Throw.hold(ui);return Support.autoplay(ui,n) end
    if name=="HurdleDash" then return Support.autoplay(ui,n) end
    if runs[name] then
      each[number]=each[number] or Run.each(number)
      return each[number](ui)
    end
    return (Players[name] or Throw.players[name])(ui,scene,n)
  end
end
local function idle(ui,n)
  local scene=ui.scene
  Throw.hold(ui)
  if not (scene and (scene.runners or scene.hud and scene.hud.event)) then Support.autoplay(ui,n) end
end
-- number, seed: what is saved and what the desk is told.
local function play(number,seed,each,supreme)
  math.randomseed(seed)
  local out={game=Support.game(cart,seed),seen={}}
  local ui=Course.open(out.game,{number=number,supreme=supreme},function(r) out.result=r end)
  Support.play(ui,90000,function(_,n)
    local scene=ui.scene
    local event=scene and (scene.hud and scene.hud.event or scene.runners and 0)
    if event and out.seen[#out.seen]~=event then out.seen[#out.seen+1]=event end
    each(ui,n)
  end)
  eq(out.game.menu,nil,"course "..number.." closes")
  eq(Save.valid(out.game.player.pokeathlon),true,"what is saved is valid")
  eq(table.concat(out.seen," "),table.concat(Data.course(cart,number)," "),"the events of course "..number)
  return out
end

local wins=0
for number=0,4 do
  eq(Course.ready(cart,number),true,"course "..number.." is open")
  local good=play(number,number+1,hands(),number%2==1)
  local p=good.game.player
  eq(Save.points(p),good.result.total,"points as announced")
  for _,event in ipairs(Data.course(cart,number)) do eq(Save.event(p,event).times,1,"event "..event.." once") end
  eq(Save.hasMedal(p,155,number),good.result.rank==0,"medals for winners only")
  if good.result.rank==0 then wins=wins+1 end
  local bad=play(number,number+1,idle)
  eq(bad.result.rank>0,true,"nobody wins course "..number.." by standing about")
  print("course "..number,"played: rank "..good.result.rank.." with "..good.result.total,"idle: rank "..bad.result.rank)
end
eq(wins>=4,true,"courses can be won")
print("pokeathlon_courses_test: "..checks.." checks passed")
