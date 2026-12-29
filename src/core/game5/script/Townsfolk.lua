-- Commands that serve one or two residents each.
local Clock=require("src.core.game5.Clock")
local Scenes=require("src.core.game5.Scenes")
local Townsfolk={}

-- Overlay 21 +0x519d0 lists the zones whose fishing tables count.
local waders={255,317,321,324,370,423}

local function season(g)
  return g.season or g.player.season or (Clock.date(g.player).month-1)%4+1
end

function Townsfolk.catches(g)
  local out,known={},{}
  for _,id in ipairs(waders) do
    local zone=g.field:zone(g.field:mapName(id))
    for method=6,7 do
      local _,species=g.battle.data:wildSpecies(zone.encounter,method,season(g))
      for mon in pairs(species) do
        if not known[mon] then known[mon],out[#out+1]=true,mon end
      end
    end
  end
  table.sort(out)
  return out
end

function Townsfolk.install(C)
  C[0x231]=function(s)
    local list=Townsfolk.catches(s.g)
    s:write(s:word(),list[math.random(#list)])
  end
  C[0x11a]=function(s)
    local year,month,day=s:word(),s:word(),s:word()
    local mon=s.g.player.party[s:value()+1]
    local met=mon and mon.metOn or {0,0,0}
    s:write(year,met[1])
    s:write(month,met[2])
    s:write(day,met[3])
  end
  -- The party that won each Gym Badge.
  C[0x11f]=function(s)
    local badge,dest=s:value()+1,s:word()
    local team=s.g.player.badgeTeams and s.g.player.badgeTeams[badge] or {}
    for i,id in ipairs(team) do s.slots[i-1]=s.g.battle:name(id) end
    s:write(dest,#team)
  end
  C[0x11d]=function(s)
    local mon=assert(s.g.player.party[s:value()+1],"missing party member")
    s.g.player.favorite={id=mon.id,form=mon.form,gender=mon.gender,egg=mon.egg}
  end
  -- Decor and Feeling Checks arrive over Wi-Fi or infrared, so the save
  -- never holds any.
  C[0x209]=function(s)
    s:value() s:value() s:value()
    s:write(s:word(),0)
  end
  C[0x20a]=function(s)
    local mode=s:value()
    s:value() s:value()
    local dest=s:word()
    assert(mode==0,"no Decor to choose")
    s:write(dest,0)
  end
  C[0x20b]=function(s) s:value() s:value() end
  C[0x1d6]=function(s) s:write(s:word(),0) end
  C[0x1d7]=function() error("no Feeling Check results") end
  C[0x22]=function(s) s:write(s:word(),0) end
  C[0x31]=C[0x32]
  C[0x79]=function(s)
    local id,index,dest=s:value(),s:value(),s:word()
    local actor=s.zone.actors[id]
    if index<=2 and actor then s:write(dest,actor.params[index+1]) end
  end
  C[0xe6]=function(s)
    local page,dest=s:value(),s:word()
    local pages=s.g.player.unlockedPages
    s:write(dest,pages and pages[page] and 1 or 0)
  end
  -- Using the Relocator needs its Wi-Fi service.
  C[0xe8]=function(s)
    s:value()
    s:write(s:word(),0)
  end
  -- Professor Juniper's laboratory, overlay 65 +0x19c.
  local function door(s,close)
    Scenes.field(s.g,{script=s.r,commands={},door={x=777,y=740,close=close}})
    s.g.audio:effect(close and 1670 or 1669)
  end
  C[0x24e]=function() end
  C[0x24f]=function(s) door(s,false) end
  C[0x250]=function(s) door(s,true) end
  -- Movement flag 0x20 lets an actor walk through the player.
  C[0x241]=function(s) s:value() end
  C[0x1b2]=C[0x1ad]
  C[0x1b7]=function(s) s.fade="whiteReveal" end
  C[0x1b8]=function(s) s.fade="whiteCover" end
end

return Townsfolk
