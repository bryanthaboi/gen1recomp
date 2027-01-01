-- Who a move reaches in a single battle, and which stats a hit can lower.
-- Needs no cartridge.
local T=require("tests.harness").suite("HeartGold battle targets")
local Abilities=require("src.core.game4.battle.Abilities")
local Stats=require("src.core.game4.battle.Stats")
local Turn=require("src.core.game4.battle.Turn")

local function mon(fields)
  local m={hp=10,primary=0,secondary=0,stages={},volatile={},ability=0}
  for key,value in pairs(fields or {}) do m[key]=value end
  return m
end
local function battle(ally,foe) return setmetatable({ally=ally,foe=foe},{__index=Turn}) end

-- ------- an opponent that fell earlier in the turn
local tackle,dance={target=0,effect=0},{target=16,effect=50}
local ally,foe=mon(),mon()
local b=battle(ally,foe)
T.check(b:_target(ally,tackle)==foe,"an attack is aimed at the opponent")
T.check(b:_target(foe,tackle)==ally,"and theirs at the player's Pokémon")
foe.hp=0
T.eq(b:_target(ally,tackle),nil,"nobody is left to attack once it fell")
T.check(b:_target(ally,dance)~=nil,"a move for the user itself still goes ahead")
ally.hp,foe.hp=0,10
T.eq(b:_target(foe,tackle),nil,"the same the other way round")

-- ------- a drop from someone else's attack
for _,row in ipairs({{"CLEAR_BODY","defense"},{"WHITE_SMOKE","speed"},{"HYPER_CUTTER","attack"},{"KEEN_EYE","accuracy"}}) do
  local target=mon({ability=Abilities[row[1]]})
  T.check(not Stats.boost(target,row[2],-1,mon()),row[1].." keeps its stat")
  T.eq(target.stages[row[2]] or 0,0,"at the same stage")
  T.check(Stats.boost(target,row[2],-1,mon({ability=Abilities.MOLD_BREAKER})),row[1].." gives way to Mold Breaker")
  T.eq(target.stages[row[2]],-1,"by one stage")
end
T.finish()
