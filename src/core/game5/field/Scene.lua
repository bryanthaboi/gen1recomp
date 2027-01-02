-- Unova's native model blocks use the same Nitro geometry as Johto. The
-- world grid, prop archive, object transforms and actor frames differ.
local Binary = require("src.import.gen5.Binary")
local Computer = require("src.core.game5.field.Computer")
local Nitro = require("src.core.game4.Nitro")
local Model = require("src.core.game4.title.Model")
local Effects = require("src.core.game5.field.Effects")
local Forest = require("src.core.game5.field.Forest")
local Elevation = require("src.core.game5.field.Elevation")
local RailCamera = require("src.core.game5.field.RailCamera")
local Wheel = require("src.core.game5.field.Wheel")
local Trains=require("src.core.game5.script.Trains")
local Fishing=require("src.core.game5.field.Fishing")
local Phenomena=require("src.core.game5.field.Phenomena")
local SubwayTrain=require("src.core.game5.field.SubwayTrain")
local Harbor=require("src.core.game5.field.Harbor")
local StoneView = require("src.core.game5.field.StoneView")
local VoidFill = require("src.core.ds.VoidFill")
local Tilt = require("src.core.ds.Tilt")
local Winter = require("src.core.game5.field.Winter")
local RelicCastle = require("src.core.game5.field.RelicCastle")
local TowerView = require("src.core.game5.field.TowerView")
local GateBoard = require("src.core.game5.field.GateBoard")
local Trace = require("src.core.game5.field.Trace")
local Dive = require("src.core.game5.field.Dive")
local LeagueFloor = require("src.core.game5.field.LeagueFloor")
local Ride = require("src.core.game5.field.Ride")
local Nurse = require("src.core.game5.field.Nurse")
local Curtains = require("src.core.game5.field.Curtains")
local Light = require("src.core.game5.field.Light")
local WeatherView = require("src.core.game5.field.WeatherView")
local DSSprites = require("src.mods.DSSprites")
local Scene = {}
Scene.__index = Scene
local g = love.graphics
local floor = math.floor
-- Silhouettes: how dark, and how many units deep a person has to be hidden.
local dim, margin = 0.5, 6
-- No land lies below -144, and the trees of block 104 are 56 units tall.
local sunken = 202

local shader = [[
  uniform highp vec3 offset;
  uniform highp vec2 turn;
  uniform highp vec2 rightAxis;
  uniform highp vec3 camera;
  uniform bool actor;
  uniform bool mirror;
  uniform highp float size;
  uniform highp float raise;
  uniform highp vec2 scroll;
  uniform bool shadow;
  uniform highp vec3 own;
  uniform highp float nearer;
  uniform highp float coverage;
  uniform highp vec3 light;
  uniform bool lit;
  uniform highp vec3 tone;
  uniform highp vec4 lampColor[4];
  uniform highp vec4 lampDir[4];
  uniform highp vec3 diffuse;
  uniform highp vec3 ambient;
  uniform highp vec3 emission;
  uniform highp vec3 fogColor;
  uniform highp vec2 fogRange;
  uniform highp float lamp;
  varying highp vec2 view;
  varying highp float reach;
  varying highp float haze;
  varying highp vec3 shine;
  #ifdef VERTEX
  #if __VERSION__ >= 300
  layout(location = 4)
  #endif
  attribute vec4 VertexNormal;
  // The geometry engine adds its lights in 32 levels per channel.
  vec3 relight() {
    if (actor) return tone;
    if (!lit || VertexNormal.w < 0.5) return vec3(-1.0);
    vec3 n = VertexNormal.xyz;
    n = vec3(dot(n.xz, turn), n.y*length(turn), dot(n.xz, vec2(-turn.y,turn.x)))/length(turn);
    vec3 sum = emission;
    for (int i=0; i<4; i++) {
      float d = max(0.0, -dot(n, lampDir[i].xyz));
      sum += lampColor[i].w*lampColor[i].rgb*(diffuse*d+ambient)/32.0;
    }
    sum = min(floor(sum+0.001), 31.0);
    return 2.0*sum+min(sum, 1.0);
  }
  vec4 position(mat4 transform_projection, vec4 p) {
    vec3 w = offset;
    shine = relight();
    if (!actor) {
      w += vec3(dot(p.xz, turn), p.y*length(turn), dot(p.xz, vec2(-turn.y,turn.x)));
    }
    w.xz = vec2(dot(w.xz,rightAxis),dot(w.xz,vec2(-rightAxis.y,rightAxis.x)));
    float d = dot(w.yz, camera.xy);
    float q = 1.0 - d * camera.z;
    vec2 screen = vec2(w.x, w.z*camera.x - w.y*camera.y);
    reach = q/camera.z;
    haze = (1.0 - dot(w.yz, own.xy) * own.z)/own.z;
    // Keep sprites facing the viewer while testing each scanline against
    // the space above their feet. Grass and walls can hide their lower half.
    if (actor) {
      screen += vec2(mirror ? -p.x : p.x, p.y)*size;
      screen.y -= raise;
      if (!shadow) d -= p.y*size*camera.x/max(0.1,camera.y);
    }
    d += nearer;
    view = vec2(screen.x, screen.y/camera.x);
    vec4 clip = transform_projection * vec4(screen, 0.0, q);
    clip.z = q-32.0*camera.z;
    if (actor || nearer > 0.0) clip.z = q-32.0*camera.z*q/max(0.0001,1.0-d*camera.z);
    return clip;
  }
  #endif
  #ifdef PIXEL
]] .. VoidFill.dissolve .. [[
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 pixel) {
    if (dissolve != 0.0 && dissolved(gl_FragCoord.xy)) discard;
    if (shadow) {
      vec2 xy = (uv - vec2(0.5, 0.91)) * vec2(4.0, 12.0);
      if (dot(xy,xy)>1.0) discard;
      return vec4(0.10, 0.06, 0.17, 0.30);
    }
    vec4 c = Texel(tex, uv+scroll)*tint;
    if (c.a < 0.01) discard;
    // A translucent texture's solid texels still fill the depth buffer.
    if (coverage > 0.0 && (c.a > 0.99) != (coverage < 1.5)) discard;
    if (shine.r < 0.0) c.rgb *= light;
    else {
      vec3 t = floor(c.rgb*31.0+0.5);
      t = floor(((2.0*t+min(t,1.0)+1.0)*(floor(shine+0.5)+1.0)-1.0)/64.0);
      c.rgb = (4.0*t+floor(t/16.0))/255.0;
    }
    // a/0/6/0 record 0 sets a near plane of 1 and a far plane of 1024.
    // Overlay 21 0x021a01d8 fills the fog table in steps of four.
    if (fogRange.y > 0.0) {
      highp float depth = 32767.0*1024.0/1023.0*(1.0-1.0/max(1.0,haze));
      float entry = clamp((depth-fogRange.x)/fogRange.y-1.0, 0.0, 31.0);
      c.rgb = mix(c.rgb, fogColor, entry*4.0/128.0);
    }
    if (lamp > 0.0 && length(view) > lamp) c.rgb = vec3(0.0);
    return c;
  }
  #endif
]]
local format = {
  {"VertexPosition","float",3}, {"VertexTexCoord","float",2}, {"VertexColor","byte",4},
  {"VertexNormal","float",4},
}

