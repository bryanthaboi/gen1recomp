-- The S.S. Aqua, and how much of the map is shown: 723 and 804.
local dirs={[0]="up","down","left","right"}
return {ops={
  -- The port that is left (0 Olivine, 1 Vermilion), then who faces where after it.
  [723]={"ShipVoyage","bbhhh",run=function(s,port,dir,map,x,z)
    s:flush()
    local dest={map=map,x=x,z=z,dir=dirs[dir]}
    s.object=nil
    coroutine.yield("task",require("src.core.game4.ShipVoyage").start(s.game,port,dest))
  end},
  -- Which part of the world the map shows: 0 Johto, 1 with the Indigo Plateau
  -- and 2 with Kanto. Friends on the phone don't chat about places beyond it either.
  [804]={"SetMapUnlock","b",run=function(s,level) s.p.mapUnlock=level end},
}}
