-- First clear playback. Only the script moves between parts, using the
-- same preflighted resources throughout. Nothing here changes the player.
local Credits = require("src.core.game5.Credits")
local Graphics = require("src.import.gen5.Graphics")
local Art = require("src.core.game4.UiArt")
local View = {}
local floor, min = math.floor, math.min

-- Overlay 181 uses two packed text styles in the first 16-color bank.
local function styles(data)
  local colors = Graphics.nclr(data.palette).colors
  local function ink(index)
    local c = colors[index+1]
    return {c.r/255,c.g/255,c.b/255,1}
  end
  local out = {}
  for i,packed in pairs(data.colors) do
    out[i] = {color=ink(floor(packed/1024)%32),shadow=ink(floor(packed/32)%32)}
  end
  return out
end

function View.start(g,part,data)
  if not data then return nil,Credits.missing end
  if part=="demo" then
    local state,err = require("src.core.game5.CreditsDemo").start(g,data.demo)
    if state then state.part=part end
    return state,err
  end
  if part=="end" then return {part=part,phase="fadeIn",tick=0,light=0} end
  if part~="credits" or not data.rows then return nil,Credits.missing end
  local state = {part=part,data=data,audio=g.audio,phase="logo",tick=0,light=0,
    row=0,lines={},styles=styles(data),camera=0,queue={},meshes={},
    cache={r=data.textures.r,images={}}}
  g.audio:play(data.music,true)
  return state
end

