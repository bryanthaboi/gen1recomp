-- ARM9 0x0202f498 and overlay 10 +0x16cc0 decide which event Pokémon a
-- scene accepts. The keys are species ids.
local Binary=require("src.import.gen5.Binary")
local DSHooks=require("src.mods.DSHooks")
local Scenes=require("src.core.game5.Scenes")
local Giveaways={}

local wanted={
  [251]={metLocation=30010},
  [243]={metLocation=30012,shiny=true},
  [244]={metLocation=30012,shiny=true},
  [245]={metLocation=30012,shiny=true},
  [492]={},
  [647]={move=548},
  [648]={move=547},
  [649]={},
}
-- Overlay 10 +0x1d3a8 holds one key for each ticket.
local tickets={[0]="capsule","liberty"}

function Giveaways.matches(mon,species,strict)
  local want=wanted[species]
  if not want or not mon or mon.egg or mon.id~=species or mon.fateful~=true then return false end
  if want.metLocation and mon.metLocation~=want.metLocation then return false end
  if want.metLocation and (mon.shiny==true)~=(want.shiny==true) then return false end
  if strict and want.move then
    for _,move in ipairs(mon.moves) do if move.id==want.move then return false end end
  end
  return true
end

function Giveaways.find(p,species,strict)
  for slot,mon in ipairs(p.party) do
    if Giveaways.matches(mon,species,strict) then return slot,mon end
  end
end

function Giveaways.ticket(p,name)
  local s=p.services
  return s~=nil and s.tickets~=nil and s.tickets[name]==true
end

function Giveaways.admit(p,name)
  assert(name=="liberty" or name=="capsule","unknown ticket")
  p.services=p.services or {visited={},claimed={},care={},objects={}}
  p.services.tickets=p.services.tickets or {}
  p.services.tickets[name]=true
end

function Giveaways.valid(held)
  if type(held)~="table" then return false end
  for name,value in pairs(held) do
    if name~="liberty" and name~="capsule" or value~=true then return false end
  end
  return true
end

-- ARM9 0x0209e904 numbers the balls after 16 apart from their items.
local function caughtIn(item)
  if item>=1 and item<=16 then return item end
  if item>=492 and item<=499 then return item-475 end
  return item==576 and 25 or nil
end

function Giveaways.install(C)
  C[0x220]=function(s)
    local species,strict=s:value(),s:value()~=0
    local slot,result=s:word(),s:word()
    local index=Giveaways.find(s.g.player,species,strict)
    if index then s:write(slot,index-1) end
    s:write(result,index and 1 or 0)
  end
  -- ARM9 0x0202f640 moves a relocated Pokémon to the next event location,
  -- so its scene never repeats.
  C[0x228]=function(s)
    local species,slot=s:value(),s:value()
    local mon=s.g.player.party[slot+1]
    if species>=243 and species<=251 and Giveaways.matches(mon,species) then
      mon.metLocation=mon.metLocation+1
    end
  end
  C[0x229]=function(s)
    local name,result=tickets[s:value()],s:word()
    s:write(result,name and Giveaways.ticket(s.g.player,name) and 1 or 0)
  end
  -- Overlay 21 +0x4a624 keeps the front picture up until a button press.
  C[0x227]=function(s)
    local id,form,gender,shiny=s:value(),s:value(),s:value(),s:value()
    local g,before=s.g,s.g.mode
    g.portrait={id=id,form=form>0 and form or nil,gender=gender,shiny=shiny==1}
    g.mode="portrait"
    coroutine.yield()
    g.portrait,g.mode=nil,before
  end
  -- Overlay 21 +0x27000: the song has to play to its end.
  C[0xa0]=function(s)
    for _=1,60*45 do
      if not s.g.audio:musicPlaying() then return end
      Scenes.timed(s.g,"wipe",1/60)
    end
  end
  -- Item field 15 is the byte at 13. Its value is 4 for a Poké Ball.
  C[0xbd]=function(s)
    local item,dest=s:value(),s:word()
    s:write(dest,Binary.reader(s.g.cart:member("a/0/2/4",item)).u8(13))
  end
  -- Overlay 10 +0x6a70: gender, shininess and the ball are chosen too.
  C[0x10e]=function(s)
    local dest,id,form,level=s:word(),s:value(),s:value(),s:value()
    s:value() -- ability slot, 2 leaves it to chance
    local gender,shiny,item,ball=s:value(),s:value(),s:value(),s:value()
    local p,data=s.g.player,s.g.battle.data
    if #p.party>=6 then return s:write(dest,0) end
    local given=DSHooks.gift(s.g,{species=id,level=level})
    if given.species~=id then form=0 end
    local mon=data:mon(given.species,given.level,nil,form~=0 and form or nil)
    local ratio=data:personal(mon.id,mon.form).genderRatio or 0
    if gender<2 and ratio<254 then mon.gender=gender end
    if shiny<2 then mon.shiny=shiny==1 or nil end
    if item>0 then mon.item=item end
    mon.ball=caughtIn(ball)
    mon.nickname=given.nickname
    s:write(dest,require("src.core.game5.Storage").receive(p,mon) and 1 or 0)
  end
end

return Giveaways
