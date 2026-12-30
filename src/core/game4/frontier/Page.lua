-- What the Frontier's own full screens have in common: whole frames, buttons
-- and the stylus, a fade, and pictures cut out of a background or animated.
-- A page has frame(keys), main(g) for the touch screen and upper(g).
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Preferences = require("src.core.game4.Preferences")
local Page = {}
local floor = math.floor
local buttons={z="a",x="b",up="up",down="down",left="left",right="right",escape="start",select="select",l="l",r="r"}

-- Puts a page in front of the field. done gets what it closes with.
function Page.open(class,game,self,done)
  self.game,self.cart,self.p,self.audio,self.done=game,game.cart,game.player,game.audio,done
  self.pressed,self.left,self.time,self.level={},0,0,16
  for name,run in pairs(Page.methods) do if class[name]==nil then class[name]=run end end
  game.pc=setmetatable(self,class)
  return self
end

local methods={}
Page.methods=methods

function methods:close(...)
  if self.game.pc==self then self.game.pc=nil end
  self.done(...)
end

-- BeginNormalPaletteFade in 6 steps of so many frames.
function methods:fade(out,wait) self.fading={out=out,wait=wait,time=0} end
local function fade(self)
  local f=self.fading
  if not f then return end
  f.time=f.time+1
  local step=math.min(6,floor(f.time/f.wait))
  self.level=floor((f.out and step or 6-step)*16/6)
  if step==6 then self.fading=nil end
end

function methods:update(dt)
  self.left=self.left+dt*30
  local frames=math.min(8,floor(self.left+1e-6))
  self.left=math.max(0,self.left-frames)
  for _=1,frames do
    if self.game.pc~=self then return end
    local keys=self.pressed
    self.pressed,self.time={},self.time+1
    self:frame(keys)
    fade(self)
  end
end

function methods:action(key)
  if key=="select" and self.pair and not self.game.dualScreen then self.other=not self.other return end
  self.other=nil
  if buttons[key] then self.pressed[buttons[key]]=true end
end
function methods:pointer(x,y)
  if self.other then self.other=nil return end
  self.pressed.touch={x,y}
end

-- Where the stylus rests on the lower screen, in DS pixels.
function methods:stylus()
  local mouse=require("src.core.ds.Companion").mouse()
  if self.other or not mouse or not mouse.isDown(1) then return end
  local x,y=mouse.getPosition()
  x,y=Preferences.touch(x,y,self.game.dualScreen)
  return x and x/2,y and y/2
end

local function darken(self,g)
  if self.level<=0 then return end
  g.setColor(0,0,0,self.level/16)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

-- Where there is one screen it is the touch screen. SELECT shows the other
-- one for as long as nothing else is pressed, if it says anything (pair).
function methods:draw()
  local g=love.graphics
  g.setColor(1,1,1)
  if self.other then self:upper(g) else self:main(g) end
  darken(self,g)
  if not self.game.dualScreen then return end
  g.push("all")
  self.game:screen(1)
  g.origin()
  g.scale(2)
  g.setColor(1,1,1)
  self:upper(g)
  darken(self,g)
  g.pop()
end

function Page.within(at,x,y,x2,y2) return at and at[1]>=x and at[1]<=x2 and at[2]>=y and at[2]<=y2 end

-- ------- backgrounds

local function word(n) return string.char(n%256,floor(n/256)%256) end
local function long(n) return word(n%65536)..word(floor(n/65536)) end

-- A visible part of a background, with changes. map is the member with the
-- screen, col and row its first tile. patches are {col,row,w,h,palette} or
-- {col,row,w,h,tiles={...}}, counted in tiles of the visible part.
function Page.view(cart,path,tiles,map,palette,col,row,patches,opts)
  local sections,r=Binary.sections(Art.member(cart,path,map),"RCSN")
  local start=sections.NRCS.dataOffset
  local width=r.u16(start)/8
  local out={}
  for y=0,23 do
    for x=0,31 do
      local u,v=col+x,row+y
      local at=v*width+u
      if width>32 then at=(floor(v/32)*(width/32)+floor(u/32))*1024+v%32*32+u%32 end
      out[y*32+x+1]=r.u16(start+12+at*2)
    end
  end
  for _,patch in ipairs(patches or {}) do
    for y=0,patch[4]-1 do
      for x=0,patch[3]-1 do
        local at=(patch[2]+y)*32+patch[1]+x+1
        out[at]=patch.tiles and patch.tiles[y*patch[3]+x+1] or out[at]%4096+patch[5]*4096
      end
    end
  end
  for i=1,#out do out[i]=word(out[i]) end
  local data=table.concat(out)
  return Art.screen(cart,path,tiles,"RCSN\255\254\0\1"..long(36+#data)..word(16)..word(1).."NRCS"
    ..long(20+#data)..word(256)..word(192)..long(0)..long(#data)..data,palette,opts)
end

-- The entries of a screen, as patches take them.
function Page.entries(cart,path,map)
  local sections,r=Binary.sections(Art.member(cart,path,map),"RCSN")
  local start,out=sections.NRCS.dataOffset,{}
  for i=1,r.u32(start+8)/2 do out[i]=r.u16(start+10+i*2) end
  return out
end

-- ------- sprites

-- A set of cells and what they do. draw(seq,frames,x,y,palette) shows a
-- sequence as many frames after its start.
function Page.sprites(cart,path,chars,cells,anims,palette)
  local list,images=Animation.nanr(Art.member(cart,path,anims)).animations,{}
  local set={list=list}
  -- A piece names its first tile in steps of 32, 64 or 128 bytes.
  local sections,r=Binary.sections(Art.member(cart,path,chars),"RGCN")
  local mapping=r.u32(sections.RAHC.dataOffset+8)
  local stride=mapping==0x200010 and 4 or mapping==0x100010 and 2 or 1
  function set.frame(seq,frames)
    local run=list[seq+1]
    local total,first=0,0
    for i,frame in ipairs(run.frames) do
      if i<=(run.loop_start or 0) then first=first+frame.duration end
      total=total+frame.duration
    end
    local at=frames*2
    local loops=run.playback_type==2 or run.playback_type==4
    if at>=total then
      if not loops or total<=first then return run.frames[#run.frames],true end
      at=first+(at-first)%(total-first)
    end
    for _,frame in ipairs(run.frames) do
      if at<frame.duration then return frame end
      at=at-frame.duration
    end
    return run.frames[#run.frames]
  end
  function set.draw(seq,frames,x,y,bank)
    local cell=set.frame(seq,frames).cell_id
    local key=cell.."/"..(bank or "")
    images[key]=images[key] or Art.cell(cart,path,chars,cells,cell,palette,bank,stride)
    images[key](x,y)
  end
  return set
end

return Page
