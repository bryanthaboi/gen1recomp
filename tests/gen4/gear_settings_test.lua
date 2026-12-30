-- The Pokégear's backgrounds: the page in the settings by key and by stylus,
-- and that the whole Pokégear takes on the chosen one. Needs HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold Pokégear settings")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then return T.finish() end
love=setmetatable({},{__index=require("tests.love_stub")})
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
require("src.core.Input"):init()
love.mouse={isDown=function() return false end}
local Art=require("src.core.game4.UiArt")
local Gear=require("src.core.game4.Gear")
local Strip=require("tests.gen4.support.gear")
local Profile=require("src.core.game4.Profile")
local Settings=require("src.core.game4.GearSettings")
local check,eq=T.check,T.eq

local function open(p,cards)
  p.mapCard,p.radioCard=cards,cards
  local game={cart=cart,player=p,sounds={},font=require("src.core.game4.Font").new(cart)}
  game.audio={effect=function(_,id) game.sounds[#game.sounds+1]=id end}
  local closed={}
  local gear=Gear.new(cart,p,function() closed[1]=true end)
  gear.audio,gear.game=game.audio,game
  return gear,game,closed
end
local function run(gear,n) for _=1,n or 1 do gear:update(1/30) end end
local function key(gear,k,n) gear:keypressed(k); run(gear,n or 1) end
local function touch(gear,x,y,n) gear:mousepressed(x*2,y*2,1); run(gear,n or 1) end

eq(Settings.skin({}),0,"everyone begins with the first background")
eq(Settings.skin({sprite=97}),0,"girls too")
for _,bad in ipairs({6,-1,1.5,"2"}) do eq(Settings.skin({gearSkin=bad}),0,"a broken one is the first") end

-- ------- by key
do
  local p=Profile.new(0,"Ethan")
  local gear,game,closed=open(p,true)
  local seen={}
  for _=1,6 do key(gear,"right");seen[#seen+1]=gear.picked end
  eq(table.concat(seen," "),"close settings radio map phone close","the strip from left to right")
  key(gear,"right")
  key(gear,"z",30)
  check(gear.setting and gear.settings.inside,"the settings, with the cursor in them")
  eq(game.sounds[#game.sounds],2370,"changing cards has its sound")
  key(gear,"x")
  check(gear.setting and not gear.settings.inside,"the settings, with the cursor on the strip")
  key(gear,"z")
  check(gear.settings.inside,"A goes in")
  eq(gear.settings.at,0,"at the first button")
  key(gear,"left")
  eq(gear.settings.at,2,"the row wraps around")
  key(gear,"up")
  eq(gear.settings.at,5,"and so does the column")
  key(gear,"right")
  eq(gear.settings.at,3,"to the other end")
  key(gear,"z",2)
  local menu=gear.settings.list
  eq(menu and table.concat(menu.items," "),"CHANGE QUIT","what can be done with it")
  key(gear,"left")
  eq(gear.settings.at,3,"the menu holds the cursor")
  key(gear,"down")
  key(gear,"z",12)
  check(not gear.settings.list and p.gearSkin==nil,"QUIT leaves it as it was")
  key(gear,"z",2)
  gear.strip,gear.radio.dial={},{}
  key(gear,"z",14)
  check(gear.settings:busy(),"the screens close one after the other")
  check(p.gearSkin==nil,"and the background changes in the dark")
  touch(gear,230,176)
  check(not closed[1],"where nothing can be touched")
  run(gear,30)
  eq(p.gearSkin,3,"the new one")
  check(gear.strip==nil and gear.radio.dial==nil,"and everything is drawn again")
  check(not gear.settings:busy(),"both are open again")
  key(gear,"x")
  check(gear.setting and not gear.settings.inside and not closed[1],"B goes back to the strip")
  key(gear,"x")
  check(closed[1],"and then closes the Pokégear")
end

-- ------- by stylus
do
  local p=Profile.new(97,"Lyra")
  local gear,_,closed=open(p)
  touch(gear,30,176,30)
  check(gear.setting,"the button on the left")
  touch(gear,90,40)
  check(not gear.settings.list,"nothing between the buttons")
  touch(gear,130,110,2)
  eq(gear.settings.at,4,"the lower middle one")
  local menu=gear.settings.list
  touch(gear,menu.x+20,menu.y+12,50)
  eq(p.gearSkin,4,"CHANGE")
  touch(gear,210,40,2)
  menu=gear.settings.list
  check(menu.x+menu.width+16==176,"to the left of a button on the right")
  touch(gear,menu.x+20,menu.y+36,12)
  eq(p.gearSkin,4,"QUIT")
  touch(gear,176,176,30)
  check(not gear.setting,"back to the phone")
  touch(gear,230,176)
  check(closed[1],"and out")
end

-- ------- the corners around a contact stay, but still, under a menu
do
  local before=love
  local drawn=require("tests.gen4.support.screens").love()
  love=setmetatable({graphics=drawn.graphics,image=drawn.image},{__index=before})
  local p=Profile.new(0,"Ethan")
  p.gear,p.gearCard,p.phoneOrder,p.contacts=true,3,{0,1},{["0"]=true,["1"]=true}
  local gear=open(p,true)
  gear:update(0)
  gear:draw()
  local corner
  gear.parts[4]=function(x) corner=x end
  local function places(count)
    local seen={}
    for _=1,count do
      corner=nil
      run(gear)
      gear:draw()
      seen[tostring(corner)]=true
    end
    local list={}
    for at in pairs(seen) do list[#list+1]=at end
    table.sort(list)
    return table.concat(list," ")
  end
  key(gear,"z")
  eq(places(30),"14 16","they beat")
  key(gear,"z")
  check(gear.submenu,"the menu of a contact")
  check(#places(30)==2,"the corners rest")
  key(gear,"x")
  eq(places(30),"14 16","and go on")
  love=before
end
-- ------- every background has all of its pictures
local parts={{"a/1/4/3",{0,6,24,30,36,42,48,54}},{"a/1/4/4",{20}},{"a/1/4/5",{4,10,16,22}},
  {"a/1/4/6",{4,10,16,22,28,34}},{"a/1/4/7",{4,10,16,22,28,34,40}}}
for _,part in ipairs(parts) do
  for _,first in ipairs(part[2]) do
    local kind=Art.member(cart,part[1],first):sub(1,4)
    for skin=1,Settings.count-1 do
      eq(Art.member(cart,part[1],first+skin):sub(1,4),kind,part[1].." "..first.." for background "..skin)
    end
  end
end
return T.finish()
