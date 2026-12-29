-- Trainers side by side at the start of a double battle: where they stand,
-- and the Pokémon of a side coming out together. The timeline of each one is
-- made by Animation. Here they become parts of one that has all their sounds.
local Animation = require("src.core.game4.battle.Animation")
local Opening = {}
local max = math.max

-- gBattlerPokepicPositions: the centers of the trainers on each side. One
-- alone stands at 64,112 or 192,50.
local places = {{{40,112},{80,120}},{{216,50},{176,42}}}
function Opening.place(side,slot) return places[side][slot][1],places[side][slot][2] end

-- TrainerClassToBackpicID, for the classes that have a picture of their own.
local backs = {[0]=0,1,[23]=2,[123]=3,[90]=4,5,6,7,8,[125]=9,10,[127]=12,13}
function Opening.back(class) return backs[class] or 0 end

-- list has the first and the second place. Without a partner beside the
-- player both opposing Balls share one signal: the second one opens 12 ticks
-- later. The player throws both at once, but the second Pokémon waits for as
-- long before it is out of its Ball.
function Opening.send(b,list)
  if not b.animated or not list[2] then return Animation.send(b,list[1]) end
  local ally=b:isAlly(list[1])
  local together=ally and not b.partner
  local whole={kind="send",mon=list[1],parts={},sounds={},clouds={},length=0}
  for slot,mon in ipairs(list) do
    if not ally then b.leadSent=nil end -- each trainer walks off
    Animation.send(b,mon,together and slot==2 and "late" or nil)
    local part=b.anim
    part.delay=slot==2 and not b.partner and not ally and 12 or 0
    part.slot=slot
    -- Each trainer throws from where they stand, not from the middle.
    if part.behind and ally and b.partner then
      local x,y=Opening.place(1,slot)
      part.handX,part.handY=x-64,y-112
      part.fromX,part.fromY=part.fromX+part.handX,part.fromY+part.handY
    end
    for _,sound in ipairs(part.sounds) do
      sound.at=sound.at+part.delay
      whole.sounds[#whole.sounds+1]=sound
    end
    whole.length=max(whole.length,part.length+part.delay)
    whole.parts[slot]=part
  end
  whole.behind=whole.parts[1].behind
  whole.frame,whole.waitText=whole.parts[1].frame,whole.parts[1].waitText
  if not whole.waitText then b.timer=max(b.timer or 0,whole.length/30) end
  b.anim=whole
end

-- Those of list go back into their Balls at the same time.
function Opening.recall(b,list)
  if not b.animated or not list[2] then return Animation.recall(b,list[1]) end
  local whole={kind="recall",mon=list[1],parts={},sounds={},clouds={},length=0}
  for i,mon in ipairs(list) do
    Animation.recall(b,mon)
    local part=b.anim
    part.delay=0
    for _,sound in ipairs(part.sounds) do whole.sounds[#whole.sounds+1]=sound end
    whole.length,whole.frame=max(whole.length,part.length),part.frame
    whole.parts[i]=part
  end
  b.anim=whole
end

-- What the one timeline shows of a Pokémon, for functions that look at
-- battle.anim. Draws with it in place.
function Opening.with(b,part,draw)
  local whole=b.anim
  part.frame=whole.frame-part.delay
  b.anim=part
  draw(part)
  b.anim=whole
end

function Opening.part(b,mon)
  for _,part in ipairs(b.anim and b.anim.parts or {}) do
    if part.mon==mon then return part end
  end
end

return Opening
