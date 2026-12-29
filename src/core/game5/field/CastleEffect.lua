-- Dedicated visual & script effect module for N's Castle Throne Room
-- (zone:278, Script 556, ov64 0x23f & 0x255..0x258; #4181 / #556 e3).
-- Decodes player-supplied NARC a/2/1/9 (66,120 B, 10 members):
--   [0] BMD0 (28,220 B, 16 bones) - Light Stone awakening (0x23f, shin_mu_p)
--   [1] BCA0 (25,264 B, 306f @30) - awakening joint animation
--   [2] BMA0 (212 B, 306f @30)    - awakening color/alpha animation
--   [3] BTA0 (3,992 B, 306f @30)  - awakening UV scroll animation
--   [4] BTP0 (416 B, 306f @30)    - Black Light Stone (.1) texture pattern
--   [5] BTP0 (416 B, 306f @30)    - alternate (.2) texture pattern
--   [6] BMD0 (3,396 B, 9 bones)   - Poké Ball toss & release burst (0x255..0x258)
--   [7] BCA0 (3,612 B, 46f @30)   - burst joint animation
--   [8] BMA0 (264 B, 46f @30)     - burst color/alpha animation (lambert3, lambert4)
--   [9] BTP0 (196 B, 46f @30)     - burst texture swap (lambert2: mb_ef.1 -> mb_ef.2 at f5)
-- Older caches lacking a/2/1/9 fail cleanly via pcall without crashing startup.
local Nitro=require("src.core.game4.Nitro")
local Model=require("src.core.game4.title.Model")
local Joints=require("src.core.game4.title.Joints")
local Materials=require("src.core.game4.title.Materials")
local Scenes=require("src.core.game5.Scenes")
local Forest=require("src.core.game5.field.Forest")
local floor=math.floor

local CastleEffect={
  archive="a/2/1/9",
  missing="Missing or damaged castle effect data. Please re-import Black.",
  rate=30,
  burstFrames=46,
  waitFrame=5,
  awakenFrames=306,
  awakenFlash={start=101,hold=15},
  awakenCues={{0,2000},{108,1996},{131,1995},{250,2034}},
  sfx={toss=1382,burst=1383,awaken={2000,1996,1995,2034}},
}

-- Verified IRBO a/2/1/9 member byte lengths (total NARC 66,120 bytes).
local sizes={
  [0]=28220,25264,212,3992,416,416,
  3396,3612,264,196,
}

local function decode(field)
  local okArc,archive=pcall(field.cart.archive,field.cart,CastleEffect.archive)
  assert(okArc and archive and archive.count==10)
  for i=0,9 do
    assert(#archive.member(i)==sizes[i])
  end
  local bmdBytes=archive.member(6)
  local set=Nitro.textures(bmdBytes)
  local model=Model.new(bmdBytes,set)
  assert(model.count==9)
  local parts=model:skin()
  assert(#parts>0)
  for _,part in ipairs(parts) do
    if part.texture and part.palette then
      Nitro.pixels(set,set.textures[part.texture],set.palettes[part.palette])
    end
  end
  local joints=Joints.new(archive.member(7))
  assert(joints.count==9 and joints.frames==CastleEffect.burstFrames)
  local color=Materials.colorAnimation(archive.member(8))
  assert(color.frames==CastleEffect.burstFrames and color.tracks.lambert3 and color.tracks.lambert4)
  local pattern=Materials.texturePattern(archive.member(9))
  assert(pattern.frames==CastleEffect.burstFrames and pattern.tracks.lambert2)
  for frame=0,pattern.frames-1 do
    local s=pattern:sample(frame,"lambert2")
    assert(s and set.textures[s.texture] and set.palettes[s.palette])
  end
  -- Decode Object 0 (0x23f Light/Dark Stone awakening: a/2/1/9[0..3] + [4] Black / [5] White).
  local awBmd=archive.member(0)
  local awSet=Nitro.textures(awBmd)
  local awModel=Model.new(awBmd,awSet)
  assert(awModel.count==16)
  local awParts=awModel:skin()
  assert(#awParts>0)
  local awJoints=Joints.new(archive.member(1))
  assert(awJoints.count==16 and awJoints.frames==CastleEffect.awakenFrames)
  local awColor=Materials.colorAnimation(archive.member(2))
  assert(awColor.frames==CastleEffect.awakenFrames and awColor.tracks._power1)
  local awUv=Materials.textureAnimation(archive.member(3))
  assert(awUv.frames==CastleEffect.awakenFrames and awUv.tracks._power1)
  local patMember=field.cart.version=="white" and 5 or 4
  local awPat=Materials.texturePattern(archive.member(patMember))
  assert(awPat.frames==CastleEffect.awakenFrames)
  for _,mat in ipairs({"_lgsz20","_power1","e_power1","e_power3_2","e_stone_1"}) do
    local s=awPat:sample(0,mat)
    assert(s and awSet.textures[s.texture] and awSet.palettes[s.palette])
    Nitro.pixels(awSet,awSet.textures[s.texture],awSet.palettes[s.palette])
  end
  return {
    model={bytes=bmdBytes,set=set},
    joints=joints,
    color=color,
    pattern=pattern,
    awaken={
      model={bytes=awBmd,set=awSet},
      joints=awJoints,
      color=awColor,
      uv=awUv,
      pattern=awPat,
    },
  }
end

function CastleEffect.load(field)
  if not field or not field.cart then return nil,CastleEffect.missing end
  if field.castleEffectResources then return field.castleEffectResources end
  local ok,res=pcall(decode,field)
  if not ok then return nil,CastleEffect.missing end
  field.castleEffectResources=res
  return res
end

function CastleEffect.available(field)
  local res,err=CastleEffect.load(field)
  if not res then return nil,err end
  return true
end

local function effectSound(g,id)
  if g and g.audio and g.audio.effect then g.audio:effect(id) end
end

local function stopSound(g,id)
  if g and g.audio and g.audio.stopEffect then g.audio:stopEffect(id) end
end

local function releaseHandle(obj)
  if obj and type(obj.release)=="function" then pcall(obj.release,obj) end
end

-- Idempotent cleanup & restore for normal completion, script error, or abort.
function CastleEffect.release(g)
  if not g then return end
  local field=g.field
  local fx=field and field.castleEffect
  if fx then
    if not fx.finished and fx.sfx then stopSound(g,fx.sfx) end
    if fx.previousMode~=nil and g.mode=="wipe" then
      g.mode,g.since,g.duration=fx.previousMode,fx.previousSince,nil
    end
    field.castleEffect=nil
  end
  local scene=field and field.castleEffectScene
  if scene then
    if scene.castleEffectMeshes then
      for _,part in ipairs(scene.castleEffectMeshes) do
        releaseHandle(part.mesh)
      end
      scene.castleEffectMeshes=nil
    end
    if scene.castleAwakenMeshes then
      for _,part in ipairs(scene.castleAwakenMeshes) do
        releaseHandle(part.mesh)
      end
      scene.castleAwakenMeshes=nil
    end
  end
  if field then field.castleEffectScene=nil end
  local res=field and field.castleEffectResources
  if res and res.model and res.model.set and res.model.set.castleImages then
    for _,img in pairs(res.model.set.castleImages) do releaseHandle(img) end
    res.model.set.castleImages=nil
  end
  if res and res.awaken and res.awaken.model and res.awaken.model.set
      and res.awaken.model.set.castleImages then
    for _,img in pairs(res.awaken.model.set.castleImages) do releaseHandle(img) end
    res.awaken.model.set.castleImages=nil
  end
end

-- Pure pose query for Scene rendering and isolated testing.
-- Returns {phase, x, y, z, frame} (world tile x/z, signed field units y) or nil.
function CastleEffect.pose(field,time)
  local fx=field and field.castleEffect
  if not fx then return nil end
  local elapsed=math.max(0,(time or 0)-(fx.start or 0))
  if fx.phase=="toss" then
    local frames=fx.frames
    local step=math.min(frames,elapsed*CastleEffect.rate)
    local t=frames>0 and step/frames or 1
    -- Matches ov64 +0x456..+0x4bc: linear XYZ interpolation + symmetric vertical arc.
    local half=floor((frames+1)/2)
    local k=step<half and step or math.max(0,frames-step)
    local arcY=frames>0 and (fx.arcHeight*k/frames) or 0
    return {
      phase="toss",
      x=fx.fromX+(fx.toX-fx.fromX)*t,
      y=fx.fromY+(fx.toY-fx.fromY)*t+arcY,
      z=fx.fromZ+(fx.toZ-fx.fromZ)*t,
      frame=0,
    }
  elseif fx.phase=="burst" then
    local frame=math.min(CastleEffect.burstFrames-1,floor(elapsed*CastleEffect.rate))
    return {
      phase="burst",
      x=fx.x,
      y=fx.y,
      z=fx.z,
      frame=frame,
    }
  elseif fx.phase=="awaken" then
    local frame=math.min(CastleEffect.awakenFrames-1,floor(elapsed*CastleEffect.rate))
    return {
      phase="awaken",
      x=fx.x,
      y=fx.y,
      z=fx.z,
      frame=frame,
    }
  end
end

-- White flash intensity [0..1] during 0x23f Light Stone awakening (ov64 +0x24e..+0x298).
function CastleEffect.flash(field,time)
  local pose=CastleEffect.pose(field,time)
  if not pose or pose.phase~="awaken" then return 0 end
  local start=CastleEffect.awakenFlash.start
  local finish=start+CastleEffect.awakenFlash.hold
  if pose.frame>=start and pose.frame<=finish then return 1 end
  return 0
end

local function actorOrigin(g,actorId)
  local p=g.player
  if actorId==255 and p then return p.x,0,p.y end
  local field=g.field
  if field and p and field.actors then
    for _,a in ipairs(field:actors(p)) do
      if a.id==actorId then return a.x,a.lift or 0,a.y end
    end
  end
  local z=field and p and field.zone and field:zone(p.map)
  local raw=z and z.actors and z.actors[actorId]
  if raw then return raw.x,0,raw.y end
  return p and p.x or 0,0,p and p.y or 0
end

local function waitTimed(g,fx,duration)
  if duration<=0 then return true end
  fx.previousMode,fx.previousSince=g.mode,g.since
  local ok,err=pcall(Scenes.timed,g,"wipe",duration)
  if not ok then
    CastleEffect.release(g)
    error(err,0)
  end
  fx.previousMode,fx.previousSince=nil,nil
  return true
end

-- 0x023f (ov21 +0x4b044 -> ov64 +0xf8 / task +0x18c, #556 e3 +0x5DF, 0 operands):
-- Plays Object 0 (Light Stone awakening, a/2/1/9[0..4], 306 frames @30 fps) at player
-- position with verified SFX cues 2000@f0, 1996@f108, 1995@f131, 2034@f250.
-- Returns true on completion, or nil,reason when a/2/1/9 is missing/damaged.
function CastleEffect.awaken(g)
  if not g or not g.field then return nil,"missing field for 0x23f" end
  local ok,err=CastleEffect.available(g.field)
  if not ok then return nil,err end
  local p=g.player
  local px,pz=p and p.x or 0,p and p.y or 0
  local py=0
  if p and g.field.block then
    local okH,h=pcall(Forest.height,g.field,p,px,pz)
    if okH and type(h)=="number" then py=h end
  end
  local fx={
    phase="awaken",
    x=px,y=py,z=pz,
    frames=CastleEffect.awakenFrames,
    start=g.time or 0,
    duration=CastleEffect.awakenFrames/CastleEffect.rate,
    sfx=nil,
  }
  g.field.castleEffect=fx
  local cues=CastleEffect.awakenCues
  for i=1,#cues do
    local fromF,sfxId=cues[i][1],cues[i][2]
    local toF=cues[i+1] and cues[i+1][1] or CastleEffect.awakenFrames
    fx.sfx=sfxId
    effectSound(g,sfxId)
    waitTimed(g,fx,(toF-fromF)/CastleEffect.rate)
  end
  fx.finished=true
  CastleEffect.release(g)
  return true
end

-- Install verified IRBO ov64 commands 0x255..0x258 into the script command table.
function CastleEffect.install(C)
  -- 0x0255 (ov21 0x021d2fa2 -> ov64 +0x2b0): toss Object 1 from actorId to (x,y*8,z)
  -- with vertical arc (arc*8) over `frames` ticks @ 30 fps (blocking) + SFX 1382.
  C[0x0255]=function(s)
    local actorId=s:value()
    local destX,destY,destZ=s:value(),s:value(),s:value()
    local arcHeight,frames=s:value(),s:value()
    local g=s.g
    assert(g and g.field,"missing field for 0x255")
    assert(frames>0 and frames<=600 and arcHeight>=0,"invalid 0x255 parameters")
    assert(CastleEffect.available(g.field),CastleEffect.missing)
    local sx,sy,sz=actorOrigin(g,actorId)
    local fx={
      phase="toss",
      fromX=sx,fromY=sy,fromZ=sz,
      toX=destX,toY=destY*8,toZ=destZ,
      arcHeight=arcHeight*8,
      frames=frames,
      start=g.time or 0,
      duration=frames/CastleEffect.rate,
      sfx=CastleEffect.sfx.toss,
    }
    g.field.castleEffect=fx
    effectSound(g,fx.sfx)
    waitTimed(g,fx,fx.duration)
  end

  -- 0x0256 (ov21 0x021d3018 -> ov64 +0x384): start 46-frame burst animation at (x,y*8,z)
  -- with SFX 1383 (non-blocking; script follows with 0x258 and 0x257).
  C[0x0256]=function(s)
    local destX,destY,destZ=s:value(),s:value(),s:value()
    local g=s.g
    assert(g and g.field,"missing field for 0x256")
    assert(CastleEffect.available(g.field),CastleEffect.missing)
    local fx={
      phase="burst",
      x=destX,y=destY*8,z=destZ,
      frames=CastleEffect.burstFrames,
      start=g.time or 0,
      duration=CastleEffect.burstFrames/CastleEffect.rate,
      sfx=CastleEffect.sfx.burst,
    }
    g.field.castleEffect=fx
    effectSound(g,fx.sfx)
  end

  -- 0x0258 (ov21 0x021d3090 -> ov64 +0x400): wait until burst reaches frame 5 (5/30s).
  -- Leaves the burst active so the white flash & actor reveal run while it expands.
  C[0x0258]=function(s)
    local g=s.g
    local fx=g and g.field and g.field.castleEffect
    if not fx or fx.phase~="burst" then return end
    local left=fx.start+CastleEffect.waitFrame/CastleEffect.rate-(g.time or 0)
    waitTimed(g,fx,left)
  end

  -- 0x0257 (ov21 0x021d3068 -> ov64 +0x41c): wait until burst finishes (46/30s) & release.
  C[0x0257]=function(s)
    local g=s.g
    local fx=g and g.field and g.field.castleEffect
    if not fx or fx.phase~="burst" then return end
    local left=fx.start+CastleEffect.burstFrames/CastleEffect.rate-(g.time or 0)
    waitTimed(g,fx,left)
    fx.finished=true
    CastleEffect.release(g)
  end
end

local function patternTexture(set,sample)
  set.castleImages=set.castleImages or {}
  local key=sample.texture.."|"..sample.palette
  if not set.castleImages[key] then
    local tex,pal=set.textures[sample.texture],set.palettes[sample.palette]
    local data=love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,pal))
    local img=love.graphics.newImage(data)
    releaseHandle(data)
    img:setFilter("nearest","nearest")
    if img.setWrap then img:setWrap("repeat","repeat") end
    set.castleImages[key]=img
  end
  return set.castleImages[key]
end

-- Scene.lua render hook matching DragonView.draw / LiftView.draw / IceGymView.draw.
-- Draws Object 0 (0x23f awakening) or Object 1 (0x255..0x258 burst) when active.
function CastleEffect.draw(scene,_,time,meshes,animate,emit)
  local field=scene and scene.field
  local pose=CastleEffect.pose(field,time)
  if not pose then return end
  local res=CastleEffect.load(field)
  if not res then return end
  field.castleEffectScene=scene
  if pose.phase=="awaken" then
    local aw=res.awaken
    local parts=scene.castleAwakenMeshes
    if not parts then
      parts=meshes(aw.model.bytes,aw.model.set,nil,aw.joints,aw.color)
      scene.castleAwakenMeshes=parts
    end
    animate(parts,pose.frame,aw.joints)
    for _,part in ipairs(parts) do
      local mat=part.material
      if mat then
        local pat=aw.pattern.tracks[mat] and aw.pattern:sample(pose.frame,mat)
        if pat and love and love.graphics and love.image then
          local key=pat.texture.."|"..pat.palette
          if part.patternKey~=key then
            local img=patternTexture(aw.model.set,pat)
            if part.mesh and part.mesh.setTexture then part.mesh:setTexture(img) end
            part.patternKey=key
          end
        end
        if aw.uv.tracks[mat] then
          local m=aw.uv:sample(pose.frame,mat)
          part.scroll={m.offsetU,m.offsetV}
        end
        if aw.color.tracks[mat] then
          local sample=aw.color:sample(pose.frame,mat)
          if sample then part.alpha=sample.alpha end
        end
      end
    end
    emit(parts,pose.x,pose.y,pose.z,0)
    return
  end
  local parts=scene.castleEffectMeshes
  if not parts then
    parts=meshes(res.model.bytes,res.model.set,nil,res.joints,res.color)
    scene.castleEffectMeshes=parts
  end
  animate(parts,pose.frame,res.joints)
  local pat=res.pattern:sample(pose.frame,"lambert2")
  if pat and love and love.graphics and love.image then
    local key=pat.texture.."|"..pat.palette
    if parts.patternKey~=key then
      local img=patternTexture(res.model.set,pat)
      for _,part in ipairs(parts) do
        if part.material=="lambert2" or (not part.material and part.alphaTrack==nil) then
          if part.mesh and part.mesh.setTexture then part.mesh:setTexture(img) end
        end
      end
      parts.patternKey=key
    end
  end
  for _,part in ipairs(parts) do
    local track=part.alphaTrack
    if track and res.color.tracks[track] then
      local sample=res.color:sample(pose.frame,track)
      if sample then part.alpha=sample.alpha end
    end
  end
  emit(parts,pose.x,pose.y,pose.z,0)
end

return CastleEffect
