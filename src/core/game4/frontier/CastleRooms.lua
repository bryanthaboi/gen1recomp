-- What the Battle Castle adds to its rooms (battle_castle_setup.c): the window
-- with the Castle Points, and the round's banner in the arena.
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Dialogue = require("src.core.game4.Dialogue")
local Rooms = {}
local rooms, arena = "a/1/8/3", 12

-- BattleCastle_ShowPointsWindows. It is on the level of the text.
local function windowed(app,room)
  local draw,text=room.draw,Dialogue.new(app.cart)
  function room:draw(g,over)
    return draw(self,g,function(rank,which)
      if over then over(rank,which) end
      if rank~=0 or which~="text" or not self.castlePoints then return end
      local hud=app.game.hud
      hud:window(8,8,80,32)
      hud.regular:draw(text:message(31,0,{app.p.name}),8,8)
      hud.regular:draw(text:message(31,2,{("%4d"):format(self.castlePoints())},true),24,24)
    end)
  end
  room.windowed=true
end
-- points is asked for each frame. nil takes the window away.
function Rooms.points(app,points)
  local room=app.room
  if points and not room.windowed then windowed(app,room) end
  room.castlePoints=points
end

-- BattleCastle_DrawRoundTiles: half a banner and its mirror image, in the
-- round's own color.
function Rooms.banner(room,round)
  if room.id~=arena then return end
  local files=room.params.bg3
  files.plain=files.plain or Art.member(room.cart,rooms,files.screen)
  local sections,r=Binary.sections(files.plain,"RCSN")
  local start=sections.NRCS.dataOffset
  local wide=r.u16(start)/8
  local data,at=files.plain,start+12
  for y=0,2 do
    local line={}
    for x=0,9 do
      local tile=(x<5 and x or 9-x)+math.min(round,7)*0x60+0x10+y*0x20+(x<5 and 0 or 0x400)
      line[x+1]=string.char(tile%256,math.floor(tile/256))
    end
    local from=at+((6+y)*wide+11)*2
    data=data:sub(1,from)..table.concat(line)..data:sub(from+21)
  end
  files.screen=data
end

return Rooms
