-- Fresh in-memory theater visit with player-supplied records.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Black Musical skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
require("tests.gen5._images")
love.audio=nil
require("src.core.GameVersion").set("black")
local file=assert(io.open(path,"rb"))
local Cart=require("src.import.gen5.Cart")
local cart=Cart.open(file:read("*a"))
file:close()
local Records=require("src.core.game5.activities.MusicalRecords")
local Musical=require("src.core.game5.activities.Musical")
local Outfit=require("src.core.game5.activities.Outfit")
local Story=require("src.core.game5.Story")
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p=game.player
local egg=game.battle:mon(501,1)
egg.egg=true
p.party={egg}
T.eq(Musical.available(cart,p),false,"egg-only party")
T.eq(Musical.available(cart,{party={}}),false,"empty party")
T.eq(Musical.eligible(cart,{id=-1}),nil,"malformed party member")
T.eq(Musical.eligible(cart,{id=495,form=25}),nil,"invalid form")
p.party[2]=game.battle:mon(495,21)
p.party[3]=game.battle:mon(506,19)
T.eq(Musical.available(cart,p),true,"mixed party")
local outfit=assert(Outfit.new(cart,p.party[2]))
T.check(Outfit.equip(outfit,28) and Outfit.equip(outfit,63),"two hands")
T.eq(#outfit.hands,2,"two Appeals")
T.check(Outfit.place(outfit,28,15) and outfit.placed[15]==28 and not outfit.placed[14]
  and not outfit.used[63] and #outfit.hands==1,"a Prop moves to another marker and frees it")
T.check(not Outfit.place(outfit,28,9) and outfit.placed[15]==28,"a hand Prop does not fit the head")
T.eq(Outfit.remove(outfit,28),15,"a Prop returns to the case")
T.check(Outfit.equip(outfit,28) and Outfit.equip(outfit,63),"both hands again")
T.check(not Outfit.equip(outfit,28) and not Outfit.equip(outfit,999),"duplicate and unknown Prop")
T.eq(outfit.count,2,"invalid Props do not change the outfit")
outfit=assert(Outfit.new(cart,p.party[3]))
T.check(not Outfit.equip(outfit,63),"no hand position")
T.check(Outfit.equip(outfit,8) and #outfit.hands==0,"glasses fit without granting an Appeal")
T.check(Musical.eligible(cart,{id=201,form=1}),"extra sprite block")
T.check(Musical.eligible(cart,{id=555,form=1}),"temporary form uses ordinary sprite")

local missing="Missing or damaged Musical data. Please re-import Black."
local function rejected(bad)
  local ok,err=Musical.available(bad,p)
  T.eq(ok,nil,"unavailable data is not an ineligible party")
  T.eq(err,missing,"request a fresh import")
end
rejected(Cart.new(function() return nil end))
local function corrupt(name,member,change)
  return {archive=function(_,key)
    local original=cart:archive(key)
    if key~=name then return original end
    return {count=original.count,member=function(index)
      local bytes=original.member(index)
      if member==index then return change(bytes) end
      return bytes
    end}
  end}
end
rejected(corrupt("a/0/5/2",506*20+8,function(s) return s:sub(1,-2) end))
rejected(corrupt("a/0/5/2",495*20+8,function(s)
  return s:sub(1,-17)..string.rep(string.char(255),4)..s:sub(-12)
end))
rejected(corrupt("a/0/4/5",101,function(s)
  local pos=12*28+6
  return s:sub(1,pos).."\0\0"..s:sub(pos+3)
end))

-- Real Game5 prompts, including refusing every compatible Prop.
p.stage,p.starter,p.name=5,495,"Test"
p.map,p.x,p.y,p.dir="zone:62",391,437,"left"
p.vars[0x4089]=1
game:scene("field")
local function press(key)
  game:keypressed(key)
  game:keyreleased(key)
  game:update(1/60)
end
local result
local track=game.track
game:event(function(g) result=Musical.dress(g,3) end)
T.check(game.mode=="services" and game.service.outfit,"dressing room")
T.eq(game.track,1108,"dress music")
T.eq(#game.service.outfit.props,15,"starting Props")
local Dressing=require("src.core.game5.activities.Dressing")
local function settle(mode)
  for _=1,2000 do
    if not game.service or game.service.mode==mode and game.service.keyTurn==0 and not game.service.spin then return end
    game:update(1/60)
  end
  error("the Dress Up screen never reached "..mode)
end
local function close()
  settle("ring")
  press("x")
  settle("check")
  press("z")
  settle("done")
end
close()
T.eq(result,0,"undecorated result")
T.eq(game.track,track,"restore music")

-- Zone 62 invitation → zone 77 member 154 entry 11. Cancel the first
-- choice, then choose the second eligible member (third party slot).
T.check(Story.step(game),"theater invitation")
local attempts,placed,praised=0,false,false
for _=1,6000 do
  if not game.script then break end
  assert(not game.scriptError,game.scriptError)
  if game.mode=="services" then
    if game.service.outfit then
      local s=game.service
      T.eq(s.mon,p.party[3],"chosen performer")
      settle("ring")
      local function at(id)
        for _,slot in ipairs(s.slots) do if slot.item.id==id then return slot.angle end end
      end
      for _=1,20 do
        local angle=at(8)
        if angle and math.min(angle,65536-angle)<2600 then break end
        press("right")
        settle("ring")
      end
      press("z")
      T.eq(s.held and s.held.id,8,"the front Prop is picked up")
      press("z")
      placed=s.outfit.used[8] and s.outfit.count==1
      settle("ring")
      press("x")
      settle("check")
      press("right")
      press("up")
      press("z")
      settle("done")
      local kept=Records.state(p).outfit
      T.check(#kept==1 and kept[1].id==8 and kept[1].angle==0x155 and Records.valid(Records.state(p)),
        "the outfit and its angle are saved")
    else
      attempts=attempts+1
      press("z")
      T.eq(game.service.menu,1,"the menu of an egg")
      press("z")
      T.check(game.service.screen==require("src.core.game5.menu.Summary"),"an egg can't enter")
      press("x")
      if attempts==1 then press("x")
      else press("down") press("z") press("z") end
    end
  elseif game.mode=="confirm" then press("z")
  elseif game.mode=="dialogue" then
    if table.concat(game.page," "):find("fantastic job",1,true) then praised=true end
    press("z")
  else game:update(1/60) end
end
T.check(not game.script and not game.service and game.mode=="field","return to field")
T.eq(attempts,2,"cancel returns to story and prompts again")
T.check(placed and praised,"decorated branch")
T.eq(p.map,"zone:77","lobby arrival")
T.eq(p.inventory[578],1,"single Prop Case from script")
T.eq(p.vars[0x4089],2,"lesson completed by the script")
T.check(p.party[1]==egg and p.party[3].id==506,"party unchanged")
T.finish("Black Musical")
