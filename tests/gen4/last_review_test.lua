-- What the last review of the whole port found: screens that ended the game
-- when they were drawn or a key was pressed, and a letter that was lost.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/last_review_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold last review")
local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=require("tests.gen4.support.screens").love()
require("src.core.Input"):init(true)
local Profile=require("src.core.game4.Profile")
local Dialogue=require("src.core.game4.Dialogue")
local Font=require("src.core.game4.Font")
local eq,check=T.eq,T.check
local function noop() end

local p,game
local function fresh(dual)
  p=Profile.new(0,"Ethan")
  p.party={{species=155,level=20,moves={33},isStarter=true},{species=16,level=10,moves={33}}}
  p.flags,p.vars,p.seen=p.flags or {},p.vars or {},{["155"]=true}
  p.mapCard,p.radioCard,p.money=true,true,999999
  game={cart=cart,player=p,dualScreen=dual,screen=noop,dialogue=Dialogue.new(cart),font=Font.new(cart),
    hud=require("src.core.game4.Hud").new(cart),effect=noop,
    audio={effect=noop,cry=noop,play=noop,stopMusic=noop,playing=function() end}}
end
local function fine(what,run)
  local ok,why=pcall(run)
  check(ok,what..(ok and "" or ": "..tostring(why)))
end

for _,dual in ipairs({false,true}) do
  local on=dual and " on two screens" or " on one screen"
  fresh(dual)
  -- Antidote, Full Heal and others have fewer than three lines.
  local mart=require("src.core.game4.Mart").new(cart,p,noop,"normal")
  mart.game,mart.audio=game,game.audio
  fine("every item of a shop is described"..on,function()
    mart:draw()
    local all={}
    for id=1,536 do if require("src.core.game4.Inventory").name(cart,id) then all[#all+1]=id end end
    mart.items=all
    for i,id in ipairs(all) do
      local size=mart:size()
      mart.first,mart.cursor=i-1-(i-1)%size,1+(i-1)%size
      if mart.text:message(221,id) then mart:draw() end
    end
  end)
  -- The Ruins of Alph stand in the table with a map nobody uses.
  local gear=require("src.core.game4.Gear").new(cart,p,noop)
  gear.audio,gear.game=game.audio,game
  local map=require("src.core.game4.GearMap").new(gear,0,0)
  for _,place in ipairs(map.places) do
    map.x,map.y=place.x,place.y
    if map:place() then check(map:name(),"map "..place.map.." has a name"..on) end
  end
end

-- Select turns to the other screen, and only the Pokédex has something else.
do
  local Flow=require("src.core.game4.Flow")
  local self=setmetatable({view=1,selected=3,game={}},{__index=Flow})
  local poll=coroutine.wrap(function() return self:poll() end)
  poll()
  self.key="select"
  fine("Select with something selected",poll)
  eq(self.view,2,"turns to the other screen")
end

-- The wishes of the Pokédex's search light up when they are chosen.
do
  fresh()
  for id=1,493 do p.seen[tostring(id)]=true end
  p.nationalDex=true
  local Dex=require("src.core.game4.Dex")
  Dex.resume=nil
  local dex=Dex.new(cart,p,noop)
  dex.audio,dex.game=game.audio,{dualScreen=true,screen=noop}
  local function run(n) for _=1,n do dex:update(1/60) dex:draw() end end
  local lit
  fine("a wish of the search can be chosen",function()
    run(60) dex:keypressed("y") run(120)
    dex:keypressed("z")
    for _=1,60 do run(1) lit=lit or dex.lit and dex.lit[1]=="wish" end
  end)
  check(lit,"and lights up")
end

-- A letter is taken away before anything else is given.
do
  local Change=require("src.core.game4.FormChange")
  eq(Change.concerns(137,{species=487,item=112}),false,"Mail is written, whoever holds what")
  eq(Change.concerns(112,{species=487}),true,"the Orb is up to this file")
  fresh()
  p.party[2]={species=487,level=50,moves={33},item=137,mail={kind=0}}
  p.inventory={["112"]=1}
  local party=require("src.core.game4.Party").new(cart,p,noop)
  party.game,party.audio,party.cursor=game,game.audio,2
  local result
  Change.give(party,112,function(to) result=to end)
  for _=1,40 do
    if not party.errand then break end
    party:keypressed("z")
    for _=1,12 do party:update(1/60) end
  end
  eq(result,false,"no Orb for one that holds a letter")
  eq(p.party[2].item,137,"it keeps the paper")
  check(p.party[2].mail,"and the words")
end

-- The team for the Frontier: SUMMARY and out again.
for _,touch in ipairs({false,true}) do
  fresh(touch)
  local Select=require("src.core.game4.frontier.Select")
  Select.open(game,"tower",2,noop)
  local screen=game.pc or game.menu
  fine("the summary of the team"..(touch and " by touch" or ""),function()
    screen:draw() screen:keypressed("z") screen:keypressed("down") screen:keypressed("z")
    assert(screen.details,"no summary")
    for _=1,120 do screen:update(1/60) end
    screen:draw()
    if touch then screen:pointer(230,180) end
    for _=1,10 do if screen.details then screen:keypressed("x") for _=1,60 do screen:update(1/60) end end end
    assert(not screen.details,"no way out")
    screen:draw()
  end)
end

-- Two screens: the Frontier's menus are on the upper one, and tapped there.
do
  local App=require("src.core.game4.frontier.App")
  local Menus=require("src.core.game4.frontier.Menus")
  local function tap(x,y,above)
    local app=setmetatable({game={dualScreen=true,audio=game.audio},audio=game.audio,pressed={},state="run"},App)
    local menu=Menus.menu(app,{x=18,y=5,first=0,cancel=true})
    for i=1,4 do menu:add("line "..i,i) end
    menu:show()
    menu.wide,menu.delay=10,0
    app:pointer(x,y,above)
    return menu:update(app.pressed)
  end
  check(App.upper,"taps on the upper screen arrive")
  for i=1,4 do eq(tap(160,40+16*i-8,true),i,"line "..i.." can be tapped") end
  eq(tap(160,60),nil,"the lower screen chooses nothing")
end
T.finish()
