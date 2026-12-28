-- Pokémon as they walk through the events: the eight pictures of a follower
-- on the cells of a/1/4/9, with the shadow and the ring below them
-- (pokeathlon_course_mon_gfx.c, PokeathlonCourseMonObject).
--
--   local pika=Mons.new(ui,mon,team)     mon as in Teams, team 1 to 4
--   pika:pose(state,dir)                 see Mons.states; dir 0 up 1 down 2 left 3 right
--   pika:step()                          once every frame
--   pika:draw(x,y,opts)                  x,y is where it stands
local Actors=require("src.core.game4.Actors")
local Nitro=require("src.core.game4.Nitro")
local Animation=require("src.import.gen5.Animation")
local Cells=require("src.import.gen5.Cells")
local Art=require("src.core.game4.UiArt")
local floor=math.floor
local Mons={}
Mons.__index=Mons

-- The first sequence of each state; the direction is added.
-- turn and spin go round by themselves.
Mons.states={walk=0,run=4,dash=8,stand=12,jump=16,turn=20,spin=21,knocked=22,land=26}

-- The follower's number after Bulbasaur's.
function Mons.offset(mon) return Actors.follower(mon.species,mon.form,mon.gender)-Actors.follower(1) end

-- Whether it has the large pictures of 64 by 64.
function Mons.large(cart,mon) return cart:member("a/1/4/1",Mons.offset(mon)):byte(2)~=0 end

local function sheet(cart,mon)
  cart.pokeathlonMons=cart.pokeathlonMons or {}
  local key=Mons.offset(mon)*2+(mon.shiny and 1 or 0)
  local found=cart.pokeathlonMons[key]
  if found then return found end
  local large=Mons.large(cart,mon)
  local set=Nitro.textures(cart:member("a/0/8/1",297+Mons.offset(mon)))
  -- The pictures lie one after another, in another order than their names.
  local first=math.huge
  for i=0,7 do
    local tex=set.textureByIndex[i]
    if tex then first=math.min(first,tex.offset) end
  end
  local size=large and 64 or 32
  found={large=large,size=size,images={},moves=assert(Animation.nanr(Art.member(cart,"a/1/4/9",large and 3 or 0))),
    cells=Cells.parse(Art.member(cart,"a/1/4/9",large and 4 or 1)).cells}
  local palette=set.paletteByIndex[mon.shiny and 1 or 0] or set.paletteByIndex[0]
  local top
  for i=0,7 do
    local rgba=Nitro.pixels(set,{offset=first+i*size*size/2,width=size,height=size,format=3,clear=true},palette)
    if i==0 then
      for y=0,size-1 do
        for x=1,size do if rgba:byte((y*size+x)*4)~=0 then top=y;break end end
        if top then break end
      end
    end
    found.images[i]=rgba
  end
  found.top=top or 0
  cart.pokeathlonMons[key]=found
  return found
end

local function picture(art,i)
  if type(art.images[i])=="string" then
    local data=love.image.newImageData(art.size,art.size,"rgba8",art.images[i])
    art.images[i]=love.graphics.newImage(data)
    art.images[i]:setFilter("nearest","nearest");data:release()
  end
  return art.images[i]
end

function Mons.new(ui,mon,team)
  local art=sheet(ui.cart,mon)
  local size=mon.file and mon.file.size or 1
  return setmetatable({ui=ui,mon=mon,team=team,art=art,half=art.size/2,top=art.top,
    -- How far its feet are above the lower edge of its picture.
    lift=2+size,seq=1,tick=0,buried=mon.species==50 or mon.species==51},Mons)
end

function Mons:pose(state,dir,restart)
  local seq=Mons.states[state]+(state~="turn" and state~="spin" and dir or 0)
  if restart or seq~=self.seq then self.seq,self.tick=seq,0 end
end
function Mons:step(speed) self.tick=self.tick+(speed or 1) end
function Mons:over()
  local kind=self.art.moves.animations[self.seq+1].playback_type
  return kind~=2 and kind~=4 and self.tick*2>=Animation.duration(self.art.moves,self.seq)
end

-- The middle of what can be seen of it, when it stands on y.
function Mons:middle(y) return y+self.lift-self.half*2+self.top+(self.half*2-self.top)/2 end

-- opts: scale or sx and sy, alpha, shadow=false, ring=true for the circle in
-- its team's colour, height above the ground, centre to grow from its middle.
function Mons:draw(x,y,opts)
  opts=opts or {}
  local shared=self.ui:hud()
  if opts.shadow~=false and not self.buried then shared.shadow:draw(self.art.large and 1 or 0,0,x,y) end
  if opts.ring then shared.ring:draw(self.team-1,self.ui.tick,x,y) end
  if opts.hidden then return end
  local pose=Animation.frame(self.art.moves,self.seq,floor(self.tick*2))
  local cell=self.art.cells[pose.cell_id+1].oams[1]
  local size=self.art.size
  local image=picture(self.art,floor(cell.tile_index*8/(size*size/64)))
  local sx,sy=opts.sx or opts.scale or 1,opts.sy or opts.scale or 1
  local g=love.graphics
  -- The cells count from the upper left corner of the picture. That is also
  -- the point it grows from, so a jump leans a little to the right.
  -- opts.centre keeps its middle in place instead.
  local c=opts.centre and self.half or 0
  local left=x-self.half+c*(1-sx)+(pose.translate_x+cell.draw_x)*sx
  local up=y+self.lift-size-(opts.height or 0)+c*(1-sy)+(pose.translate_y+cell.draw_y)*sy
  if opts.alpha then g.setColor(1,1,1,opts.alpha) end
  g.draw(image,left,up,0,sx,sy)
  if opts.alpha then g.setColor(1,1,1) end
end

return Mons