-- Static pages and the scrolling window share a 200-pixel top region.
-- The last eight rows of pixels are between the two visible displays.
local function line(s,r,y)
  s.lines[#s.lines+1]={row=r,y=y}
end

local function command(s)
  local rows=s.data.rows
  while true do
    local r=rows[s.row]
    if r.op==10 then r=rows[s.row+r.param] end
    s.row=s.row+1
    if r.op==0 then
      if r.text then
        line(s,r,392+r.font)
        local nextRow=rows[s.row]
        if nextRow.text and nextRow.value==0 then
          line(s,nextRow,392+nextRow.font)
          s.row=s.row+1
        end
      end
      s.delay=math.max(0,r.value-1)
      return
    elseif r.op==1 then
      line(s,r,r.value<256 and r.value or r.value-256+200)
      if rows[s.row].op~=1 then
        s.phase,s.light="pageIn",0
        return
      end
    elseif r.op==2 then
      s.phase="pageOut"
      return
    elseif r.op==3 then
      s.scroll,s.light=true,16
    elseif r.op==4 then
      s.scroll=false
    elseif r.op==5 then
      s.audio:fadeMusic(0,64)
      s.phase,s.tick="wipe",0
      return
    elseif r.op==7 then
      s.frame=0
    elseif r.op==9 then
      s.queue[#s.queue+1]={target=r.param,duration=r.value,elapsed=0}
    end
  end
end

local function roll(s,dt)
  if s.phase=="logo" then
    -- Wait 41 ticks, blend for eight ticks on each side of a 166-tick hold.
    s.tick=s.tick+1
    s.light=math.max(0,min(16,(s.tick-41)*2,(223-s.tick)*2))
    if s.tick==223 then s.phase="rows" end
    return false
  elseif s.phase=="wipe" then
    s.tick=s.tick+1
    s.fadeTime=(s.fadeTime or 0)+dt
    return s.tick>=6 and s.fadeTime+1e-6>=64/30
  elseif s.phase=="pageIn" then
    s.light=s.light+4
    if s.light==16 then s.phase="rows" end
  elseif s.phase=="pageOut" then
    s.light=s.light-4
    if s.light==0 then s.phase,s.lines="rows",{} end
  elseif s.delay then
    if s.delay==0 then s.delay=nil else s.delay=s.delay-1 end
  else
    command(s)
  end

  if s.scroll then
    for i=#s.lines,1,-1 do
      local item=s.lines[i]
      item.y=item.y-1
      if item.y+s.data.fonts[item.row.font].h<=0 then table.remove(s.lines,i) end
    end
  end
  if s.frame then
    s.frame=s.frame+1
    local move=s.queue[1]
    if move then
      move.elapsed=move.elapsed+1
      if move.elapsed==move.duration then
        s.camera=move.target
        table.remove(s.queue,1)
      end
    end
  end
  return false
end

-- Only a fresh press in overlay 182 state 5 can dismiss the final screen.
local function ending(s)
  if s.phase=="fadeIn" then
    s.dismiss=nil
    s.light=s.light+1
    if s.light==16 then s.phase="wait" end
  elseif s.phase=="wait" then
    s.tick=s.tick+1
    if s.dismiss or s.tick>900 then s.phase,s.dismiss="fadeOut",nil end
  elseif s.phase=="fadeOut" then
    s.light=s.light-1
    return s.light==0
  end
  return false
end

function View.update(g,dt)
  local s=g.credits
  if s.error then return nil,s.error end
  if dt<=0 then return false end
  if s.part=="demo" then return require("src.core.game5.CreditsDemo").update(g,dt) end
  if s.part=="end" then return ending(s) end
  return roll(s,dt)
end

local format = {
  {"VertexPosition","float",3}, {"VertexTexCoord","float",2}, {"VertexColor","byte",4},
}
-- Camera setup at +0x910 uses the half-angle sine/cosine pair 1398/3850
-- and a 1..1024 depth interval. LCD coordinates stay in DS pixels.
local shader = [[
  #ifdef VERTEX
  uniform vec3 eye, rightAxis, upAxis, backAxis;
  vec4 position(mat4 tp, vec4 v) {
    vec3 p = v.xyz-eye;
    vec2 screen = vec2(dot(p,rightAxis), -dot(p,upAxis));
    float d = -dot(p,backAxis);
    vec4 clip = tp*vec4(vec2(128.0,96.0)*d+screen*(96.0*3850.0/1398.0),0.0,d);
    clip.z = (1025.0*d-2048.0)/1023.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec4 c = Texel(tex,uv)*tint;
    if (c.a < 0.01) discard;
    return c;
  }
  #endif
]]

local function camera(s)
  local poses,move=s.data.cameras,s.queue[1]
  local function vector(name)
    local a=poses[s.camera][name]
    if not move then return a end
    local b,t=poses[move.target][name],move.elapsed/move.duration
    return {a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t,a[3]+(b[3]-a[3])*t}
  end
  local eye,target=vector("eye"),vector("target")
  local x,y,z=eye[1]-target[1],eye[2]-target[2],eye[3]-target[3]
  local d,h=math.sqrt(x*x+y*y+z*z),math.sqrt(x*x+z*z)
  s.shader:send("eye",eye)
  s.shader:send("rightAxis",{z/h,0,-x/h})
  s.shader:send("upAxis",{-x*y/(h*d),h/d,-z*y/(h*d)})
  s.shader:send("backAxis",{x/d,y/d,z/d})
end

local function background(s)
  local lg,data=love.graphics,s.data
  local model,set=data.model,data.textures
  local tick=s.frame%data.joints.frames
  local image=require("src.core.game5.field.Scene").image
  if not s.shader then s.shader=lg.newShader(shader) end
  camera(s)
  for i=0,model.count-1 do model:pose(i,data.joints:sample(tick,i,model.nodes[i].bind)) end
  local parts=model:skin()
  lg.setShader(s.shader)
  local brightness=min(16,floor(s.frame/16))/16
  for pass=1,2 do
    lg.setDepthMode("lequal",pass==1)
    for i,p in ipairs(parts) do
      local pattern=data.pattern:sample(tick,p.material)
      local tex=set.textures[pattern.texture or p.texture]
      local translucent=p.alpha<1 or tex.format==1 or tex.format==6
      if translucent==(pass==2) then
        local mesh=s.meshes[i]
        if not mesh then
          mesh=lg.newMesh(format,p.vertices,"triangles","stream")
          s.meshes[i]=mesh
        else mesh:setVertices(p.vertices) end
        local pal=set.palettes[pattern.palette or p.palette]
        mesh:setTexture(image(s.cache,tex,pal,p.wrap))
        lg.setMeshCullMode(p.faces==2 and "back" or p.faces==1 and "front" or "none")
        lg.setColor(brightness,brightness,brightness,p.alpha)
        lg.draw(mesh)
      end
    end
  end
  lg.setMeshCullMode("none")
  lg.setDepthMode()
  lg.setShader()
end

local function screen(g,index)
  local s,lg=g.credits,love.graphics
  if s.part=="demo" then return require("src.core.game5.CreditsDemo").draw(g,index) end
  if s.part=="end" then
    if index==2 then return end
    s.image=s.image or Art.screen(g.cart,"a/2/2/0",3,5,2,{opaque=true})
    lg.setColor(1,1,1,s.light/16)
    lg.draw(s.image)
    return
  end
  if s.phase=="logo" then
    if index==2 or s.light==0 then return end
    s.logo=s.logo or Art.screen(g.cart,"a/0/2/6",0,1,2)
    local scale=1/math.max(1,(s.tick<49 and 8 or 9)-s.light/2)
    lg.setColor(1,1,1,s.light/16)
    lg.draw(s.logo,128,96,0,scale,scale,128,96)
    return
  end
  if s.frame and index==1 then background(s) end
  local offset=index==1 and 0 or 200
  for _,item in ipairs(s.lines) do
    local r,y=item.row,item.y-offset
    local font=s.data.fonts[r.font]
    if y<192 and y+font.h>0 then
      local style=s.styles[r.color]
      style.align=r.align
      style.color[4],style.shadow[4]=s.light/16,s.light/16
      font:draw(r.text,r.x,y,style)
    end
  end
  if s.phase=="wipe" then
    lg.setColor(0,0,0,min(1,s.tick/6))
    lg.rectangle("fill",0,0,256,192)
  end
end

local function draw(g,index)
  local lg=love.graphics
  if index or g.credits.part=="end" then return screen(g,index or 1) end
  -- In one-screen mode fit both LCDs in a single native-resolution column.
  lg.translate(64,0)
  lg.scale(0.5,0.5)
  for i=1,2 do
    local x,y=lg.transformPoint(0,0)
    local right,bottom=lg.transformPoint(256,192)
    lg.setScissor(x,y,right-x,bottom-y)
    screen(g,i)
    lg.translate(0,192)
  end
end

function View.draw(g,index)
  if g.credits.error then return end
  love.graphics.push("all")
  local ok,err=pcall(draw,g,index)
  love.graphics.pop()
  if not ok then g.credits.error=tostring(err) end
end

function View.release(s)
  if not s or s.released then return end
  s.released=true
  if s.part=="demo" then return require("src.core.game5.CreditsDemo").release(s) end
  if s.audio then s.audio:stopMusic() end
  if s.logo then s.logo:release() end
  if s.image then s.image:release() end
  if s.shader then s.shader:release() end
  if s.cache then
    for _,mesh in pairs(s.meshes) do mesh:release() end
    for _,image in pairs(s.cache.images) do image:release() end
  end
  s.meshes,s.cache,s.shader,s.image,s.logo=nil,nil,nil,nil,nil
  s.data,s.lines,s.audio=nil,nil,nil
end

return View
