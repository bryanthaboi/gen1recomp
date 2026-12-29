-- The big buttons on the lower of two screens, in the Celadon Prize Corner.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/choices_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold choice buttons")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=require("tests.gen4.support.screens").love()
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="gamecorner" then Maps[id]=row end end
local Run=require("tests.gen4.support.field_run")
local Choices=require("src.core.game4.field.Choices")
local Roster=require("src.core.game4.battle.Roster")
local Preferences=require("src.core.game4.Preferences")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq=T.check,T.same

-- ------- where the arrows lead, as in the original's tables: up, down, left, right

local function fake(count)
  local game={dualScreen=true,effect=function(self) self.sounds=(self.sounds or 0)+1 end}
  local items={buttons=true}
  for i=1,count do items[i]={value=i,button={text="B"..i}} end
  game.list={items=items,cursor=1,done=function(value) game.result=value end}
  return game
end
local ways={
  [2]={{1,2,1,1},{1,2,2,2}},
  [4]={{1,2,1,1},{1,3,2,2},{2,4,3,3},{3,4,4,4}},
  [5]={{1,3,1,2},{2,4,1,2},{1,5,3,4},{2,5,3,4},{4,5,5,5}},
  [6]={{1,3,1,2},{1,4,1,2},{1,5,3,4},{2,6,3,4},{3,5,5,6},{4,6,5,6}},
  [7]={{1,3,1,2},{2,4,1,2},{1,5,3,4},{2,6,3,4},{3,7,5,6},{4,7,5,6},{6,7,7,7}},
  [8]={{1,3,1,2},{1,4,1,2},{1,5,3,4},{2,6,3,4},{3,7,5,6},{4,8,5,6},{5,7,7,8},{6,8,7,8}}}
for count,list in pairs(ways) do
  for i,to in ipairs(list) do
    for d,key in ipairs({"up","down","left","right"}) do
      local game=fake(count)
      game.list.cursor=i
      check(Choices.action(game,key),"a key is for the buttons")
      eq({game.list.cursor,game.sounds},{to[d],to[d]~=i and 1 or nil},("%d buttons, %s of %d"):format(count,key,i))
    end
  end
end
-- The middle of each button, and the gap between two.
local places={[2]={{128,72},{128,120}},[3]={{128,48},{128,96},{128,144}},[4]={{128,24},{128,72},{128,120},{128,168}},
  [5]={{64,48},{192,48},{64,96},{192,96},{192,144}},
  [7]={{64,24},{192,24},{64,72},{192,72},{64,120},{192,120},{192,168}}}
for count,list in pairs(places) do
  for i,at in ipairs(list) do
    local game=fake(count)
    Choices.pointer(game,at[1],at[2])
    check(game.pressing and game.list.cursor==i,("%d buttons, a touch on %d"):format(count,i))
    Choices.update(game,13/30)
    check(game.list and not game.result,"its outline blinks first")
    check(Choices.action(game,"z") and Choices.pointer(game,1,1),"and nothing else counts")
    Choices.update(game,1.5/30)
    eq({game.result,game.list,game.sounds},{i,nil,1},"then it is chosen")
  end
end
local gap=fake(5)
Choices.pointer(gap,64,144)
check(not gap.pressing,"there is no button left of the last of five")
local must=fake(3)
Choices.action(must,"x")
Choices.update(must,1)
eq(must.result,3,"B is the last one")
must=fake(3)
must.list.must=true
Choices.action(must,"x")
check(not must.pressing,"unless there has to be an answer")
must.dualScreen=false
check(not Choices.action(must,"z") and not Choices.shown(must),"one screen has no such buttons")

-- ------- the real scripts

Preferences.touch=function(x,y,dual,upper) if dual and not upper then return x,y end end
local p=goldenrod(0,155)
p.coins,p.inventory["444"]=5000,1
local r=Run.new(cart,p)
Roster.prepare(cart,p)
local game=r.game
game.dualScreen=true
game.screen=function() end
r:go(382,4,6)
local function step()
  if game.dialog and not (game.prompt and not game.pages[1]) then game.textTime=1e7;game:action("z")
  elseif game.dialog then game.textTime=1e7 end
  game.fade=nil
  if r.ev.thread then r.ev:update(0.2) end
  Choices.update(game,0.2)
end
local function until_(what,label)
  for _=1,400 do if what() then return check(true,label) end step() end
  check(false,label)
end
local function list() return game.list end
local function yesno() return game.prompt and not game.pages[1] and not game:isPrinting() end
r:walk(382,3,3)
r.w:object(382,0).dir="down"
local drain=r.drain
r.drain=function() end
r:press("up")
game:talk()
until_(list,"the clerk has a list")
check(Choices.shown(game) and game.menuAway==r.ev.thread,"the field's menu is away")
eq(#game.list.items,3,"machines, items or nothing")
Choices.draw(game)
game.hud:draw(game)
eq(game.list.items[1].button.text,"TECHNICAL MACHINE","the first button")
game:pointer(128,48)
game:pointer(256,96)
check(game.pressing,"a touch on it")
until_(function() return list() and #game.list.items==7 end,"the machines")
eq(game.list.items[1].button.text,"ENDURE\n2,000 Coins","two lines on a button")
check(not game.list.items[1].text:find("\n"),"and one in the list of a single screen")
Choices.draw(game)
game:action("right")
eq(game.list.cursor,2,"two columns")
game:action("left")
game:action("z")
until_(yesno,"are you sure?")
check(Choices.shown(game),"YES and NO are buttons, too")
eq(Choices.label(game,191,46).align,"center","in the middle")
Choices.draw(game)
game:action("up")
check(not game.no,"up is YES")
game:action("down")
check(game.no,"down is NO")
game:action("down")
check(game.no,"and stays there")
local coins=p.coins
game:pointer(256,2*70)
check(game.pressing and not game.no,"YES by touch")
until_(function() return p.coins<coins end,"which is paid")
for _=1,400 do
  if not r.ev.thread then break end
  if (game.list or yesno()) and not game.pressing then game:action("x") end
  step()
end
eq({coins-p.coins,p.inventory["385"]},{2000,1},"the machine")
check(not r.ev.thread and not game.list and not Choices.shown(game),"B leaves, and the menu is back")

-- A list on one screen gives the script the same answer for B.
game.dualScreen=false
r.drain=drain
local chosen
r.choose=function(_,l) if #l.items==3 then chosen=l;return end end
r:talk("up")
check(chosen and not r.ev.thread,"one screen leaves with B as well")
T.finish()
