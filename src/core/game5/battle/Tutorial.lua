-- Juniper's lower LCD selections. Time is relative to each prompt so
-- the hand, button press and audio stay together at any battle speed.
local Tutorial={
  tutorialFight={{0,"commands",128,58},{86,"moves",64,34},duration=174},
  tutorialBag={{110,"commands",40,140},{212,"pockets",192,18},
    {308,"balls",64,14},{402,"details",108,138},duration=528},
}

function Tutorial.step(track,tick)
  for i=#track,1,-1 do
    local entry=track[i]
    if tick>=entry[1] then
      local nextStep=track[i+1]
      local left=(nextStep and nextStep[1] or track.duration)-tick
      return entry[2],entry[3],entry[4],tick-entry[1],left
    end
  end
end

return Tutorial
