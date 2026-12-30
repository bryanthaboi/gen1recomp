-- src/gts/gts_avatars.c
local Art = require("src.core.game4.UiArt")
local Graphics = require("src.import.gen5.Graphics")
local Room = {}
local people = "a/0/8/4"

-- asm/gts_data.s:305
Room.places={{128,54},{96,55},{160,55},{64,70},{192,70},{48,102},{208,102}}

local function female(self) return self.player.sprite==97 and 7 or 0 end

function Room:steps(anim) return self.kit:length("room",female(self)+anim) end

-- src/gts/gts_avatars.c:99
function Room:enter()
  local room=self.room
  room.y,room.anim,room.since=-20,0,self.tick
  repeat
    room.y=math.min(160,room.y+5)
    self:wait(2)
  until room.y==160
  room.anim,room.since=1,self.tick
  self:wait(self:steps(1))
  room.anim,room.since=2,self.tick
  repeat
    room.y=math.max(138,room.y-2)
    self:wait(2)
  until room.y==138
  room.anim=3
  self:effect("login")
end

-- src/gts/gts_avatars.c:137
function Room:walkOut()
  local room=self.room
  room.anim,room.since=5,self.tick
  self:effect("logoff")
  repeat
    room.y=math.min(160,room.y+2)
    self:wait(2)
  until room.y==160
  room.anim,room.since=6,self.tick
  self:wait(self:steps(6))
  room.anim=0
  self:effect("leave")
  repeat
    room.y=room.y-5
    self:wait(2)
  until room.y<-20
end

local function portrait(self,index)
  self.faces=self.faces or {}
  if self.faces[index] then return self.faces[index] end
  local sheet=Graphics.ncgr(Art.member(self.cart,people,12))
  local colors=self.kit:palette(11,people)
  local data=love.image.newImageData(32,32)
  for y=0,31 do
    for x=0,31 do
      local tile=index*48+math.floor(y/8)*4+math.floor(x/8)
      local ink=sheet:getPixel(tile,x%8,y%8)
      local color=ink>0 and colors[index*16+ink]
      if color then data:setPixel(x,y,color[1],color[2],color[3],1) end
    end
  end
  local image=love.graphics.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  self.faces[index]=image
  return image
end

function Room:visitor(x,y,tick)
  self.kit:sprite("room",female(self)+self.room.anim,x,y,{tick=tick})
end

function Room:people()
  for i,trainer in ipairs(self.room.people) do
    local at=self.places[i]
    love.graphics.draw(portrait(self,trainer.gender==1 and 8 or 0),at[1]-16,at[2]-24)
  end
end

function Room:lobby(marked)
  local kit,room=self.kit,self.room
  self:backdrop("room")
  self:people()
  if marked then kit:sprite("room",43,self.places[marked][1],self.places[marked][2]-8,{tick=self.tick/2}) end
  self:visitor(128,room.y-8,(self.tick-(room.since or 0))/2)
end

return Room
