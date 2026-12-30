-- The four record machines of the Pokéathlon Dome: what they count, and how
-- the cursor moves by key and by touch.
package.path="./?.lua;"..package.path
local Support=require("tests.gen4.support.pokeathlon")
local Records=require("src.core.game4.pokeathlon.Records")
local Save=require("src.core.game4.pokeathlon.Save")
local Data=require("src.core.game4.pokeathlon.Data")
local cart=Support.cart()
if not cart then print("SKIP pokeathlon_records_test: HEARTGOLD_ROM is not set");return end
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end

-- What is counted.
local game=Support.game(cart)
local p=game.player
Save.addPoints(p,1)
eq(Records.goals(p),false,"goals of a new player")
eq(Records.trust(cart,p)+Records.collective(p)+Records.potential(cart,p),0,"no trophies yet")
for i,want in ipairs{0,1,2,2,3} do
  -- Trust Trophies: one, two, five, ten ... Pokémon with every medal.
  local n=({0,1,2,4,5})[i]
  p.pokeathlon.medals={}
  for species=1,n do p.pokeathlon.medals[tostring(species)]=31 end
  eq(Records.trust(cart,p),want,n.." medalists")
end
for i,want in ipairs{0,1,1,2} do
  Save.setCourse(p,0,{total=({419,420,449,450})[i],scores={1,1,1,1},mons={{species=1},{species=2},{species=3}}})
  eq(Records.collective(p),want,"collective trophies "..i)
end
eq(Records.friendship(2999),0,"friendship below");eq(Records.friendship(3000),1,"first friendship trophy")
eq(Records.friendship(4500),10,"all friendship trophies")
Save.addResult(p,0,2401,{1,2,3});eq(Records.event(cart,p,0),false,"hurdles too slow")
Save.addResult(p,0,2400,{1,2,3});eq(Records.event(cart,p,0),true,"hurdles in time")
Save.addResult(p,1,50,{1,2,3});eq(Records.event(cart,p,1),true,"fifty flags")

-- The goal of the game stands among the player's results.
local Events=require("src.core.game4.pokeathlon.screens.EventRecords")
local list,own=Events.entries(cart,p,2)
eq(own,false,"nothing better than the goal");eq(list[1].score,Data.target(cart,2),"goal first");eq(list[2],nil,"only the goal")
Save.addResult(p,2,Data.target(cart,2),{1,2,3})
list,own=Events.entries(cart,p,2)
eq(own,false,"as good isn't better");eq(list[2].score,Data.target(cart,2),"own result second")
Save.addResult(p,2,Data.target(cart,2)+1,{4,5,6})
list,own=Events.entries(cart,p,2)
eq(own,true,"better than the goal");eq(list[1].mons[1],4,"own result first");eq(list[2].mons[1],152,"then the goal")
for _=1,5 do Save.addResult(p,2,200,{7,8,9}) end
list=Events.entries(cart,p,2)
eq(#list,5,"five results");eq(list[5].score,200,"the goal is gone")

-- The machines themselves.
local function open(kind,empty)
  local g=Support.game(cart)
  if not empty then Support.fill(g.player);eq(Save.valid(g.player.pokeathlon),true,"the made-up records are valid") end
  local closed
  local ui=Records.open(g,kind,function() closed=true end)
  local function run(n) for _=1,n do if g.menu==ui then ui:update(1/30) end end end
  run(12)
  return ui,ui.scene,run,function() return closed end
end
local function press(ui,run,keys,wait) for key in keys:gmatch("[^,]+") do ui:keypressed(key);run(wait or 1) end end
-- mousepressed counts in the pixels of a window of 512 by 384.
local function tap(ui,x,y) local ox,oy=128,192;ui:mousepressed(x+ox,y+oy,1) end

for kind=1,4 do
  for _,empty in ipairs{true,false} do
    local ui,scene,run,closed=open(kind,empty)
    eq(ui.light.bottom,0,"machine "..kind.." is lit")
    press(ui,run,"down,right,right,down,left,up,z",10)
    if not closed() then ui:keypressed("x") end
    run(20);eq(closed(),true,"B closes machine "..kind)
    ui,scene,run,closed=open(kind,empty)
    tap(ui,225,176);run(20);eq(closed(),true,"RETURN closes machine "..kind)
  end
end

local ui,scene,run=open(1)
eq(scene.pages,2,"two pages of species");eq(scene:chosen(),scene.species[1],"first species")
press(ui,run,"right,right,right,right,right");eq(scene.cursor,5,"end of the row")
press(ui,run,"right",12);eq(scene.page,1,"next page");eq(scene.cursor,0,"at its left edge")
press(ui,run,"left",12);eq(scene.page,0,"page before");eq(scene.cursor,5,"at its right edge")
press(ui,run,"down,down,down,down,down");eq(scene.cursor,30,"RETURN is below")
press(ui,run,"up");eq(scene.cursor,29,"and back up")
tap(ui,240,84);run(12);eq(scene.page,1,"arrow by touch");eq(scene.cursor,0,"first place")
tap(ui,70,60);run(1);eq(scene.cursor,7,"species by touch")

ui,scene,run=open(2)
press(ui,run,"down,right");eq(scene.event,6,"event by key")
press(ui,run,"up,up");eq(scene.cursor,-1,"the mode is above");press(ui,run,"z");eq(scene.link,true,"link results");eq(scene.event,nil,"no event yet")
press(ui,run,"down");eq(scene.event,1,"back in the same column")
tap(ui,230,8);run(1);eq(scene.link,false,"mode by touch")
tap(ui,8+48*4+4,120);run(1);eq(scene.event,9,"event by touch")

ui,scene,run=open(4)
press(ui,run,"down");eq(scene.page,1,"next course");eq(scene.shift,64,"slides in from the right")
run(6);eq(scene.shift,0,"and has arrived")
press(ui,run,"up");eq(scene.shift,-64,"from the left")
run(6);tap(ui,208,144);run(1);eq(scene.page,4,"course by touch");eq(scene.shift,0,"without a record nothing slides")
press(ui,run,"down");eq(scene.cursor,5,"RETURN is last");eq(scene.page,4,"and keeps the page")
-- The statistics always have words to draw, with and without the Data Cards.
do
  local Window=require("src.core.game4.pokeathlon.RecordsWindow")
  for _,full in ipairs{false,true} do
    local game=Support.game(cart)
    if full then for card=0,26 do Save.buyCard(game.player,card) end end
    for page,count in pairs{[0]=10,[1]=10,[2]=9} do
      local window=Window.new(game,page,function() end)
      for i=0,count-1 do
        local label,value=window:line(page*10+i)
        eq(type(label)=="string" and type(value)=="string",true,"line "..page*10+i)
        if full then eq(label~="???" and value~="",true,"shown line "..page*10+i) end
      end
      window:close()
    end
  end
end
print(("pokeathlon_records_test: %d checks passed"):format(checks))
