-- Wild encounter effects 2/3 and 34 to 36: the waves of a battle on the
-- water, and the moving camera of the legendary Pokémon. Transition has the
-- others. A tick is one field update, 30 a second.
local Art = require("src.core.game4.UiArt")
local Maps = require("src.core.game4.Maps")
local Movement = require("src.core.game4.field.Movement")
local DSPipelines = require("src.mods.DSPipelines")
local Wipes = {}
Wipes.__index = Wipes
local floor, min, max = math.floor, math.min, math.max

-- battle_intro_config.c. The beasts have no effect of their own.
local kinds = {[150]="legend",[249]="lugia",[250]="hooh",[380]="legend",[381]="legend",
  [382]="legend",[383]="legend",[384]="legend"}
function Wipes.kind(species,terrain)
  return kinds[species] or terrain==7 and "wave" or nil
end

-- ------- timing

-- EncounterEffectQuadInterp: starts at speed v and covers delta in length.
local function glide(tick,delta,v,length)
  tick=max(0,min(length,tick))
  return v*tick+(delta-v*length)*tick*tick/(length*length)
end

-- The field sways by lines, like water. How far line y moves to the left.
local waveAt=25
local sway={}
for i=0,191 do sway[i]=floor(3*math.sin(i*3410*math.pi/32768)) end
function Wipes.sway(tick,y)
  return tick>waveAt and sway[((tick-waveAt-1)*4+y)%192] or 0
end

-- How far the two pictures of waves have scrolled: the one behind and how far
-- it swings, then the one in front, which starts later and goes faster.
function Wipes.waves(tick)
  local age=tick-waveAt-1
  if age<0 then return end
  return floor(glide(age,320,8,30)),floor(16*math.sin(age*15*math.pi/180)),
    age>=11 and floor(glide(age-11,320,0,18)) or nil
end

-- sPanKeys: pitch, turn, half the angle of view, and the ticks before it.
local keys = {
  {0xD602,0,0x5C1,4},{0xCF02,0xFF00,0x601,4},{0xE602,0x1000,0x691,4},{0xD602,0xA00,0x711,3},
  {0xE102,0xF000,0x780,3},{0xC602,0,0x751,3},{0xE002,0xF000,0x800,3},{0xD602,0,0x802,3},
  {0xD002,0x1000,0x800,3},{0xD902,0xF500,0x751,3},{0xD002,0xA00,0x4C1,2},{0xE002,0xF000,0x3C1,2},
  {0xD002,0xF000,0x650,1},{0xE002,0xA000,0x241,1},{0xE1A2,0x500,0x500,1},{0xD602,0,0x241,1},
}
local blurAt=16
do
  local at=blurAt
  for _,key in ipairs(keys) do at=at+key[4]+1; key.at=at end