local function wrap(flags)
  if flags%2==0 then return "clamp" end
  return floor(flags/4)%2==1 and "mirroredrepeat" or "repeat"
end

local function image(set,tex,palette,flags,ramp)
  local key = tex.offset.."/"..palette.."/"..flags
  if not set.images[key] then
    local data = love.image.newImageData(tex.width,tex.height,"rgba8",
      DSSprites.recolorRgba(Nitro.pixels(set,tex,palette),ramp))
    local img = g.newImage(data)
    data:release()
    img:setFilter("nearest","nearest")
    img:setWrap(wrap(flags),wrap(floor(flags/2)))
    set.images[key] = img
  end
  return set.images[key]
end

-- Maps bake most indoor lighting into vertex colors. Outdoor meshes have
-- normals instead, which the lights of the area shade.
local function level(c) return {floor(c[1]*31+0.5),floor(c[2]*31+0.5),floor(c[3]*31+0.5)} end
local function meshes(bytes,set,room,anim,color,pattern)
  local parts = {}
  local function add(mat,tex,palette,vertices)
    if #vertices==0 then return end
    local lit
    for _,v in ipairs(vertices) do
      if v[10] and v[13]~=0 then
        lit,v[13]=true,1
        v[6],v[7],v[8] = 1,1,1
      else v[10],v[11],v[12],v[13]=0,0,0,0 end
    end
    local joint = anim and anim.count and (mat.node~=0 or anim.count==1)
    -- Only the animated planes of prop 140 are smoke. Its last material
    -- is a static backdrop and must keep normal depth testing.
    local alphaTrack = color and color.tracks[mat.material] and mat.material
    local mesh = g.newMesh(format,vertices,"triangles",(joint or mat.environment) and "dynamic" or "static")
    if tex then mesh:setTexture(image(set,tex,palette,mat.wrap)) end
    parts[#parts+1] = {
      mesh=mesh, lit=lit, alpha=mat.alpha, diffuse=level(mat.diffuse),ambient=level(mat.ambient),
      emission=level(mat.emission),lamps=mat.lights,
      material=mat.material,wrap=pattern and mat.wrap,palette=pattern and mat.palette,
      environment=mat.environment and vertices, effect=mat.effect,
      cull=mat.faces==2 and "back" or mat.faces==1 and "front" or "none",
      blended=alphaTrack or mat.alpha<1 or tex and (tex.format==1 or tex.format==6),
      mixed=not alphaTrack and mat.alpha==1 and tex and (tex.format==1 or tex.format==6),
      alphaTrack=alphaTrack, smoke=room=="smoke" and alphaTrack,
      joint=joint, uv=anim and not anim.count and anim.tracks[mat.material] and mat.material,
    }
  end
  if room==505 or room==633 then
    -- These two single-root maps include untextured wall caps. The
    -- disturbed room's floor has a two-unit vertical translation.
    Nitro.model(bytes,set,add,{normals=true,untextured=true,material=Model.shade})
  else
    local model = Model.new(bytes,set)
    if anim then parts.anim, parts.model, parts.color = anim, anim.count and model,color end
    for _,part in ipairs(model:skin()) do
      add(part,set.textures[part.texture],set.palettes[part.palette],part.vertices)
    end
  end
  return parts
end

local function animate(parts,tick,clip)
  local anim,model = clip or parts.anim,parts.model
  local frame = clip and math.min(tick,anim.frames-1) or tick%anim.frames
  if parts.frame==frame and parts.clip==clip then return end
  parts.frame,parts.clip = frame,clip
  if model then
    for i=0,model.count-1 do
      model:pose(i,anim:sample(frame,i,model.nodes[i].bind))
    end
    local posed = model:skin()
    for i,part in ipairs(parts) do
      if part.joint then part.mesh:setVertices(posed[i].vertices) end
      if part.alphaTrack then
        part.alpha=parts.color:sample(frame,part.alphaTrack).alpha
      end
    end
  else
    for _,part in ipairs(parts) do
      if part.uv then
        local m = anim:sample(frame,part.uv)
        part.scroll = {m.offsetU,m.offsetV}
      end
    end
  end
end

-- Each room mechanism owns its playback state. Pattern-only clips
-- select an image without modifying the model's joints or UVs.
local function playClip(parts,clip,frame)
  for _,track in ipairs(clip.tracks) do
    if track.type=="BCA0" then
      animate(parts,frame,track.anim)
    elseif track.type=="BTP0" or track.type=="BTA0" then
      -- Prop 103 plays a texture transform alongside its joint animation.
      -- Sampling that transform by node index would overwrite the pose.
      local set=parts.set
      for _,part in ipairs(parts) do
        if track.anim.tracks[part.material] then
          local sample=track.anim:sample(frame,part.material)
          if track.type=="BTA0" then
            part.scroll={sample.offsetU,sample.offsetV}
          else
            local tex=set.textures[sample.texture]
            local pal=set.palettes[sample.palette or part.palette]
            part.mesh:setTexture(image(set,tex,pal,part.wrap))
          end
        end
      end
    end
  end
end
local function mechanism(field,p,parts,time)
  local frame,index=require("src.core.game5.field.LeagueProps").frame(field,p,parts.prop,nil,time)
  if parts.lastClip==index and parts.lastFrame==frame then return end
  playClip(parts,parts.clips[index],frame)
  parts.lastClip,parts.lastFrame=index,frame
end

