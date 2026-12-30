-- HGSS pokegra stores two 80x80 frames side by side in a linear 4bpp
-- NCGR. The member order is documented in pokegra.mk. These frames don't
-- use the tile addressing of the overworld sprites.
local Species = require("src.core.game4.Species")
local DSArt = require("src.mods.DSArt")
local DSSprites = require("src.mods.DSSprites")
local Binary = require("src.import.gen5.Binary")
local Graphics = require("src.import.gen5.Graphics")
local Forms = require("src.core.game4.Forms")
local Motion = require("src.core.game4.battle.PortraitMotion")
local bxor = require("bit").bxor
local Portrait = {}
local cache = setmetatable({}, { __mode = "k" })
local floor, max = math.floor, math.max
local rate = 30
local function signed(n) return (n+128)%256-128 end

-- What to show for a Pokémon: its species, plus Species.FORM for each form after the
-- first, or the personality of a Spinda (see Forms.look). Every species below
-- can be such a number. All forms move alike.
function Portrait.of(mon)
  return Forms.look(mon.species,Forms.of(mon),mon.volatile and mon.volatile.spots or mon.pid)
end

local function resources(cart)
  if not cache[cart] then
    cache[cart]={images={},timings={},motions={},shadows={}}
  end
  return cache[cart]
end

