-- A battle beside another trainer: 562.
-- Reference: pokeheartgold's ScrCmd_MultiBattle and SetupAndStartTrainerBattle.
local Roster=require("src.core.game4.battle.Roster")
return {ops={
  -- The partner, the two trainers against them, and whether the partner's
  -- first Pokémon walks with them. A script asks with 220 how it ended.
  [562]={"MultiBattle","hhhb",run=function(s,partner,one,two,beside)
    s:flush()
    s.won=coroutine.yield("trainer",s:get(one),{trainer=s:get(two),partner=s:get(partner),beside=beside~=0})=="won"
    if not s.won then return end
    s.game.events:resume()
    -- Someone who travels with the player heals the party after a battle.
    if s.game.player.flags["2401"] then Roster.heal(s.cart,s.game.player) end
  end},
}}
