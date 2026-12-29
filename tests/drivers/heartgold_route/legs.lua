-- The parts of the route in the order the story takes them. A leg is the file
-- <name>.lua beside this one. It returns function(game,P,opts) with a table
-- of phases, {needs,run,after} each, and names them in its first lines:
--   -- Phases: olivine lighthouse       in order, letters and digits only
--   -- SoulSilver: tidalbell lugia   replaces Phases for this edition
--   -- Aside: refused                   can be played, but not on the way
-- Legs not written yet are listed too and skipped until their file is there,
-- so writing one takes no change here. from names the phase whose save a leg
-- starts from, where that isn't the leg before it, and aside a leg that
-- nothing follows. scripts/heartgold-orb/route.sh reads both by line: keep
-- one leg to a line and the quotes as they are.
local Legs={
  {"start"},
  {"azalea"},
  {"goldenrod",from="goldenrod"},
  {"field",from="homeward",aside=true},
  -- Stage 1
  {"olivine",from="homeward"},
  {"cianwood"},
  {"medicine"},
  {"jasmine"},
  -- Stage 2
  {"mahogany"},
  {"lake"},
  {"hideout"},
  {"pryce"},
  -- Stage 3
  {"takeover"},
  {"warehouse"},
  {"director"},
  -- Stage 4
  {"icepath"},
  {"clair"},
  {"den"},
  -- Stage 5
  {"kimono"},
  {"hooh"},
  -- Stage 6
  {"tohjo"},
  {"victory"},
  {"league"},
  {"credits"},
  -- Stage 7
  {"ship"},
  {"surge"},
  {"sabrina"},
  {"erika"},
  {"janine"},
  {"power"},
  {"snorlax"},
  -- Stage 8
  {"pewter"},
  {"blaine"},
  {"blue"},
  {"oak"},
  {"lugia",aside=true},
  -- Stage 9
  {"silver"},
  {"red"},
  {"cliffs",aside=true},
  {"mewtwo",aside=true},
  {"gifts",aside=true},
  {"halls",from="embedded",aside=true},
  {"events",from="embedded",aside=true},
  -- Side features, from any finished adventure
  {"safari",from="embedded",aside=true},
  {"contest",from="embedded",aside=true},
  {"corner",from="embedded",aside=true},
  {"stores",from="embedded",aside=true},
  {"town",from="embedded",aside=true},
  {"dome",from="embedded",aside=true},
  {"alph",from="embedded",aside=true},
  {"tutors",from="embedded",aside=true},
  {"mail",from="embedded",aside=true},
  {"seals",from="embedded",aside=true},
}

local folder="tests.drivers.heartgold_route."
-- What the leg's file returns, or nil if there is none yet.
function Legs.load(name)
  local ok,leg=pcall(require,folder..name)
  if ok then return leg end
  if not tostring(leg):find("module '"..folder..name.."' not found",1,true) then error(leg,0) end
end

-- A phase by name. Legs may add to P, so the ones before it are set up too.
function Legs.find(phase,...)
  for _,row in ipairs(Legs) do
    local leg=Legs.load(row[1])
    local found=leg and leg(...)[phase]
    if found then return found end
  end
end

return Legs