-- Each facing contains a cry delay, transform script ID, start delay,
-- then ten four-byte cel records. Pokepic_RunAnimInternal runs before
-- drawing: the initial delay ticks immediately, later cels also get the
-- tick on which the controller advanced to them.
local function cels(r, at)
  local frames,loops,index = {},{},0
  for step=1,256 do
    if index>=10 then return frames end
    local p=at+4*index
    local nextCel,duration=signed(r.u8(p)),r.u8(p+1)
    if nextCel==-1 then return frames end
    if nextCel<0 then
      loops[index]=(loops[index] or 0)+1
      if loops[index]>=duration then
        loops[index],index=0,index+1
      else index=-2-nextCel end
    else
      assert(nextCel<=1,"Invalid battle portrait cel")
      local cel={frame=nextCel+1,x=signed(r.u8(p+2))}
      for _=1,duration+(step==1 and 0 or 1) do frames[#frames+1]=cel end
      index=index+1
    end
  end
  error("Unterminated battle portrait sequence")
end

local still = {frame=1,x=0,y=0,shadowX=0,sx=1,sy=1,rotation=0}
local fallback = {duration=0,cryDelay=8/rate,shadowHeight=0,shadowXOffset=0,shadowSize=0,
  cels={},motion={},delay=0}
local function optional(cart,path,index)
  -- Headless battle fixtures and older imports can lack animation archives.
  local ok,data=pcall(cart.member,cart,path,index)
  if ok and type(data)=="string" and #data>0 then return data end
end

function Portrait.timing(cart,species,back)
  if not cart or not cart.member then return fallback end
  local res=resources(cart)
  species=species%Species.FORM
  local id=species*2+(back and 1 or 0)
  if res.timings[id] then return res.timings[id] end
  if res.info==nil then
    local data=optional(cart,"a/1/8/0",0)
    res.info=data and Binary.reader(data) or false
  end
  local r,base=res.info,species*89
  if not r or base<0 or base+89>r.size then return fallback end
  local at=base+(back and 43 or 0)
  local cry,script,delay=r.u8(at),r.u8(at+1),r.u8(at+2)
  if script>=143 then script,delay=0,0 end
  if not res.motions[script] then
    local bytes=optional(cart,"a/0/9/0",script)
    res.motions[script]=bytes and Motion.compile(bytes) or {}
  end
  local frames,motion=cels(r,at+3),res.motions[script]
  local info={cels=frames,motion=motion,delay=delay,cryDelay=(cry==0 and 8 or cry)/rate,
    duration=max(#frames,delay+#motion)/rate,shadowHeight=signed(r.u8(base+86)),
    shadowXOffset=signed(r.u8(base+87)),shadowSize=r.u8(base+88)}
  res.timings[id]=info
  return info
end

local function tick(seconds) return floor((seconds or 0)*rate+1e-6)+1 end

function Portrait.frame(cart,species,back,seconds)
  local cel=Portrait.timing(cart,species,back).cels[tick(seconds)] or still
  return cel.frame,cel.x
end

-- Relative to the center of the unscaled sprite (including the static
-- species height adjustment). The DS rotates around the battler's pivot
-- while drawing the cel's offset and the shadow lift inside that rotation.
function Portrait.pose(cart,species,back,seconds)
  local info=Portrait.timing(cart,species,back)
  local i=tick(seconds)
  local cel,m=info.cels[i] or still,info.motion[i-info.delay]
  if not m then
    if cel==still then return still end
    return {frame=cel.frame,x=cel.x,y=0,shadowX=cel.x,sx=1,sy=1,rotation=0}
  end
  local lift=back and 0 or info.shadowHeight
  local dx,dy=cel.x-m.pivot+(m.width%2)*0.5,-lift+(m.height%2)*0.5
  local c,s=math.cos(m.rotation),math.sin(m.rotation)
  return {frame=cel.frame,x=m.x+m.pivot+dx*c-dy*s,y=m.y+lift+dx*s+dy*c,
    shadowX=m.x+cel.x,sx=m.width/80,sy=m.height/80,rotation=m.rotation,
    fade=m.fade,color=m.color}
end

local function blend(value,target,amount)
  local v=floor((value%32)*(16-amount)/16+(target%32)*amount/16)
  return v*8+floor(v/4)
end

-- RawChardata_PlaceSpindaSpots: four lists of dots, each moved by a byte of
-- the personality. The second frame, 80 dots to the right, is 14 further left.
local SPINDA=327
local spotTables={0xF5A9A,0xF5A30,0xF59C8,0xF5B84}
local function spots(cart,pid)
  local res=resources(cart)
  if not res.spots then
    res.spots={}
    for i,at in ipairs(spotTables) do
      local list,r={},Binary.reader(cart:tableAt("arm9",at,152))
      for j=0,75 do
        if r.u8(2*j)==0xff then break end
        list[#list+1]={r.u8(2*j)-8,r.u8(2*j+1)-8}
      end
      res.spots[i]=list
    end
  end
  local at={}
  for i,list in ipairs(res.spots) do
    local byte=floor(pid/256^(i-1))%256
    for _,dot in ipairs(list) do
      local n=(dot[2]+floor(byte/16))*160+dot[1]+byte%16
      at[n],at[n+66]=true,true
    end
  end
  return at
end

-- src/pokepic.c:1285
function Portrait.spotted(marks, at, color)
  return marks[at] and color>=1 and color<=3 and color+5 or color
end
Portrait.spots=spots

local function decode(chars, colors, fade, target, marks, ramp)
  local sections, r = Binary.sections(chars, "RGCN")
  local section = assert(sections.RAHC, "missing battle character data")
  local header = section.dataOffset
  assert(section.size >= 32 + 6400 and r.u32(header + 4) == 3
    and r.u32(header + 12) == 1 and r.u32(header + 16) == 6400,
    "invalid Johto sprite format")
  local palette = DSSprites.recolor(Graphics.nclr(colors), ramp)
  assert(palette.colorCount >= 16, "missing battle colors")
  local rgba = {}
  for i = 0, 15 do
    local c = palette.colors[i + 1]
    if fade and fade>0 then
      local v=palette.raw_colors[i+1]
      rgba[i]=string.char(blend(v,target,fade),blend(floor(v/32),floor(target/32),fade),
        blend(floor(v/1024),floor(target/1024),fade),c.a)
    else rgba[i] = string.char(c.r, c.g, c.b, c.a) end
  end

  -- UnscanPokepic_PtHGSS consumes only the low 16 bits of the running
  -- word mask. Reducing the multiplier keeps Lua's arithmetic exact.
  local pos = header + 24
  local mask = r.u16(pos)
  local frames = { {}, {} }
  for word = 0, 3199 do
    local pixels = bxor(r.u16(pos + word * 2), mask)
    mask = (mask * 0x4e6d + 0x6073) % 65536
    local frame = frames[word % 40 < 20 and 1 or 2]
    for n = 0, 3 do
      local c = pixels % 16
      if marks then c = Portrait.spotted(marks, word*4+n, c) end
      frame[#frame + 1] = rgba[c]
      pixels = math.floor(pixels / 16)
    end
  end
  return table.concat(frames[1]), table.concat(frames[2])
end

-- The first member in each pair is female. Single-sex species have
-- an empty member for the other sex in both the sprite and height banks.
local function facing(cart,path,base,back,female)
  local pair=base+(back and 0 or 2)
  local data=cart:member(path,pair+(female and 0 or 1))
  if #data==0 then data=cart:member(path,pair+(female and 1 or 0)) end
  return data
end

function Portrait.lift(cart,species,back,female)
  local member=Forms.height(species,back)
  if member then return cart:member("a/1/1/7",member):byte() end
  return facing(cart,"a/0/0/5",species%Species.FORM*4,back,female):byte()
end

-- Two palettes follow the pictures, the second one for shiny Pokémon.
function Portrait.decode(cart, species, back, female, fade, target, shiny, ramp)
  local member, colors = Forms.picture(species, back, shiny)
  if member then return decode(cart:member("a/1/1/4", member), cart:member("a/1/1/4", colors), fade, target, nil, ramp) end
  local base = species % Species.FORM * 6
  local marks = species%Species.FORM==SPINDA and not back and spots(cart,max(0,floor(species/Species.FORM)-1)) or nil
  return decode(facing(cart,"a/0/0/4",base,back,female),
    cart:member("a/0/0/4", base + (shiny and 5 or 4)),fade,target,marks,ramp)
end

local function image(w,h,pixels)
  local data=love.image.newImageData(w,h,"rgba8",pixels)
  local result=love.graphics.newImage(data)
  result:setFilter("nearest","nearest")
  data:release()
  return result
end

-- In blocks of that many dots, each in the color of its first one.
function Portrait.blocks(pixels, size)
  local rows={}
  for y=0,79 do
    local first=y-y%size
    if first<y then rows[y+1]=rows[first+1]
    else
      local row={}
      for x=0,79 do
        local at=4*(80*y+x-x%size)
        row[x+1]=pixels:sub(at+1,at+4)
      end
      rows[y+1]=table.concat(row)
    end
  end
  return table.concat(rows)
end

function Portrait.get(cart, species, back, frame, female, shiny, kind, mon)
  local pose = type(frame)=="table" and frame or nil
  local path, game = DSArt.sprite(species%Species.FORM, back, kind, mon, shiny)
  local own = path and DSArt.portrait(path, game)
  if own then return own[pose and pose.frame or frame or 1] end
  local fade = pose and pose.fade or 0
  local color = fade>0 and pose.color or 0
  local id = species * 8 + (shiny and 4 or 0) + (back and 2 or 0) + (female and 1 or 0)
  local sprites=resources(cart).images
  local mosaic = pose and pose.mosaic or 0
  if fade>0 then id=id.."/"..fade.."/"..color end
  if mosaic>0 then id=id..":"..mosaic end
  local ramp = DSSprites.monRamp(species%Species.FORM, shiny)
  if ramp then id=id.."/"..tostring(ramp) end
  local images = sprites[id]
  if not images then
    images = {}
    for i, pixels in ipairs({ Portrait.decode(cart, species, back, female, fade, color, shiny, ramp) }) do
      images[i] = image(80,80,mosaic>0 and Portrait.blocks(pixels,2*mosaic) or pixels)
    end
    sprites[id] = images
    -- One Spinda after another would fill the memory. The last 16 stay.
    if species%Species.FORM==SPINDA then
      local order=resources(cart).order or {}
      resources(cart).order=order
      order[#order+1]=id
      if #order>16 then sprites[table.remove(order,1)]=nil end
    end
  end
  return images[pose and pose.frame or frame or 1]
end

-- The Substitute doll is kept with the forms. Without a window only its
-- height is asked for.
function Portrait.dollLift(cart,back)
  return (optional(cart,"a/1/1/7",back and 134 or 135) or "\0"):byte()
end
function Portrait.doll(cart,back)
  local sprites=resources(cart).images
  local id=back and "doll back" or "doll"
  if not sprites[id] then
    sprites[id]=image(80,80,(decode(cart:member("a/1/1/4",back and 256 or 257),cart:member("a/1/1/4",258))))
  end
  return sprites[id]
end

-- sPokepicShadowUVParams maps sizes 1..3 to consecutive 64x16 strips
-- in the left half of a 160x80 image. Size zero suppresses the shadow.
function Portrait.shadow(cart,size,fade,color)
  if not size or size<1 or size>3 then return end
  local all=resources(cart).shadows
  fade=fade or 0
  local key=fade>0 and fade.."/"..color or 0
  all[key]=all[key] or {}
  local shadows=all[key]
  if not shadows[1] then
    local chars=optional(cart,"a/1/1/4",259)
    local colors=optional(cart,"a/1/1/4",260)
    if not (chars and colors) then return end
    local pixels=decode(chars,colors,fade,color)
    for i=1,3 do
      local rows={}
      for y=0,15 do
        local start=((i-1)*16+y)*80*4
        rows[y+1]=pixels:sub(start+1,start+64*4)
      end
      shadows[i]=image(64,16,table.concat(rows))
    end
  end
  return shadows[size]
end

return Portrait
