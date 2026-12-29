-- Runs field scenes to their end at once and records the poses they leave.
local Scenes=require("src.core.game5.Scenes")
return function(g)
  g.time,g.audio=g.time or 0,g.audio or {effect=function() end}
  g.audio.fanfare=g.audio.fanfare or function() end
  g.audio.fanfarePlaying=g.audio.fanfarePlaying or function() return false end
  g.place=g.place or function(self,at)
    local p=self.player
    p.map,p.x,p.y,p.dir=at.map,at.x,at.y,at.dir
  end
  local walks={}
  Scenes.timed=function() end
  Scenes.field=function(self,name)
    self.field:animate(self.player,name,0)
    assert(self.field:animate(self.player,name,60),"unfinished walk")
    local walk={player=self.field.animation.player}
    for _,actor in ipairs(self.field.animation.list) do walk[actor.id]=actor end
    walks[#walks+1]=walk
  end
  return walks
end
