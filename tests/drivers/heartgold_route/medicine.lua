-- Phases: medicine
-- Back from Cianwood with the SecretPotion: Ampharos shines again, Jasmine
-- returns to her Gym and Baoba calls.
local Inventory=require("src.core.game4.Inventory")
local POTION=464

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id then return true end end
    return false
  end
  return {medicine={needs=function()
    assert(var(0x40A5)==1 and flag(0xB9) and Inventory.count(p,POTION)==1,"With the SecretPotion")
  end,run=function()
    walk(226,8,13,"up")
    walk(115,8,5)
    P.lift(225)
    walk(225,7,9)
    P.shot("before")
    -- The rays, the white picture and the room afterwards.
    local world,want=game.world,{{"rays",20},{"faster",75},{"white",136}}
    P.observe=function()
      if want[1] and world.beam and world.beam>=want[1][2] then P.shot(table.remove(want,1)[1]) end
    end
    P.talk("up")
    P.observe=nil
    assert(#want==0 and not world.beam and not game.shade,"The light came on")
    P.shot("after")
    walk(225,8,5)
    P.lift(115)
    walk(77,301,264)
    assert(var(0x40A5)==3 and var(0x4057)==1,"Baoba called")
    walk(226,8,13,"up")
  end,after=function()
    assert(p.map==226 and p.hp==p.maxHp and Inventory.count(p,POTION)==0,"Olivine Center")
    assert(flag(2410) and var(0x40A5)==3 and var(0x410E)==1 and not flag(473),"Jasmine is in her Gym")
  end}}
end
