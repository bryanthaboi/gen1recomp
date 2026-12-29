-- What the Battle Arcade adds to its rooms (battle_arcade_data.c and
-- frontier_script_ui.c): the light that goes down in the hall, the picture of
-- the event on the floor, and both teams with what they hold at the sides.
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Room = require("src.core.game4.frontier.Room")
local Widgets = require("src.core.game4.battle.Widgets")
local Rooms = {}
local rooms, party = "a/1/8/3", "a/0/2/1"
local floor = math.floor

-- ------- the light

-- The palettes of the corridor and the arena, and how many of their colors
-- get dark. The rest are what glows.
local lit={[0]={162,240},{161,144}}
-- What the script darkened is as before after any other screen.
local function wrapped(room)
  if room.arcade then return room.arcade end
  local own={mons={[0]={},{}},items={[0]={},{}}}
  local draw,back=room.draw,room.back
  room.arcade=own
  function room:back()
    Rooms.dim(self,0)
    Rooms.shade(self,0)
    return back(self)
  end
  function room:draw(g,over)
    return draw(self,g,function(rank,which)
      if rank==2 and which=="pictures" then Rooms.draw(self,g,"mons") end
      if rank==1 and which=="text" then Rooms.draw(self,g,"items") end
      if over then over(rank,which) end
    end)
  end
  return own
end

-- BattleArcade_LoadBlendedBgExtPalette: level sixteenths to black.
function Rooms.dim(room,level,which)
  wrapped(room)
  local files=Room.params(room.cart,room.id).bg3
  local row=lit[which or 1]
  if level>0 and files.palette==row[1] then
    local data=Art.member(room.cart,rooms,files.palette)
    local r=Binary.reader(data)
    local start=Binary.sections(data,"RLCN").TTLP.offset+24
    local out={}
    for i=0,row[2]-1 do
      local c=r.u16(start+i*2)
      local red,green,blue=c%32,floor(c/32)%32,floor(c/1024)%32
      red,green,blue=red+floor(-red*level/16),green+floor(-green*level/16),blue+floor(-blue*level/16)
      c=red+green*32+blue*1024
      out[i+1]=string.char(c%256,floor(c/256))
    end
    files.palette=data:sub(1,start)..table.concat(out)..data:sub(start+row[2]*2+1)
    -- The room keeps a picture by the name of its screen.
    files.screen=Art.member(room.cart,rooms,files.screen)..string.char(level)
  end
  room.params.bg3=files
end

-- Action 44: one of the people, or everybody back to normal.
function Rooms.shade(room,level,who)
  wrapped(room)
  if level>0 then
    local person=room:find(who)
    if person then person.dark=level end
    return
  end
  for _,person in pairs(room.objects) do person.dark=nil end
end

-- ------- the event

-- BattleArcade_LoadEventBg
function Rooms.event(room,id)
  if id>=32 then room.layers[2]=false return end
  local r=Binary.reader(room.cart:tableAt(80,0x1207A,192))
  room.params.bg2={char=r.u16(id*6),screen=r.u16(id*6+2),palette=r.u16(id*6+4)}
  room.layers[2]=true
end

-- ------- both teams. Side 0 is the player's.

-- list is a team, or nil to take the pictures away.
local function place(room,kind,side,list,make)
  local own=wrapped(room)
  local r=Binary.reader(room.cart:tableAt(80,side==0 and 0x11FD8 or 0x11FE8,16))
  own[kind][side]={}
  for i,one in ipairs(list or {}) do
    own[kind][side][i]=make(one,{x=r.u16(i*4-4),y=r.u16(i*4-2)})
  end
end
function Rooms.mons(room,side,list)
  place(room,"mons",side,list,function(one,at)
    at.mon,at.on={species=one.species,form=one.form},true
    return at
  end)
end
function Rooms.items(room,side,list)
  place(room,"items",side,list,function(one,at)
    at.x,at.y,at.on=at.x+8,at.y+4,(one.item or 0)>0
    return at
  end)
end
function Rooms.show(room,kind,side,slot,on)
  local one=wrapped(room)[kind][side][slot+1]
  if one then one.on=on end
end

-- Action 25, while nobody is seen: the pictures change sides.
function Rooms.swap(room)
  local own=wrapped(room)
  for _,kind in ipairs({"mons","items"}) do
    for i,one in ipairs(own[kind][0]) do
      local other=own[kind][1][i]
      if other then one.x,one.y,other.x,other.y=other.x,other.y,one.x,one.y end
    end
  end
end

local art=setmetatable({},{__mode="k"})
-- They are part of the hall and move with the view. The Pokémon are in front of
-- the people, the items one level nearer, and the screens' stripes before both.
function Rooms.draw(room,g,kind)
  art[room.cart]=art[room.cart] or {ui=Widgets.new(room.cart),item=Art.cell(room.cart,party,20,19,0,21,0)}
  local pictures=art[room.cart]
  local x,y=room:camera()
  g.setColor(1,1,1)
  for side=0,1 do
    for _,one in ipairs(room.arcade[kind][side]) do
      if one.on then
        if kind=="mons" then pictures.ui:icon(one.mon,one.x-x-16,one.y-y-16,0) else pictures.item(one.x-x,one.y-y) end
      end
    end
  end
end

return Rooms
