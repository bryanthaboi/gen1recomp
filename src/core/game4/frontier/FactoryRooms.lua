-- What moves in the Battle Factory's two rooms: the belt behind the counter
-- (BattleFactory_BgScrollTask) and the lamps of the arena.
local Art = require("src.core.game4.UiArt")
local Room = require("src.core.game4.frontier.Room")
local Rooms = {}
local rooms, arena = "a/1/8/3", 4

-- The belt is behind everything else and doesn't move with the view.
local function belted(room)
  local update,draw,back=room.update,room.draw,room.back
  local files,picture=room.params.bg2,nil
  room.turned=0
  function room:update()
    if self.turning then self.turned=self.turned>=255 and 0 or self.turned+1 end
    return update(self)
  end
  function room:back()
    self.turned=0
    return back(self)
  end
  function room:draw(g,over)
    self.layers[2]=false
    return draw(self,g,function(rank,which)
      if rank==3 and which=="text" then
        picture=picture or Art.screen(self.cart,rooms,files.char,files.screen,files.palette,{width=512,height=512})
        g.draw(picture,0,-self.turned)
      end
      if over then over(rank,which) end
    end)
  end
end

function Rooms.belt(room,on)
  if not room.params.bg2 then return end
  if on and not room.turned then belted(room) end
  room.turning=on
end

-- BgTilemapRectChangePalette on the wall with the lamps. The palettes for it
-- differ only in the colors 1 to 4, and nothing else in the room has those.
function Rooms.lamps(room,colors)
  if room.id~=arena then return end
  local files=Room.params(room.cart,arena).bg3
  if colors>0 then
    local palette=Art.member(room.cart,rooms,files.palette)
    local own,other=0x28+2,0x28+2+colors*512
    files.palette=palette:sub(1,own)..palette:sub(other+1,other+8)..palette:sub(own+9)
    -- The room keeps a picture by the name of its screen.
    files.screen=Art.member(room.cart,rooms,files.screen)..string.char(colors)
  end
  room.params.bg3=files
end

return Rooms