-- In the AB archive the first half of the directory points to model
-- definitions and their animations. The second half points to the BMDs.
local function propBank(cart,indoor,id)
  local r = Binary.reader(cart:member(indoor and "a/2/3/0" or "a/2/2/9",id))
  local set = Nitro.textures(cart:member(indoor and "a/1/7/7" or "a/1/7/6",id))
  local count = r.u16(2)/2
  assert(r.sub(0,2)=="AB" and count%1==0, "Invalid Black building archive")
  local entries = {}
  for i=0,count-1 do
    local at = r.u32(4+i*4)
    entries[r.u16(at)] = {
      address=r.u32(4+(count+i)*4), door=r.u16(at+4), clips=at+16,
      dx=r.s16(at+6), dy=r.s16(at+8), dz=r.s16(at+10),
    }
  end
  return function(index)
    local entry = assert(entries[index],"Unknown Black building")
    if not entry.parts then
      local at = entry.address
      local clips=Effects.clips(r,entry.clips,index,indoor) or Wheel.clips(r,entry.clips,index,indoor)
      if indoor and (id>=51 and id<=53 or id==21 and index==134) and not clips then
        clips=require("src.core.game5.field.LeagueProps").clips(r,entry.clips,index,indoor)
      end
      -- The first byte tells how a prop moves: 1 repeats its clip all the time.
      if not clips and (r.u8(entry.clips)==1 or indoor and Nurse.props[index]) then
        clips=require("src.core.game5.field.LeagueProps").first(r,entry.clips)
      end
      entry.doorClips=clips and clips.door
      entry.scripted=clips and clips.scripted
      entry.screens=clips and clips.screens
      local tag=indoor and index==140 and "smoke" or nil
      entry.parts = meshes(r.sub(at,r.u32(at+8)),set,tag,clips and clips.motion,clips and clips.color,
        clips and clips.pattern)
      if clips and clips.clip then
        entry.parts.reel,entry.parts.set=clips.clip,set
      end
      if clips and clips.leagueClips then
        entry.parts.prop,entry.parts.clips,entry.parts.set=index,clips.leagueClips,set
        entry.scripted=nil
      end
    end
    return entry
  end
end

function Scene.new(field)
  local quad = g.newMesh({
    {-16,-29,0,0}, {16,-29,1,0}, {16,3,1,1}, {-16,3,0,1},
  },"fan","static")
  return setmetatable({field=field, cart=field.cart, shader=g.newShader(shader),
    blocks={}, textures={}, banks={}, sprites={},effects={},quad=quad},Scene)
end

function Scene:block(index,zone,p)
  -- Outdoor areas have four texture sets per building bank. Indoor
  -- areas follow the last seasonal group and have one set per bank.
  local indoor = zone.indoor
  local area = zone.area+(indoor and 0 or self.season-1)
  local key = area.."/"..index
  if zone.id==418 then key=key.."/"..tostring(Trains.parked(p,117)) end
  if self.blocks[key] then return self.blocks[key] end
  local source = self.field:block(index)
  if not source then return {} end
  local r = source.r
  if not self.textures[area] then
    local bank = indoor and area-self.field.indoorBase or floor((zone.area-2)/4)
    self.textures[area] = Nitro.textures(self.cart:member("a/0/1/4",area))
    self.banks[area] = propBank(self.cart,indoor,bank)
  end
  local model = r.sub(r.u32(4), r.u32(8)-r.u32(4))
  local block = {{parts=meshes(model,self.textures[area],index), x=0,y=index==633 and 2 or 0,z=0, angle=0}}
  -- The building descriptor stores the
  -- model number high byte first and a north-positive local Z axis. Door
  -- offsets, by contrast, are stored in field units with Z positive south.
  local prop = self.banks[area]
  local at = source.props
  for i=1,r.u32(at) do
    local q = at+4+(i-1)*16
    local id = r.u8(q+14)*256+r.u8(q+15)
    if zone.id==418 then id=Trains.parked(p,id) end
    local def = id and prop(id)
    local x,y,z = r.s32(q)/4096,r.s32(q+4)/4096,-r.s32(q+8)/4096
    local angle = r.u16(q+12)*math.pi/32768
    if def then
      block[#block+1] = {parts=def.parts,machine=indoor and id==Nurse.machine and prop(Nurse.ball).parts,
        x=x,y=y,z=z,angle=angle,smoke=indoor and id==140,scripted=def.scripted,
        screens=def.screens}
    end
    if def and def.door~=65535 then
      local door=prop(def.door)
      block[#block+1] = {parts=door.parts,door=door.doorClips,
        x=x+def.dx,y=y+def.dy,z=z+def.dz,angle=angle}
    end
  end
  self.blocks[key] = block
  return block
end

local direction = {up=0, down=3, left=6, right=9}
local mirrored = {up=0, down=2, left=4, right=4}
function Scene:sprite(id,dir,frame,absolute)
  if not self.sprites[id] then self.sprites[id] = Nitro.textures(self.cart:member("a/0/4/9",id)) end
  local set = self.sprites[id]
  local flip = #set.textureByIndex==6
  -- The web is a single sequence. Its facing is unrelated to the
  -- selected texture, and the script supplies an absolute tear frame.
  if (id==145 or id==124) and absolute==nil then absolute=0 end
  -- These two sheets use slots 7..11 for the reveal. Directional
  -- idle slots are diagonal markers. Keep the scripted frames intact.
  if (id==196 or id==197) and absolute==nil then absolute=7 end
  local index = absolute or (flip and mirrored or direction)[dir]+frame
  local tex = set.textureByIndex[index] or set.textureByIndex[0]
  -- The field's sprite renderer enables index-zero transparency globally.
  tex.clear = true
  return image(set,tex,set.paletteByIndex[0],0,DSSprites.sheetRamp(id)),flip and dir=="right"
end

function Scene:picture(art)
  self.pictures=self.pictures or {}
  local key=art.width.."/"..art.height.."/"..(art.feet or art.height)
  if not self.pictures[key] then
    local x,top=art.width/2,1-(art.feet or art.height)
    self.pictures[key]=g.newMesh({{-x,top,0,0},{x,top,1,0},{x,top+art.height,1,1},{-x,top+art.height,0,1}},"fan","static")
  end
  return self.pictures[key]
end

function Scene:solid(npc)
  local shape=self.field.solids[npc.model]
  if not shape or npc.look or npc.picture then return end
  self.solids=self.solids or {}
  local id=npc.texture
  if self.solids[id]==nil then
    local bytes=self.cart:member("a/0/4/9",id)
    local set=Nitro.textures(bytes)
    local model=Model.new(bytes,set)
    local flat=false
    for i=0,model.count-1 do flat=flat or model.nodes[i].billboard end
    self.solids[id]=not flat and meshes(bytes,set)
  end
  return self.solids[id],shape
