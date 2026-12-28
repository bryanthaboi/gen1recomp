-- Wild battles that belong to a field script, such as the Sudowoodo on
-- Route 36. The script waits for the battle and then asks how it ended.
-- WildBattle (589) says whether the Pokémon is shiny. RocketTrapBattle (249),
-- for the traps in the Rocket Hideout, is the same without that choice.
local StaticBattle={}

-- BATTLE_OUTCOME_*. A draw (3) reaches the field as a loss, and the scripts
-- treat the two alike. The original has 6 for a foe that fled, but never sets
-- it: every flight is 5.
local outcomes={won=1,lost=2,caught=4,fled=5}
local result=0x4013 -- VAR_BATTLE_RESULT

-- how, from the script, says what is special: scripted for WildBattle, which
-- opens with message 1246 (BATTLE_SPECIAL_LEGENDARY), and shiny.
function StaticBattle.start(game,species,level,done,how)
  game:startBattle(species,level,function(how)
    local outcome=outcomes[how]
    game.player.vars[tostring(result)]=outcome
    -- Coming back to the field runs the entry scripts, before the script that
    -- started the battle goes on. On Route 36 that takes the tree away. A lost
    -- battle never comes back (Task_StartEncounter): the script blacks out.
    if how~="lost" then
      local Script=require("src.core.game4.field.Script")
      for _,kind in ipairs({4,3}) do
        local id=game.events.data.init[kind]
        if id then Script.new(game):execute(id) end
      end
    end
    done(outcome)
  end,nil,nil,how)
end

function StaticBattle.command(s,op,a,b,c)
  if op==589 or op==249 then
    s:flush()
    local how=op==589 and {scripted=true,shiny=c==1} or nil
    s.outcome=coroutine.yield("wild",s:get(a),s:get(b),how)
    s.won=s.outcome~=2
  elseif op==683 then s:set(a,s.outcome or 0)
  else
    -- StaticWildWonOrCaughtCheck. Despite its name, 1 means neither.
    local outcome=b==1 and s:get(result) or s.outcome
    s:set(a,outcome~=1 and outcome~=4)
  end
end

return StaticBattle