end
-- far is how much nearer the camera comes, blur the parts out of 16 of the
-- new picture and the one before it. All but the waves end in white.
local plans = {
  wave={flash=4,flashes=2,black=waveAt+32},
  legend={flash=5,flashes=1,blur={3,15},fade=keys[#keys].at+1,length=10},
  hooh={flash=5,flashes=1,blur={5,13},fade=blurAt+57,length=60,far=660},
  lugia={flash=5,flashes=1,blur={5,13},fade=blurAt+57,length=60,far=550},
}

-- The camera of a tick. Its place on the map stays that of the field's own.
function Wipes.camera(kind,tick,base)
  local shot={}
  for k,v in pairs(base) do shot[k]=v end
  shot.fov=base.fov or 0x5C1
  shot.reach=2 -- it looks further than the field's
  if kind=="legend" then
    for _,key in ipairs(keys) do
      if tick<key.at then break end
      shot.angle,shot.yaw,shot.fov,shot.inv=key[1],key[2],key[3],1/666.922119
    end
  else
    shot.fov=shot.fov+floor(256*max(0,min(40,tick-blurAt-1))/40)
    shot.inv=1/(1/base.inv+glide(tick-blurAt-48,-plans[kind].far,.5,8))
  end
  return shot
end

-- Task_EncounterEffectFlash: up in three updates and down in three more. The
-- interpolators between them hold.
local flash={0,5,10,16,16,16,11,6,0,0}
function Wipes.brightness(kind,tick)
  local plan=plans[kind]
  local at=tick-plan.flash
  if at>=0 and at<plan.flashes*10 then return flash[at%10+1] end
  return plan.fade and max(0,min(16,floor(16*(tick-plan.fade)/plan.length))) or 0
end

-- The tick from which nothing is left of the field.
function Wipes.over(kind)
  local plan=plans[kind]
  return plan.black or plan.fade+plan.length+2
end

-- ------- the pictures

local function canvas(depth)
  local image=love.graphics.newCanvas(512,384,{dpiscale=1,format=depth})
  if not depth then image:setFilter("nearest","nearest") end
  return image
end

-- The next draw clears the game's canvases. Copy them on the GPU now.
local function snapshot(source)
  local g=love and love.graphics
  if not (source and g and g.newCanvas) then return end
  local image=canvas()
  g.push("all")
  g.reset()
  g.setCanvas(image)
  g.setBlendMode("replace","premultiplied")
  g.draw(source)
  g.pop()
  return image
end

function Wipes.new(game)
  local b=game.battle
  local kind=b and b.foe and Wipes.kind(b.foe.species,b.terrain)
  if not kind then return end
  local hour=os.date("*t").hour
  return setmetatable({game=game,kind=kind,tick=0,image=snapshot(game.canvas),
    lower=game.dualScreen and snapshot(game.bottom) or nil,
    -- Only the effects of ordinary Pokémon come in black at night.
    dark=kind=="wave" and (hour>=20 or hour<4)},Wipes)
end

function Wipes:update(dt)
  self.tick=self.tick+dt*Movement.rate
  if self.tick+1e-6<Wipes.over(self.kind)+3 then return false end
  for _,name in ipairs {"image","lower","live","before","mixed","depth","back","front"} do
    if self[name] then self[name]:release(); self[name]=nil end
  end
  return true
end

local function cover(g,color,opacity)
  g.setColor(color,color,color,opacity)
  g.rectangle("fill",0,0,512,384)
  g.setColor(1,1,1,1)
end

local function drawWaves(self,g,tick)
  self.quad=self.quad or g.newQuad(0,0,512,2,512,384)
  for y=0,191 do
    self.quad:setViewport(0,y*2,512,2)
    g.draw(self.image,self.quad,-2*Wipes.sway(tick,y),y*2)
  end
  local back,swing,front=Wipes.waves(tick)
  if not back then return end
  if not self.back then
    local cart=self.game.cart
    local size={width=256,height=512}
    self.back=Art.screen(cart,"a/1/0/9",164,165,160,size)
    self.front=Art.screen(cart,"a/1/0/9",161,162,160,size)
    self.back:setWrap("repeat","clamp")
    self.view=g.newQuad(0,0,256,192,256,512)
  end
  self.view:setViewport(swing,back,256,192)
  g.draw(self.back,self.view,0,0,0,2)
  if front then
    self.view:setViewport(0,front,256,192)
    g.draw(self.front,self.view,0,0,0,2)
  end
end

-- field_motion_blur.c: the DS captures the picture together with the capture
-- before it, five bits a color, and shows that. The parts make more than a
-- whole, so whatever holds still gets brighter.
local blur = [[
  uniform Image before;
  uniform vec2 parts;
  vec4 effect(vec4 color, Image picture, vec2 uv, vec2 screen) {
    vec3 a = floor(Texel(picture, uv).rgb * 31.0 + 0.5);
    vec3 b = floor(Texel(before, uv).rgb * 31.0 + 0.5);
    return vec4(min(vec3(31.0), floor((a * parts.x + b * parts.y + 8.0) / 16.0)) / 31.0, 1.0);
  }
]]

local function capture(self,g,tick)
  local game,plan=self.game,plans[self.kind]
  local map=game.player.map
  if not self.live then
    self.live,self.before,self.mixed,self.depth=canvas(),canvas(),canvas(),canvas("depth24")
    self.shader=self.shader or g.newShader(blur)
    self.cast=game:cast()
  end
  g.push("all")
  g.reset()
  g.setCanvas {self.live,depthstencil=self.depth}
  g.clear(0,0,0,1,0,1)
  local scene=game.scene
  scene.shot=Wipes.camera(self.kind,tick,Maps.cameras[game.world:camera(map)])
  DSPipelines.draw(game,scene,function()
    scene:draw(map,self.cast[1].x,self.cast[1].z,self.cast,game.time)
  end,function() scene:overlay() end,true)
  scene.shot=nil
  g.reset()
  self.before,self.mixed=self.mixed,self.before
  g.setCanvas(self.mixed)
  g.setBlendMode("replace","premultiplied")
  g.setShader(self.shader)
  self.shader:send("before",self.before)
  -- The first one is a plain copy.
  self.shader:send("parts",tick>blurAt and plan.blur or {16,0})
  g.draw(self.live)
  g.pop()
end

function Wipes:draw()
  if not self.image then return end
  local g=love.graphics
  local tick=floor(self.tick+1e-6)
  local color=self.dark and 0 or 1
  local plan=plans[self.kind]
  g.push("all")
  g.setColor(1,1,1,1)
  if self.game.dualScreen then
    self.game:screen(2)
    if self.lower then g.draw(self.lower) end
    -- The other screen goes at the first flash and stays that way.
    cover(g,color,max(0,min(8,tick-plan.flash+1))/8)
    if plan.black and tick>=plan.black then cover(g,0,1) end
    self.game:screen(1)
  end
  if tick>=Wipes.over(self.kind) then
    cover(g,plan.black and 0 or 1,1)
  else
    if self.kind=="wave" then drawWaves(self,g,tick)
    elseif tick<blurAt then g.draw(self.image)
    else
      -- Every tick leaves its trace, even one that no frame showed.
      for at=max(self.seen or blurAt-1,tick-4)+1,tick do capture(self,g,at) end
      self.seen=tick
      g.draw(self.mixed)
    end
    cover(g,color,Wipes.brightness(self.kind,tick)/16)
  end
  g.pop()
end

return Wipes
