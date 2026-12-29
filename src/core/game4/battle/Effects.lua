-- What a move does besides plain damage, looked up by the effect number in
-- its record. Each file in effects/ returns a table by number. An entry may
-- have these functions. All get the attack `a`:
--   before(a)        the move was used; before Protect and the accuracy roll
--   accuracy(a,n)    returns the chance to hit in percent, 0 for a sure hit
--   power(a,n)       returns the power
--   fails(a)         whether it can only fail; asked once Protect is out of the way
--   missed(a)        what to say instead of a miss, as status does. a.unseen is
--                    set then, for moves that use the same function for both
--   miss(a)          the attack missed or was blocked, or can't touch the target
--   reaches(a)       it didn't miss, though it may still do nothing to the target
--   hit(a)           damage was dealt (a.damage); healing, recoil, coins
--   own(a)           the extra effect on the user. A move with a chance in its
--                    record only gets here when it comes up
--   after(a)         the same for the effect on a target still standing
--   landed(a)        damage was dealt to a target still standing, whatever the
--                    chance in the record
--   status(a)        the whole move, for moves of category 2
-- before and status can return a message, which ends the move: English words,
-- the message number, who it is about and a value. accuracy and power return
-- false and then the same to fail. status must return one. hit, own and after
-- can return one too, and the move goes on. a.say(words,id,mon,value) adds one
-- when there are several; miss only has that.
-- Instead of a number a message can be {id=,names=,of=}: names go into the
-- text, and `of` is whose side picks the wording, or the pair {by,on}.
--   hits(a)          how many times a multi-hit move strikes. Each hit has its
--                    own critical and damage roll, power, hit, own and after
--   damage(a)        a fixed amount instead of the usual calculation
-- and these values:
--   aims             every hit after the first can miss
--   critical         more critical hits
--   asleep, thaws    can be used asleep; thaws the user
--   selfKO           the user faints (with before)
--   chain            keeps the count that makes Protect fail
--   silent           no "super effective" line
--   quiet            doesn't say how often it hit
--   spares           leaves the target 1 HP
--   lifts            goes through Protect
--   cuts             keeps the count of Fury Cutter
--   change           {stat,stages} for moves that only change a stat
--   condition        what a status move causes
--   full             no random part in the damage
--   later            moves that have this effect but don't do it yet. They
--                    are plain attacks, or say that nothing happened.
-- The table for a message can also have lines, several of them, and
--   instead   they take the place of "used"
--   again     then the move is used, as if it began now
--   calls     the number of a move the user goes on with
-- What lasts from one turn to the next is in Carry.lua, and who holds what in
-- Holding.lua.
-- a has user, target, move, random, weather, opts, battle (nil outside one),
-- effect (the entry), say, lines (what was said) and comesUp (rolls the chance
-- in the record once more). Once it hits also special, attack, defense, power,
-- multiple, critical, damage (of this hit), strike (which hit it is) and dealt
-- (the damage of each). line={words,id,mon} set in hit is said like what hit
-- returns.
local Effects = {}
local entries = {}

for _,name in ipairs({"Secondary","Drain","Critical","MultiHit","Stages","Status","Weather",
    "Screens","Hazards","Charge","LockIn","Variable","Counter","KnockOut","Items","Protect",
    "Switch","Misc"}) do
  for number,entry in pairs(require("src.core.game4.battle.effects."..name)) do
    assert(not entries[number],"Two move effects have the number "..tostring(number))
    entries[number]=entry
  end
end

function Effects.of(move)
  local entry=move and entries[move.effect]
  if entry and not (entry.later and entry.later[move.id]) then return entry end
end

return Effects
