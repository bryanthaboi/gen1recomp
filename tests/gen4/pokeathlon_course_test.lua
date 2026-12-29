-- A whole Pokéathlon course without a window: choosing, cancelling, three
-- Hurdle Dashes by touch and by key, the result and what is saved.
package.path="./?.lua;"..package.path
local Support=require("tests.gen4.support.pokeathlon")
local cart=Support.cart()
if not cart then print("SKIP pokeathlon_course_test: HEARTGOLD_ROM is not set");return end
local Course=require("src.core.game4.pokeathlon.Course")
local Data=require("src.core.game4.pokeathlon.Data")
local Events=require("src.core.game4.pokeathlon.Events")
local HurdleDash=require("src.core.game4.pokeathlon.events.HurdleDash")
local Save=require("src.core.game4.pokeathlon.Save")
local Teams=require("src.core.game4.pokeathlon.Teams")
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end

-- Every event has its file. One that isn't built keeps its courses closed.
for number=0,9 do
  local event=Events.get(number)
  eq(event.number,number,"number of event "..number)
  if event.built then
    eq(type(event.new)=="function" and type(event.words)=="function",true,"event "..number.." has what a course needs")
  end
end
for number=0,4 do
  local all=true
  for _,event in ipairs(Data.course(cart,number)) do all=all and Events.get(event).built end
  eq(Course.ready(cart,number),all,"course "..number.." opens with its events")
  if not all then
    local game,result=Support.game(cart),nil
    Course.open(game,{number=number},function(r) result=r end)
    eq(result.cancelled,true,"course "..number.." is refused");eq(game.menu,nil,"and nothing opens")
    eq(game.player.pokeathlon,nil,"and nothing is saved")
  end
end

-- From here on a course is three Hurdle Dashes. The party's natures are drawn
-- anew, or they would depend on how many courses were refused above.
math.randomseed(2)
require("src.core.game4.Rng").seed(2)
Data.course=function() return {0,0,0} end
do
  local game,result=Support.game(cart),nil
  local ui=Course.open(game,{number=2,supreme=false},function(r) result=r end)
  Support.play(ui,2000,function(_,n) if n%30==0 then ui:keypressed("x") end end)
  eq(result.cancelled,true,"B leaves the choice");eq(game.player.pokeathlon,nil,"nothing saved")
end
local wins=0
for seed=1,2 do
  local game,result=Support.game(cart,seed),nil
  local p=game.player
  local ui=Course.open(game,{number=2,supreme=seed==2},function(r) result=r end)
  Support.play(ui,60000,Support.autoplay)
  eq(game.menu,nil,"the panel closed");eq(game.fieldPanel,nil,"the field is back")
  eq(Save.valid(p.pokeathlon),true,"saved data is valid")
  eq(Save.points(p),result.total,"points as announced")
  eq(Save.count(p,"joined"),1,"one course");eq(Save.event(p,0).times,3,"three events")
  eq(#Save.event(p,0).top,3,"three results kept")
  local top=Save.event(p,0).top
  eq(top[1].score<=top[2].score and top[2].score<=top[3].score,true,"the fastest first")
  local won=result.rank==0
  if won then wins=wins+1 end
  eq(Save.hasMedal(p,155,2),won,"a medal for the winner");eq(Save.course(p,2)~=nil,won,"a record for the winner")
  eq(#Save.statues(p),won and 3 or 0,"statues of winners");eq(Save.count(p,"jumps")>0,true,"jumps were counted")
  eq(#p.party,3,"the party is as it was")
end
eq(wins>0,true,"good jumping wins")

-- One race. The three lanes are the player's; up, left and right jump too.
local function race(seed)
  -- The natures of the party come from here, and so how fast it is.
  math.randomseed(seed+4)
  require("src.core.game4.Rng").seed(seed+4)
  local game=Support.game(cart,seed)
  local mons={}
  for i=1,3 do mons[i]=Teams.mon(game,game.player.party[i]) end
  local teams={Teams.player(game,mons)}
  for i,npc in ipairs(Teams.choose(0,false,game.random)) do teams[i+1]=Teams.npc(game,npc) end
  local course=Course.state(0,{0,0,0},teams,false)
  local out={course=course}
  out.ui=Support.Ui.open(game,function(ui) return ui:run(HurdleDash.new(ui,course)) end,function(r) out.result=r end)
  return out
end
local function total(course,name) local n=0;for m=1,3 do n=n+course.deeds[1][m][name] end;return n end
local good=race(1)
Support.play(good.ui,9000,function(ui) Support.jump(ui.scene) end)
eq(#good.result,4,"a result for each team");eq(total(good.course,"failures"),0,"no hurdle knocked over")
eq(total(good.course,"jumps"),good.course.instructions,"each jump was an instruction")
local idle=race(1)
Support.play(idle.ui,9000)
eq(total(idle.course,"jumps"),0,"nobody jumps alone");eq(total(idle.course,"failures")>30,true,"every hurdle falls")
eq(good.result[1]<idle.result[1],true,"jumping is faster")
for team=2,4 do eq(good.result[team]>=2400 and good.result[team]<=6000,true,"computer team "..team) end
local keys=race(1)
local lanes={left=1,up=2,down=2,right=3}
for key,lane in pairs(lanes) do
  local r=race(1)
  for _=1,400 do r.ui:update(1/30);if r.ui.scene.phase=="race" then break end end
  for _=1,10 do r.ui:update(1/30) end
  r.ui:keypressed(key);r.ui:update(1/30);r.ui:update(1/30)
  for m=1,3 do eq(r.course.deeds[1][m].jumps,m==lane and 1 or 0,key.." makes lane "..lane.." jump ("..m..")") end
end
keys.ui:update(1/30)

-- The marks in a message: which lines are centred and which are twice as high.
local function marks(number)
  local out={}
  for i,line in ipairs(Data.layout(cart,309,number)) do out[i]=(line.center and "c" or "-")..(line.tall and "t" or "-") end
  return table.concat(out," ")
end
eq(marks(2),"-- -- ct --","ready, then the big word");eq(marks(166),"ct","the banner's name")
eq(marks(187),"c-","its place");eq(marks(253),"-t -- --","the winner of an event");eq(marks(0):find("[ct]"),nil,"plain text")
-- The box keeps count of the lines as it goes on.
local box=race(1).ui.box
box:message(309,2)
for _=1,200 do box:tick() end
eq(box.layout[box.line].center,nil,"first part");box:key("z")
eq(box.layout[box.line].tall and box.text:find("THLON",1,true)~=nil,true,"the big word has its mark")
print(("pokeathlon_course_test: %d checks passed"):format(checks))
