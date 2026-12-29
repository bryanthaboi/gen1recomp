-- The conditions that stay on a Pokémon: sleep, poison, bad poison, burn,
-- freeze and paralysis. The passing ones are in mon.volatile (see Slots.lua).
-- Bad poison is the status "toxic", and mon.volatile.toxic counts its turns.
local Abilities = require("src.core.game4.battle.Abilities")
local Carry = require("src.core.game4.battle.Carry")
local Field = require("src.core.game4.battle.Field")
local Types = require("src.core.game4.battle.Types")
local Wards = require("src.core.game4.battle.Wards")
local Words = require("src.core.game4.battle.Words")
local DSHooks = require("src.mods.DSHooks")
local DSStatus = require("src.mods.DSStatus")
local Ailments = {}

-- The message when a move causes one.
Ailments.text={poison=63,toxic=79,paralyze=120,sleep=47,burn=85,freeze=101}
local outcome = {poison="poisoned",toxic="badly poisoned",paralyze="paralyzed",sleep="asleep",
  burn="burned",freeze="frozen"}
local immune = {poison={3,8},toxic={3,8},burn={10},freeze={15}}
local already={poison=76,toxic=76,paralyze=133,burn=98,sleep=57}
local prevented={poison=650,toxic=650,paralyze=644,burn=686,sleep=329}

function Ailments.poisoned(mon) return mon.status=="poison" or mon.status=="toxic" end

-- Why mon can't get a condition: a message number, or nothing when it can.
-- how is "touch" for what an ability does, which a substitute and Safeguard
-- don't stop, "self" for what a Pokémon does to itself and otherwise nil. The
-- order is that of the cartridge's scripts (subscript_0018, 0022, 0031...).
function Ailments.refusal(mon,kind,user,how,weather)
  if mon.hp==0 then return 796 end
  if Abilities.prevents(mon,kind,user,weather) then return prevented[kind] or 796 end
  if not how and Wards.covers(mon) then return 796 end
  if mon.status and (mon.status==kind or already[kind]==76 and Ailments.poisoned(mon)) then return already[kind] or 796 end
  local noise=kind=="sleep" and Carry.noise(mon)
  if noise then return noise end
  for _,t in ipairs(immune[kind] or {}) do if Types.is(mon,t) then return 27 end end
  if mon.status or DSStatus.of(mon) then return 796 end
  if not how and (Field.state(mon).safeguard or 0)>0 then return 200 end
end

function Ailments.vulnerable(mon,kind,user,how,weather)
  return Ailments.refusal(mon,kind,user,how,weather)==nil
end

function Ailments.afflict(mon,kind,random,user,how,weather)
  if not Ailments.vulnerable(mon,kind,user,how,weather) then return false end
  mon.status = kind
  if kind=="sleep" then
    mon.sleep = random(4)
    Carry.stop(mon)
  end
  if kind=="toxic" then mon.volatile.toxic=0 end
  DSHooks.afflicted(mon,kind,user)
  return true
end

function Ailments.cure(mon)
  mon.status,mon.sleep,mon.volatile.nightmare,mon.volatile.toxic=nil,nil,nil,nil
  DSStatus.cure(mon)
end

-- What the screen shows of it, one from a mod included.
function Ailments.shown(mon) return mon.status or DSStatus.of(mon) end

-- user makes target sick. Returns the message, or nothing when it fails.
-- a.mirror is for Synchronize (see Abilities.echo).
function Ailments.give(a,kind)
  local target=a.target
  if not Ailments.afflict(target,kind,a.random,a.user,nil,a.weather) then return end
  a.mirror={target,a.user}
  return target.name.." is "..outcome[kind]..".",Ailments.text[kind],target
end

-- Moves aimed at several leave out whom they can't do anything to.
local function passed(a,mon)
  if a.move.target==4 or a.move.target==8 then return "Missed!",24,mon end
  return "Failed.",796
end

-- The message for a move that did nothing else and was refused.
function Ailments.refused(a,kind,id)
  local target=a.target
  if id==796 and kind=="sleep" then return passed(a,target) end
  if id==796 then return "Failed.",796 end
  if id==prevented[kind] then return "No effect.",Words.ability(a.opts.cart,id,target),target end
  return "No effect.",id,target
end

-- Why mon can't be confused, in the same way.
function Ailments.steady(mon,user,how)
  if Abilities.prevents(mon,"confusion",user) then return 653 end
  if not how and Wards.covers(mon) then return 796 end
  if (mon.volatile.confused or 0)>0 then return 159 end
  if not how and (Field.state(mon).safeguard or 0)>0 then return 200 end
end

function Ailments.confuse(a,mon)
  mon=mon or a.target
  local id=Ailments.steady(mon,a.user)
  if id==796 then return passed(a,mon) end
  if id==653 then return "No effect.",Words.ability(a.opts.cart,653,mon),mon end
  if id then return id==159 and "Already confused." or "No effect.",id,mon end
  mon.volatile.confused=a.random(4)+1
  return mon.name.." is confused.",156,mon
end

function Ailments.opposite(a,b)
  return (a.gender==0 and b.gender==1) or (a.gender==1 and b.gender==0)
end

return Ailments
