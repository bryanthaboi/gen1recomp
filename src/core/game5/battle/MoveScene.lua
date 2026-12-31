-- A move of the battle and its script: who stands where, which version of
-- the script plays, and the script's sounds.
local Camera=require("src.core.game5.battle.Camera")
local MoveScript=require("src.core.game5.battle.MoveScript")
local Motion=require("src.core.game5.battle.Motion")
local Timing=require("src.core.game5.battle.Timing")
local Scene={}
Scene.__index=Scene
local floor=math.floor
local SEVERAL,GHOST,TACKLE,CURSE=0xff,7,33,174

-- battle_view_core 0x021e0ed8, 0x021e1178, 0x021e11dc and 0x021e2c4c pick
-- the version of a script. A move of two turns has one for each.
local charged={[13]=true,[19]=true,[76]=true,[91]=true,[117]=true,[130]=true,[143]=true,[291]=true,[340]=true,
  [467]=true,[507]=true,[553]=true,[554]=true,[248]=true,[353]=true}
local away={[19]=true,[91]=true,[291]=true,[340]=true,[467]=true,[507]=true}
local weather={sun=1,hail=2,sand=3,rain=4}
local drives={[116]=1,[117]=2,[118]=3,[119]=4}
local terrain={[0]=7,1,1,1,0,7,5,3,1,2,6,5,5,4,0,1}
local fusion={[558]=559,[559]=558}

local function version(b,e,id)
  local source=e.source
  if charged[id] then return e.charge and 0 or 1 end
  if id==CURSE then
    local kind=b.data:personal(source.id,source.form)
    return (kind.kind==GHOST or kind.secondary==GHOST) and 1 or 0
  elseif id==280 then return b.stages[source].broke and 1 or 0
  elseif id==311 then return weather[b.weather] or 0
  elseif id==546 then return drives[source.item] or 0
  elseif fusion[id] then return b.moveBefore==fusion[id] and 1 or 0
  elseif id==290 then return terrain[b.place and b.place.terrain or 0] or 0 end
  return 0
end

-- Slots 0 and 1 of a single battle, and two to a lane in the others.
local function slotOf(b,mon)
  local back,lane=Motion.slotOf(b,mon)
  if back==nil then return end
  if (b.format or 0)==0 then return back and 0 or 1 end
  return 2*lane+(back and 0 or 1)
end

local spread={[4]=true,[5]=true,[6]=true,[8]=true,[10]=true,[11]=true,[12]=true}

-- A script always takes the same course from the same places.
local measured=setmetatable({},{__mode="k"})
local function measure(self,cart,o)
  local all=measured[cart]
  if not all then all={} measured[cart]=all end
  local key={o.move,o.turn,o.attacker,o.defender,o.range,o.format,o.cryLength and self.mons[o.attacker].id or 0}
  for slot=0,7 do key[#key+1]=(o.present[slot] and 1 or 0)+(o.hidden[slot] and 2 or 0) end
  key=table.concat(key,",")
  local m=all[key]
  if not m then
    m={MoveScript.measure(cart,o)}
    all[key]=m
  end
  self.length,self.cues,self.final,self.left=m[1],m[2],m[3],m[4]
end

function Scene.open(b,e)
  if b.p.noScene or e.follow or not (b.cart and b.cart.member) then return end
  local id=Timing.shown(e)
  if id>=b.cart:archive(MoveScript.archive).count then
    if e.kind~="hit" then return end
    id=TACKLE
  end
  local format=b.format or 0
  local mons,present,hidden={},{},{}
  local function add(mon)
    local slot=mon and not (b.fallen and b.fallen[mon]) and slotOf(b,mon)
    if not slot then return end
    mons[slot],present[slot]=mon,true
    if mon~=e.source and b.stages and b.stages[mon] and b.stages[mon].hidden then hidden[slot]=true end
  end
  if b.allies then for _,mon in ipairs(b.allies) do add(mon) end end
  if b.enemies then for _,mon in ipairs(b.enemies) do add(mon) end end
  add(b.hero)
  add(b.foe)
  add(e.source)
  add(e.target)
  local attacker,range=slotOf(b,e.source),e.move.target or 0
  local defender=slotOf(b,e.target) or attacker
  if not attacker then return end
  if range==8 or range==10 or (format==1 or format==2) and spread[range] then defender=SEVERAL end
  if away[id] and not e.charge then hidden[attacker]=true end
  local audio=b.audio
  local o={move=id,turn=version(b,e,id),attacker=attacker,defender=defender,range=range,format=format,
    present=present,hidden=hidden,camera=Camera.action,
    duration=audio and audio.clipLength and function(sound) return audio:clipLength(sound) end,
    cryLength=audio and audio.callLength and function(slot) return audio:callLength(mons[slot].id) end}
  local self=setmetatable({cart=b.cart,options=o,mons=mons,slots={},audio=audio},Scene)
  for slot,mon in pairs(mons) do self.slots[mon]=slot end
  measure(self,b.cart,o)
  return self
end

-- Whirlwind and Roar end with the target off the field.
function Scene:gone(mon)
  local m=self.left[self.slots[mon]]
  return m and m.hidden or false
end

function Scene.live(b)
  local e=b and b.effect
  return e and e.move and e.scene and e.scene:at(b.elapsed) or nil
end

-- The script as it stands at a time in seconds, from 0 to its end.
function Scene:at(time)
  local tick=math.min(self.length,floor(time*60+1e-6))
  if tick<0 then return end
  local live=self.playing
  if not live or live.tick>tick then
    live=MoveScript.new(self.cart,self.options)
    self.playing=live
  end
  while live.tick<tick and live:step() do end
  return not live.done and time*60<self.length and live or nil
end

function Scene:sounds(from,to)
  local audio=self.audio
  if not (audio and audio.script) then return end
  local players=audio:script()
  for _,c in ipairs(self.cues) do
    local t=c.tick/60
    if from+1e-8<t and t<=to+1e-8 then
      if c.kind=="sound" then players:sound(c)
      elseif c.kind=="slide" then players:slide(c)
      else players:cry(self.mons[c.slot].id,c) end
    end
  end
end

-- Reads the next of the script's sounds ahead of time.
function Scene:load()
  local audio=self.audio
  if not (audio and audio.clip) then return end
  self.loaded=self.loaded or 0
  while self.loaded<#self.cues do
    self.loaded=self.loaded+1
    local c=self.cues[self.loaded]
    if c.kind=="sound" and not audio:hasClip(c.id,c.panned) then audio:clip(c.id,c.panned) return end
  end
end

return Scene
