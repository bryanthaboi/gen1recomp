-- Plays the Pokéathlon without a window: a game table that is just enough for
-- src/core/game4/pokeathlon, and hands that run a Hurdle Dash.
local Profile=require("src.core.game4.Profile")
local Ui=require("src.core.game4.pokeathlon.Ui")
local Support={}

function Support.cart()
  local rom=os.getenv("HEARTGOLD_ROM")
  if not rom then return end
  local file=assert(io.open(rom,"rb"))
  local cart=require("src.import.gen4.Cart").open(file:read("*a"));file:close()
  return cart
end

-- random is seeded, so every run is the same. sounds counts what was played.
function Support.game(cart,seed)
  local state=seed or 1
  local function random(a,b)
    state=(state*1103515245+12345)%0x80000000
    local v=math.floor(state/65536)
    if not a then return v/32768 end
    if not b then a,b=1,a end
    return a+v%(b-a+1)
  end
  require("src.core.Input"):init(true)
  local p=Profile.new(0,"Ethan")
  local game={cart=cart,player=p,random=random,sounds={},levels={},music={},dialogue=require("src.core.game4.Dialogue").new(cart)}
  game.audio={play=function(_,id) game.music[#game.music+1]=id end,cry=function() end,stopMusic=function() end,
    fadeMusic=function() end,fanfare=function() end,stopEffect=function() end,
    effect=function(_,id,_,level) game.sounds[id]=(game.sounds[id] or 0)+1;game.levels[id]=level end}
  p.starter,p.box,p.settings=155,{},{1,0,0,0,0,0}
  p.party={{species=155,level=30,isStarter=true},{species=25,level=20},{species=16,level=20}}
  require("src.core.game4.battle.Roster").prepare(cart,p)
  return game
end

-- One tick at a time until the panel has closed. each(ui,n) runs before each.
function Support.play(ui,limit,each)
  for n=1,limit or 60000 do
    if ui.game.menu~=ui then return n end
    if each then each(ui,n) end
    ui:update(1/30)
  end
  error("The Pokéathlon did not end")
end

-- Jumps as late as it still counts as well timed: all twelve hurdles a boost.
function Support.jump(scene)
  if scene.phase~="race" then return end
  for i,runner in ipairs(scene.runners) do
    if runner.state=="run" and not runner.finished then
      for _,h in ipairs(runner.hurdles) do
        local y=120-runner.radius
        if h.standing and y>=h.y and y-24<h.y then scene:touch(({48,128,208})[i],130);break end
      end
    end
  end
end
-- Picks the first three of the party, reads everything and jumps well.
function Support.autoplay(ui,n)
  local scene=ui.scene
  if scene.runners then return Support.jump(scene) end
  if n%30~=0 then return end
  if scene.picked and not scene.question and not scene.held then
    for i=0,2 do if not scene.picked[i] then scene.panel,scene.index="party",i;break end end
  end
  ui:keypressed("z")
end
Support.Ui=Ui

-- A player who has done nearly everything: records, medals, points and cards.
function Support.fill(p)
  local Save=require("src.core.game4.pokeathlon.Save")
  Save.addPoints(p,54321)
  local teams={{155,25,16},{6,9,3},{94,65,133},{143,131,241},{249,250,493}}
  for course=0,3 do
    local scores={150-10*course,130,90}
    local mons={}
    for i,species in ipairs(teams[course+1]) do mons[i]={species=species,form=0,gender=i%2,shiny=i==3} end
    Save.setCourse(p,course,{total=470-10*course,scores=scores,mons=mons})
    for i,species in ipairs(teams[course+1]) do for c=0,(i==1 and 4 or course) do Save.addMedal(p,species,c) end end
  end
  for n=1,40 do Save.addMedal(p,n*7,n%5) end
  local best={2300,55,61,70,72,520,0x4100,99,33}
  for event=0,8 do
    Save.addResult(p,event,best[event+1],teams[event%5+1])
    if event%2==0 then Save.addResult(p,event,event==0 and 3500 or 5,teams[(event+1)%5+1]) end
    Save.setBest(p,event,event*13+10)
  end
  for name in pairs(Save.counts) do Save.add(p,name,name=="playTime" and 3725 or 1234) end
  p.flags=p.flags or {}
  for _,flag in ipairs{"239","240","241"} do p.flags[flag]=os.getenv("HG_GOALS")~="0" or nil end
  for i=0,6 do p.apricorns=p.apricorns or {};p.apricorns[tostring(i)]=99 end
end
-- Opens one of the screens besides the course, by its short name.
function Support.show(game,name)
  local kinds={medals=1,event=2,trophies=3,course=4}
  local base="src.core.game4.pokeathlon."
  if kinds[name] then require(base.."Records").open(game,kinds[name],function() end)
  else require(base.."Shop").open(game,name=="cards" and "cards" or "prizes",function() end) end
  return game.menu
end
-- Stands in every room of the Dome, with the statues and the window of records.
function Support.maps(game,shot)
  local rooms={{280,15,20},{281,14,14},{282,14,12},{283,8,10},{284,8,9},{285,8,9},{286,8,9},{287,7,8}}
  local prepare=require("src.core.game4.battle.Roster").prepare
  for _,at in ipairs(rooms) do
    local p=Profile.new(0,"Ethan")
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
    p.party={{species=155,level=30,isStarter=true},{species=25,level=20},{species=16,level=20}}
    p.box,p.settings={},{1,0,0,0,0,0}
    Support.fill(p)
    require("src.core.game4.pokeathlon.Save").setStatues(p,{{species=155},{species=25},{species=241}})
    p.map,p.x,p.z,p.dir=at[1],at[2],at[3],"up"
    prepare(game.cart,p)
    game.player,game.title=p,nil
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    p.map,p.dir=at[1],"up"
    local best
    for x=0,40 do for z=0,40 do
      local d=math.abs(x-at[2])+math.abs(z-at[3])
      if (not best or d<best[1]) and game.world:canStand(at[1],x,z) then best={d,x,z} end
    end end
    p.x,p.z=best[2],best[3]
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    if at[1]==287 then require("src.core.game4.pokeathlon.Statues").set(game) end
    shot()
  end
  for page=0,1 do
    game.menu=require("src.core.game4.pokeathlon.RecordsWindow").new(game,page,function() end)
    shot();game.menu,game.fieldPanel=nil,nil
  end
end

return Support