end

function Scene:effect(id,frame)
  if not self.effects[id] then
    self.effects[id]=Nitro.textures(self.cart:member("a/0/7/5",id))
  end
  local set=self.effects[id]
  return image(set,set.textureByIndex[frame],set.paletteByIndex[0],0)
end

-- Both Nuvema models use the same white window texture. During daylight
-- it is tinted separately from the wall material (RGB5 10,12,13).
function Scene.tint(window,alpha)
  if window then g.setColor(10/31,12/31,13/31,alpha)
  else g.setColor(1,1,1,alpha) end
end

-- An older import has no curtain models. Draw a
-- pleated barrier over the exact floor cells closed by the field script.
local function curtain()
  local vertices={}
  for i=0,28 do
    local t=i%2
    local x=i*4-8
    for _,h in ipairs({0,28}) do
      vertices[#vertices+1]={x,h,t*2,0,0,0.42+t*0.36,0.08+t*0.06,0.14+t*0.09,1}
    end
  end
  return g.newMesh(format,vertices,"strip","static")
end

function Scene:emote(person,x,y,scale)
  local image=self:effect(person.emote.id,0)
  local w,h=image:getDimensions()
  g.draw(image,x,y-(person.emote.height+1.5)*scale,0,16*scale/w,16*scale/h,w/2,h*29/32)
end

function Scene:overlay(p,time)
  if self.field.scent then require("src.core.game5.field.Moves").draw(self.field,time) end
  if self.field.cutin then require("src.core.game5.field.Cutin").draw(self.field,time) end
  if self.field.departure then require("src.core.game5.field.RelicExit").draw(self.field,time) end
  if self.field.street and not self.field.hideActors then
    require("src.core.game5.field.StreetCrowd").bubbles(self.field,p)
  end
end

-- pass is "actors" to draw people over the depth of the map alone, or "none".
function Scene:draw(p,time,ox,oy,stepDuration,motion)
  local pass,painted=self.pass,self.pass~="actors"
  local season = p.season or self.season or (os.date("*t").month-1)%4+1
  local zone = self.field:zone(p.map)
  if not zone then return end
  -- Limit GPU assets to the current zone and the blocks at its edges.
  if season~=self.season or self.map~=p.map then
    self.season,self.map = season,p.map
    self.blocks,self.textures,self.banks,self.sprites = {},{},{},{}
    self.liftMeshes,self.iceMeshes,self.stoneMeshes=nil,nil,nil
    self.coasterMeshes,self.cannonMeshes,self.dragonMeshes=nil,nil,nil
    self.leagueStatueMeshes=nil
  end
  local shader = self.shader
  local pose = self.field:pose(p)
  local player = pose and not (type(pose.name)=="table" and pose.time>=pose.duration) and pose.player or p
  local playerX,playerY = player.x+ox,player.y+oy
  -- A scripted walk keeps the player's own position until it ends.
  local elevation=player~=p and Forest.height(self.field,p,player.x,player.y,p.upper)
    or Forest.cameraHeight(self.field,p,motion)
  local cannons=zone.id==108 and require("src.core.game5.field.CannonView")
  local coaster=zone.id==63 and require("src.core.game5.field.CoasterView")
  local ice=zone.id==114 and require("src.core.game5.field.IceGym")
  local dragon=zone.id==121 and require("src.core.game5.field.DragonView")
  local stones=StoneView.uses(p)
  local roof=zone.id==342
  local winter=Winter.uses(p)
  local tower=TowerView.uses(p)
  local sand=self.field.sand or RelicCastle.uses(p)
  local chamber=LeagueFloor.uses(p)
  local statue=zone.id==137 and require("src.core.game5.field.LeagueStatueView")
  local heroLift=statue and statue.heroLift(self.field,time) or 0
  local ride=cannons or coaster
  if ride then
    playerX,playerY,elevation,heroLift=ride.frame(self.field,p,playerX,playerY,time)
  elseif ice then
    if motion then playerX,playerY,elevation=ice.position(self.field,p,motion)
    else elevation=ice.height(self.field,playerX,playerY) end
  elseif stones then
    elevation=StoneView.height(self.field,p,playerX,playerY)
  elseif roof then
    elevation=Effects.roof(self.field,p,playerX,playerY)
  elseif winter then
    elevation=Winter.focus(self.field,p,playerX,playerY)
  elseif tower then
    elevation=TowerView.cameraHeight(self.field,p,motion)
  elseif chamber then
    elevation=LeagueFloor.height(p,playerY)
  elseif sand then
    local tx,ty,h=RelicCastle.position(self.field)
    if tx then playerX,playerY=tx,ty end
    elevation=RelicCastle.height(self.field,p,playerX,playerY)
    -- Keep the camera on the surface as the player sinks or drops
    -- into the room below. Only the sprite follows the fall.
    if h then heroLift=h-elevation end
  end
  if self.field.fall then
    playerX,playerY,elevation=require("src.core.game5.field.Moves").position(self.field.fall,time)
  end
  heroLift=heroLift+Dive.lift(self.field,time)
  local x,y,scale,s,c,inv,ground = self.field:camera(p,playerX,playerY)
  local wheel=p.map=="zone:64" and self.field.wheelScene
  local lifts=(zone.id==97 or zone.id==98) and require("src.core.game5.field.Lifts")
  local cam
  if lifts then
    elevation=self.field.liftMotion and lifts.level(self.field,p,time)
      or lifts.ground(self.field,p,playerX,playerY)
  elseif wheel then
    x,y,scale,s,c,inv,elevation=Wheel.camera(wheel,time)
    ground=nil
  elseif RailCamera.uses(p) then
    cam=RailCamera.frame(self.field,p,motion,player,time)
    if not cam then return end
    x,y,scale,s,c,inv,ground=cam.x,cam.z,cam.k,cam.s,cam.c,cam.inv,cam.ground
    elevation=cam.y*16
  end
  local tilted=ground~=nil
  local own=ground and ground.own or {s,c,inv}
  local rx,rz=cam and cam.rx or 1,cam and cam.rz or 0
  local close,raised=self.field.gateCamera,0
  if close and close.axis and close.map==p.map then
    rx,rz,raised=close:axis()
    elevation=elevation+raised
  end
  local behind=0
  if cam or wheel or coaster or close or self.field.cannonFlight or self.field.liftMotion or self.field.fall then
    Trace.reset(self.field)
  else
    behind=Trace.offset(self.field,p,playerX,playerY,elevation,time)
    elevation,raised=elevation+behind,raised+behind
  end
  self.view={x=(cam and cam.x or x+0.5)*16,y=elevation,z=(cam and cam.z or y+0.5)*16,
    sin=s,cos=c,inv=inv,rx=rx,rz=rz,scale=2*scale}
  g.push("all")
  g.translate(128,96)
  g.scale(scale,scale)
  g.setDepthMode("lequal",true)
  g.setShader(shader)
  shader:send("camera",{s,c,inv})
  shader:send("rightAxis",{rx,rz})
  local roofed=cam~=nil or p.map=="zone:155" or zone.id==97 or zone.id==108 or TowerView.roofed(p)
  -- Silhouettes need the depth of the map alone, so people wait for them.
  local waiting=(roofed or tilted and not wheel) and not pass and {}
  shader:send("own",own)
  shader:send("nearer",0)
  shader:send("actor",false)
  shader:send("shadow",false)
  shader:send("coverage",0)
  local weather=WeatherView.shader(self.field,p.map)
  local plain={1,1,1}
  local lamps=weather and weather.lamps or Light.current(self.field,p,season,time)
  local dirs={}
  for i,lamp in ipairs(lamps) do dirs[i]={lamp.dir[1],lamp.dir[2],lamp.dir[3],0} end
  shader:send("lampDir",unpack(dirs))
  shader:send("lit",false)
  shader:send("light",plain)
  local person,none=Light.person(lamps),{-1,-1,-1}
  local tone,soft={},{}
  for i,c in ipairs(person) do
    tone[i]=c>0 and 2*c+1 or 0
    soft[i]=(tone[i]+1)/64
  end
  shader:send("tone",none)
  shader:send("fogColor",weather and weather.color or plain)
  shader:send("fogRange",weather and {weather.offset,weather.step} or {0,0})
  shader:send("lamp",require("src.core.game5.field.Dark").radius(self.field,p,time))
  local still = {0,0}
  shader:send("scroll",still)
  local translucent = {}
  local function paint(on)
    if pass=="actors" then painted=on; g.setColorMask(on,on,on,on) end
  end
  paint(false)
  local function put(mesh)
    if pass~="none" then g.draw(mesh) end
  end
  local function blend(entry)
    if painted then translucent[#translucent+1]=entry end
  end
  local function draw(part)
    if pass=="none" then return end
    if part.environment and (part.rx~=rx or part.rz~=rz or part.pitch~=s) then
      part.rx,part.rz,part.pitch=rx,rz,s
      part.mapped=part.mapped or {}
      for i,v in ipairs(part.environment) do
        local out=part.mapped[i] or {unpack(v,1,13)}
        out[4],out[5]=Model.environmentUV(part.effect,v,s,c,rx,rz)
        part.mapped[i]=out
      end
      part.mesh:setVertices(part.mapped)
    end
    g.setMeshCullMode(part.cull)
    g.setColor(1,1,1,part.alpha)
    if part.scroll then shader:send("scroll",part.scroll) end
    if part.lit then
      shader:send("lit",true)
      shader:send("diffuse",part.diffuse)
      shader:send("ambient",part.ambient)
      shader:send("emission",part.emission)
      local colors={}
      for i,lamp in ipairs(lamps) do
        local on=lamp.on and floor(part.lamps/2^(i-1))%2 or 0
        colors[i]={lamp.color[1],lamp.color[2],lamp.color[3],on}
      end
      shader:send("lampColor",unpack(colors))
    end
    g.draw(part.mesh)
    if part.scroll then shader:send("scroll",still) end
    if part.lit then shader:send("lit",false) end
  end
  local function drawSolid(part)
    if not part.mixed then return end
    shader:send("coverage",1)
    draw(part)
    shader:send("coverage",0)
  end
  -- The room remains damaged in saved games. The smoke clip belongs
  -- only to the initial reveal immediately after the Bianca battle.
  local smokeFrame = pose and pose.name=="smoke" and floor(pose.time)
  local room=not cam and self.field:room(p)
  local single=room and self.field:block(room)
  local share=0
  local function land(index,cx,cy,area,sunk)
    local dx,dz = (cx*32+15.5-x)*16,(cy*32+15.5-y)*16
    if single and single.width then
      dx,dz=((single.width-1)/2-x)*16,((single.height-1)/2-y)*16
    elseif cam then
      -- The bridge meshes meet on 128-tile seams. The city street
      -- occupies a 32-tile matrix centered on the circular path.
      local span=zone.id==249 and 128 or 32
      dx,dz=((cx+0.5)*span-x)*16,((cy+0.5)*span-y)*16
    end
    for _,model in ipairs(self:block(index,area,p)) do
      local scripted
      if model.scripted then
        scripted=Effects.propFrame(p,self.field.scriptProp,model.scripted,model.parts.anim.frames,time)
      end
      if (not model.scripted or scripted) and (not model.smoke or smokeFrame and smokeFrame<model.parts.anim.frames) then
        if model.parts.clips then
          mechanism(self.field,p,model.parts,time)
        elseif model.machine then
          playClip(model.parts,model.parts.reel,Nurse.frame(self.field,p,time,model.parts.reel.frames))
        elseif model.parts.reel then
          playClip(model.parts,model.parts.reel,floor(30*time)%model.parts.reel.frames)
        elseif model.screens then
          local clip,frame=Computer.frame(self.field,p,cx*32+15.5+model.x/16,cy*32+15.5+model.z/16,model.screens,time)
          animate(model.parts,frame,clip)
        elseif model.door then
          local doorX = cx*32+floor(15.5+model.x/16)
          local doorY = cy*32+floor(16+model.z/16)
          local action,frame = Effects.door(pose,doorX,doorY)
          animate(model.parts,frame or 0,model.door[action or "open"])
        elseif scripted then
          animate(model.parts,scripted,model.parts.anim)
        elseif model.parts.anim then
          animate(model.parts,model.smoke and smokeFrame or floor(30*time))
        end
        local offset = {dx+model.x,model.y-elevation-(sunk or 0),dz+model.z}
        local turn = {math.cos(model.angle),math.sin(model.angle)}
        shader:send("offset",offset)
        shader:send("turn",turn)
        for _,part in ipairs(model.parts) do
          if part.blended then
            drawSolid(part)
            blend({offset,turn,part,nil,share})
          else draw(part) end
        end
        for _,at in ipairs(model.machine and Nurse.balls(self.field,p) or {}) do
          playClip(model.machine,model.machine.reel,Nurse.frame(self.field,p,time,model.machine.reel.frames))
          shader:send("offset",{offset[1]+at[1],offset[2]+at[2],offset[3]+at[3]})
          for _,part in ipairs(model.machine) do draw(part) end
        end
      end
    end
  end
  local reach = math.min(3,math.max(1,1/(self.field.zoom or 1)))
  local extent=self.field.extent or {x=1,y=1}
  local north,south,aside=14*reach*extent.y,13*reach*extent.y,12*reach*extent.x
  local lens=ground
  if not lens and (extent.x>1 or extent.y>1 or (self.field.zoom or 1)<1) then
    local ahead,before,beside=select(4,Tilt.lens(s,c,inv,scale,0,extent.x,extent.y))
    lens={ahead=ahead,before=before,beside=beside}
  end
  if lens then
    north,south=math.max(north,lens.ahead/16+4),math.max(south,lens.before/16+8)
    aside=math.max(aside,lens.beside/16+4)
  end
  local whole=cam or single or own[2]>0.75 and zone.matrix.width*zone.matrix.height<=12
  local around=(tilted or (self.field.zoom or 1)<1 or extent.x>1 or extent.y>1) and not whole and not pass and self.field:surroundings(p,season)
  local fills=around and around:sheets(zone.id,time)
  local deeper=fills and math.min(96,sunken/16*(c+north*16*inv)/s) or 0
  for cy=whole and 0 or floor((y-north-deeper)/32),whole and zone.matrix.height-1 or floor((y+south)/32) do
    for cx=whole and 0 or floor((x-aside-deeper)/32),whole and zone.matrix.width-1 or floor((x+aside+deeper)/32) do
      local index,owner = self.field:cell(p,cx,cy)
      local close=whole or cy>=floor((y-north)/32) and cx>=floor((x-aside)/32) and cx<=floor((x+aside)/32)
      if index and close then
        local neighbor = self.field:zone(self.field:mapName(owner))
        land(index,cx,cy,neighbor or zone)
      end
      if fills then
        for _,sheet in ipairs(fills) do
          local model,area=sheet.fill.model,self.field:zone(self.field:mapName(sheet.fill.map)) or zone
          share=sheet.share
          shader:send("dissolve",share)
          if close and not index then land(model,cx,cy,area) end
          -- The cells stand at different heights. Fill the gaps between them too.
          land(model,cx,cy,area,sunken)
        end
        share=0
        shader:send("dissolve",0)
      end
    end
  end
  local castle=zone.id==278 and self.field.castleEffect and require("src.core.game5.field.CastleEffect")
  local view=castle or self.field.release and require("src.core.game5.field.Release") or statue or ride or dragon or ice and require("src.core.game5.field.IceGymView")
    or p.map==Curtains.map and Curtains.load(self.field) and Curtains
    or stones and not self.field.hideActors and StoneView or lifts and require("src.core.game5.field.LiftView")
    or self.field.board and self.field.boardMap==p.map and GateBoard
    or SubwayTrain.present(self.field,p) and SubwayTrain
    or Harbor.uses(p) and Harbor
  if view then
    paint(view==StoneView)
    local hidden=waiting and view==StoneView
    local function place(parts,tx,h,ty,angle)
      -- The path camera uses world tile centers. The Gym's model
      -- placements use tile indices, like the switch triggers.
      if dragon then tx,ty=tx+0.5,ty+0.5 end
      -- Block 584's unbroken wall is at Z 7.75. The toss stays in
      -- front of it. Only the burst and revealed actor are behind it.
      local overlay=castle and ty<7.75
      local offset={(tx-x)*16,h-elevation,(ty-y)*16}
      local turn=angle and {math.cos(angle),math.sin(angle)} or {1,0}
      shader:send("offset",offset)
      shader:send("turn",turn)
      for _,part in ipairs(parts) do
        if hidden then
          if not part.blended then
            g.setMeshCullMode("back")
            g.setColor(0,0,0,dim)
            g.draw(part.mesh)
          end
        elseif part.blended or overlay then
          if not overlay then drawSolid(part) end
          blend({offset,turn,part,overlay})
        else draw(part) end
      end
    end
    if hidden then
      g.setDepthMode("greater",false)
      -- The crystals stand partly inside the walls and the floor.
      shader:send("nearer",4*margin)
      view.draw(self,p,time,meshes,animate,place)
      shader:send("nearer",0)
      g.setDepthMode("lequal",true)
      hidden=false
    end
    view.draw(self,p,time,meshes,animate,place)
    paint(false)
  end
  local function float(parts,tx,h,ty)
    local offset={(tx-x)*16,h-elevation,(ty-y)*16}
    shader:send("offset",offset)
    shader:send("turn",{1,0})
    for _,part in ipairs(parts) do
      if part.blended then
        drawSolid(part)
        blend({offset,{1,0},part})
      else draw(part) end
    end
  end
  Phenomena.draw(self,p,time,meshes,animate,float)
  Fishing.draw(self,p,time,meshes,float)
  local cast=not wheel and not self.field.hideActors and (pose and pose.list or self.field:cast(p,time)) or {}
  local function standing(npc)
    return Elevation.standing(self.field,p,npc)
      or lifts and lifts.actorLevel(self.field,p,npc,time)
      or ride and ride.height(self.field,p,npc.x,npc.y)
      or ice and ice.height(self.field,npc.x,npc.y)
      or stones and StoneView.height(self.field,p,npc.x,npc.y)
      or roof and Effects.roof(self.field,p,npc.x,npc.y)
      or winter and Winter.height(self.field,p,npc.x,npc.y)
      or tower and TowerView.height(self.field,p,npc.x,npc.y)
      or chamber and LeagueFloor.height(p,npc.y)
      or sand and RelicCastle.height(self.field,p,npc.x,npc.y)
  end
  for _,npc in ipairs(cast) do
    local parts,shape=self:solid(npc)
    if parts and not npc.hidden then
      float(parts,npc.x+shape.x/16,2+(npc.lift or 0)+shape.y+(standing(npc) or Forest.height(self.field,p,npc.x,npc.y)),
        npc.y+shape.z/16)
    end
  end
  local function ridden() Ride.draw(self,p,time,meshes,animate,function(parts,dx,dy,dz,angle,size)
    local offset={(playerX-x)*16+dx,dy+heroLift-behind,(playerY-y)*16+dz}
    if cam then offset={(cam.heroX or 0)+dx,offset[2]+(cam.heroY or 0),(cam.heroZ or 0)+dz} end
    local turn={size*math.cos(angle),size*math.sin(angle)}
    shader:send("offset",offset)
    shader:send("turn",turn)
    for _,part in ipairs(parts) do
      if part.blended then
        translucent[#translucent+1]={offset,turn,part}
        drawSolid(part)
      else draw(part) end
    end
  end) end
  if not waiting then ridden() end
  if Dive.uses(self.field,p) then
    Dive.draw(self,p,time,meshes,animate,function(parts)
      -- The last layers of water stay around the camera.
      local offset={0,0,0}
      for _,part in ipairs(parts) do blend({offset,{1,0},part}) end
    end)
  end
  g.setColor(1,1,1,1)
  g.setMeshCullMode("none")
  local gates=view~=Curtains and self.field:curtains(p)
  if gates and #gates>0 then
    self.curtain=self.curtain or curtain()
    shader:send("turn",{1,0})
    for _,a in ipairs(gates) do
      shader:send("offset",{(a.x-x)*16,Forest.height(self.field,p,a.x,a.y)-elevation,(a.y-y)*16})
      put(self.curtain)
    end
  end
  paint(true)
  shader:send("actor",true)
  shader:send("raise",0)
  if p.map~=self.grassMap or p.stage~=self.grassStage then
    self.grass,self.grassStage,self.grassMap=(zone.encounter or zone.id==424) and Effects.new(),p.stage,p.map
  end
  local function actorOffset(rail,ax,ay,npc)
    if zone.id==214 and npc and npc.id==5 and npc.drop then
      -- The demonstrator crosses rails while the camera stays with the player.
      local wx,h,wz=require("src.core.game5.field.VictoryRoad").position(self.field,npc.drop)
      if not wx then return end
      return (wx-cam.x)*16,(h-cam.y)*16,(wz-cam.z)*16
    end
    local plane=dragon and require("src.core.game5.field.Dragons").actorPlane(self.field,npc.id)
    return RailCamera.offset(cam,rail,ax,ay,plane and plane.upper)
  end
  local ground=elevation-raised
  local function actor(id,dir,frame,ax,ay,lift,absolute,hero,rail,level,npc,mounted)
    local height=hero and ground or level or Forest.height(self.field,p,ax,ay)
    local offset={(ax-x)*16,2+lift+height-elevation,(ay-y)*16}
    if cam then
      local dx,dy,dz=cam.heroX or 0,cam.heroY or 0,cam.heroZ or 0
      if not hero then dx,dy,dz=actorOffset(rail,ax,ay,npc) end
      if not dx then return end
      offset={dx,dy+2+lift,dz}
    end
    if mounted then offset[2],offset[3]=offset[2]+mounted[1],offset[3]+mounted[2] end
    local art=npc and npc.picture and npc.picture(npc)
    if npc and npc.picture and not art then return end
    if not art then art=DSSprites.picture(npc and npc.look or DSSprites.look(id),dir,frame%12) end
    local img,flip
    local quad=self.quad
    if art then img,quad=art.image,self:picture(art)
      flip=art.mirror==true
    else img,flip = self:sprite(id,dir,frame,absolute) end
    if pass then
      local size=lift>0 and 0.83 or 0.9
      self.people[#self.people+1]={actor=npc or hero and p or nil,texture=id,dir=dir,frame=frame,image=img,mirror=flip,
        width=art and art.width or img:getWidth(),height=art and art.height or img:getHeight(),
        x=self.view.x+offset[1],y=elevation+offset[2],z=self.view.z+offset[3],
        foot=art and art.height+1-(art.feet or art.height) or 3*img:getHeight()/32,
        jump=0,scale=art and size or size*32/img:getHeight(),alpha=art and npc and npc.alpha or 1,light=soft}
    end
    local function aim()
      quad:setTexture(img)
      shader:send("mirror",flip)
      shader:send("size",lift>0 and 0.83 or 0.9)
      shader:send("offset",offset)
    end
    local grounded,below=lift==0 and not mounted,offset
    if grounded and hero and motion and motion.ledge then
      local t=motion.elapsed/motion.duration
      offset={offset[1],offset[2]+48*t*(1-t),offset[3]}
      if pass then self.people[#self.people].y=elevation+offset[2] end
    end
    local revealed=zone.id==278 and npc and npc.id==5 and ay<7.75
    local function show()
      aim()
      if grounded then
        self.quad:setTexture(img)
        shader:send("offset",below)
        shader:send("shadow",true)
        g.setDepthMode("lequal",false)
        put(self.quad)
        g.setDepthMode("lequal",true)
        shader:send("shadow",false)
        shader:send("offset",offset)
      end
      if revealed then g.setDepthMode("always",false) end
      if art then g.setColor(1,1,1,npc and npc.alpha or 1) end
      shader:send(art and "light" or "tone",art and soft or tone)
      put(quad)
      shader:send(art and "light" or "tone",art and plain or none)
      g.setColor(1,1,1,1)
      if revealed then g.setDepthMode("lequal",true) end
    end
    if not waiting then return show() end
    waiting[#waiting+1]=show
    if revealed then return end
    aim()
    shader:send("nearer",margin)
    g.setDepthMode("greater",false)
    g.setColor(0,0,0,dim*(art and npc and npc.alpha or 1))
    put(quad)
    g.setColor(1,1,1,1)
    g.setDepthMode("lequal",true)
    shader:send("nearer",0)
  end
  local function reveal()
    if not waiting then return end
    shader:send("actor",false)
    ridden()
    shader:send("actor",true)
    shader:send("raise",0)
    g.setColor(1,1,1,1)
    g.setMeshCullMode("none")
    for _,show in ipairs(waiting) do show() end
    waiting=nil
  end
  if wheel then
    for _,rider in ipairs(Wheel.actors(self.field,p,wheel,time)) do
      actor(rider.texture,rider.dir,rider.frame,rider.x,rider.y,rider.lift,nil,false)
    end
  elseif not self.field.hideActors then
    if self.field.street then
      require("src.core.game5.field.StreetCrowd").draw(self.field,p,time,actor)
    end
    local icon
    for _,npc in ipairs(cast) do
      local tex = Wheel.actorTexture(self.field,p,npc)
      if (zone.id==278 or zone.id==76) and (npc.model==162 or npc.model==163)
          or zone.id==149 and npc.model and npc.model>=162 and npc.model<=166 then
        tex=self.field.models[p.vars and p.vars[0x4020+npc.model-162]] or tex
      elseif zone.id==52 and npc.model and npc.model>=162 and npc.model<=176 then
        local slot=npc.model-162
        local guest=p.royal and p.royal.slots[slot+1]
        local model=guest and guest.model or p.vars and p.vars[0x4020+slot]
        tex=self.field.models[model] or tex
      end
      if zone.id==78 and npc.model>=163 and npc.model<=166 then
        local model=p.vars and p.vars[0x4020+npc.model-162] or 0
        tex=model>0 and self.field.models[model] or nil
      end
      if dragon and npc.id==4 then
        local model=p.vars and p.vars[0x4020]
        if model==180 or model==181 then tex=self.field.models[model] end
      end
      if tex and not self:solid(npc) and (tex~=0 or npc.look or npc.picture) and not npc.hidden and (zone.id~=97 or lifts.visible(self.field,p,npc))
          and not (self.field.departure and npc.id==self.field.departure.id)
          and not (dragon and dragon.actorHidden(self.field,p,npc))
          and (npc.kind~="gift" or not self.field.messy) then
        local level=standing(npc)
        local textureIndex=npc.textureIndex
        if zone.id==278 and npc.id==4 and npc.cryStart then
          textureIndex=require("src.core.game5.field.Movement").cryFrame(npc,time)
        end
        actor(tex,npc.dir,npc.frame or 0,npc.x,npc.y,npc.lift,textureIndex,false,npc.rail,level,npc)
        if npc.icon then icon=npc end
      end
      if self.grass and pose and npc.kind~="local" then
        local step=npc.step
        Effects.step(self.grass,self.field,p,npc.kind,not npc.hidden and (step and step.toX or npc.x),
          step and step.toY or npc.y,time,step)
      end
    end
    local stride = math.abs(ox)+math.abs(oy)
    local frame = stride>0.5 and 1+(p.x+p.y)%2 or 0
    -- Walking and running each have their own four sets of three poses.
    if stepDuration and (motion and motion.running or stepDuration<=0.1) then frame=frame+12 end
    local hop=cam and cam.hop
    if not player.hidden and self.field.unseen~=p.map and not SubwayTrain.aboard(self.field,p) then
      local held=self.field.heldItem
      -- Overlay 21 +0x50a0c: the player's own model for holding up an item.
      local sheet=held and self.field.models[p.gender=="girl" and 137 or 136]
      local texture,rise,near=held and 1 or nil,nil,nil
      if not held and not player.frame then
        sheet,texture,rise,near=Ride.sprite(self.field,p,player.dir,time,stride>0,frame%12)
      end
      local angler=Fishing.sprite(self,p,time)
      icon=icon or Fishing.mark(self.field,p,time)
      actor(sheet or p.gender=="girl" and 9 or 6,hop and hop.dir or player.dir,player.frame or frame,
        playerX,playerY,hop and hop.heightOffset or heroLift+(player~=p and player.lift or 0),texture,true,
        nil,nil,angler,near and near>0 and {rise,near})
    end
    reveal()
    if self.grass then
      local step=player.step
      Effects.step(self.grass,self.field,p,"player",step and step.toX or player.x,step and step.toY or player.y,
        time,player.step or stride>0)
      shader:send("mirror",false)
      shader:send("size",1)
      -- The actor quad puts feet near its lower edge. Use its center
      -- instead for FLDEFF_GRASS's 32x32 billboard, nine units high.
      shader:send("raise",-13)
      -- short_grass_wi and long_grass_wi share the material of the ground.
      local blade=Light.level(lamps,1,{25,25,25},{31,31,31},{0,0,0},{0,1,0})
      for i,c in ipairs(blade) do blade[i]=c>0 and 2*c+1 or 0 end
      shader:send("tone",blade)
      Effects.grass(self.grass,time,function(gx,gy,index)
        self.quad:setTexture(self:effect(season,index))
        local ground=cam and elevation+(cam.heroY or 0) or Forest.height(self.field,p,gx,gy)
        shader:send("offset",{(gx-x)*16,9+ground-elevation,(gy-y)*16-2})
        put(self.quad)
      end)
      shader:send("tone",none)
    end
    if icon then
      shader:send("mirror",false)
      shader:send("size",0.5)
      shader:send("raise",icon.iconHeight+1.5)
      local level=Elevation.standing(self.field,p,icon)
        or lifts and lifts.actorLevel(self.field,p,icon,time)
        or ride and ride.height(self.field,p,icon.x,icon.y)
        or ice and ice.height(self.field,icon.x,icon.y)
        or stones and StoneView.height(self.field,p,icon.x,icon.y)
        or winter and Winter.height(self.field,p,icon.x,icon.y)
        or tower and TowerView.height(self.field,p,icon.x,icon.y)
        or chamber and LeagueFloor.height(p,icon.y)
        or sand and RelicCastle.height(self.field,p,icon.x,icon.y)
        or roof and Effects.roof(self.field,p,icon.x,icon.y) or Forest.height(self.field,p,icon.x,icon.y)
      local dx,dy,dz=(icon.x-x)*16,level-elevation,(icon.y-y)*16
      if cam then dx,dy,dz=actorOffset(icon.rail,icon.x,icon.y,icon) end
      if dx then
        shader:send("offset",{dx,dy+2,dz})
        self.quad:setTexture(self:effect(icon.icon,0))
        put(self.quad)
        for _,person in ipairs(pass and self.people or {}) do
          if person.actor==icon then person.emote={id=icon.icon,height=icon.iconHeight} end
        end
      end
    end
  end
  reveal()
  shader:send("actor",false)
  g.setDepthMode("lequal",false)
  for _,part in ipairs(translucent) do
    shader:send("offset",part[1])
    shader:send("turn",part[2])
    -- The event smoke is in front of the room, including the black
    -- polygons masking the map outside its walls.
    local overlay=part[3].smoke or part[4]
    if overlay then g.setDepthMode("always",false) end
    local rest=part[3].mixed and not part[4]
    if rest then shader:send("coverage",2) end
    shader:send("dissolve",part[5] or 0)
    draw(part[3])
    if rest then shader:send("coverage",0) end
    if overlay then g.setDepthMode("lequal",false) end
  end
  shader:send("dissolve",0)
  g.pop()
  if not pass then self:overlay(p,time) end
end

Scene.image = image
return Scene
