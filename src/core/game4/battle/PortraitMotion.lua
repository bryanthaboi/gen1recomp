-- Battle send-out transforms, a/0/9/0. Each script is a sequence of
-- signed words. Compile it once into the poses shown on successive
-- game ticks so a renderer can sample the animation at any time.
local Binary = require("src.import.gen5.Binary")
local Motion = {}
local floor = math.floor
local function trunc(x) return x < 0 and math.ceil(x) or floor(x) end

-- FX_SinIdx indexes a 4096-entry 1.12 table with the upper 12 angle bits.
local function wave(kind, angle, amplitude)
  local index = floor((angle%65536)/16) + (kind%2==1 and 1024 or 0)
  local s = floor(math.sin(index * math.pi/2048) * 4096 + 0.5)
  local v = floor(s * amplitude/4096)
  return kind >= 32 and -v or v
end

-- The four motion slots update in order. A new motion also runs its
-- first update on the tick it is allocated, including any initial delay.
local function advance(m, fields)
  if m.delay > 0 then m.delay=m.delay-1; return end
  local i, value = m.tick+1
  if m.kind == 26 or m.kind == 27 then
    local step = m.step*i
    if m.kind == 27 then step = trunc(step/m.duration) end
    value = wave(m.wave, m.angle+step, m.amount)
  elseif m.kind == 29 then
    value = trunc(i*m.amount/m.duration)
  else
    local delta = m.amount + m.accel*m.tick
    value = m.value + delta
    if m.kind == 30 then
      local limit = m.limit - (m.op==25 and m.base or 0)
      if (delta < 0 and value <= limit) or (delta >= 0 and value >= limit) then
        value,m.done = limit,true
      end
    end
  end
  m.tick,m.value = i,value
  if m.duration and i >= m.duration then m.done = true end
  if m.op == 25 then value = value + m.base
  elseif m.op == 26 then value = value + fields[m.target] end
  fields[m.target] = value
end

local function start(slots, fields, op, read)
  local m = {kind=op,op=read(),delay=read(),tick=0,value=0}
  if op <= 27 then m.wave=read() end
  -- Motion target IDs 35..39 refer to transform fields 10..14.
  m.target,m.amount = read()-25,read()
  m.base = assert(fields[m.target],"Invalid portrait motion target")
  if op <= 27 then
    m.step,m.angle,m.duration = read(),read(),read()
  elseif op == 29 then m.duration = read()
  elseif op == 30 then m.accel,m.limit = read(),read()
  else m.accel,m.duration = read(),read() end
  for i=1,4 do
    if not slots[i] or slots[i].done then
      slots[i] = m
      advance(m,fields)
      return
    end
  end
  error("Too many concurrent portrait motions")
end

function Motion.compile(bytes)
  local r, pc = Binary.reader(bytes),0
  local function read()
    pc = pc+4
    return r.s32(pc-4)
  end
  local poses,slots,vars = {},{},{[0]=0,0,0,0,0,0,0,0}
  local fields = {}
  for i=8,14 do fields[i]=0 end -- x, y, dx, dy, scale x/y, rotation
  local x,y,w,h,angle,pivot = 0,0,256,256,0,0
  local mode,delay,run,loop,count = 28,0,false
  local fade,waitFade,color,amount = nil,false,0,0
  local function operand(kind)
    local value = read()
    if kind==19 or kind==21 then return vars[value] end
    return value
  end
  local function position()
    x,y = fields[8]+fields[10],fields[9]+fields[11]
  end
  local function transform()
    w,h,angle = fields[12]+256,fields[13]+256,fields[14]
    if mode==29 or (mode==27 and fields[13]<0) then y=y-trunc(fields[13]/8) end
  end
  local function tick()
    if delay>0 then delay=delay-1; return end
    local active = false
    for i=1,4 do
      local m = slots[i]
      if m and not m.done then active=true; advance(m,fields) end
    end
    if run and active then position(); transform(); return end
    run = false
    if waitFade and fade then return end
    waitFade = false
    -- The original command interpreter also caps each tick at 256 commands.
    for _=1,256 do
      local op = read()
      if op==0 then return true
      elseif op==1 then return
      elseif op==3 then
        local kind,left = read(),vars[read()]
        local right = operand(kind)
        local expected,source,dest = read(),read(),read()
        local value = operand(source)
        local actual = left<right and 15 or left>right and 16 or 17
        if actual==expected then vars[dest]=value end
      elseif op==4 then vars[read()] = read()
      elseif op==6 or op==7 then
        local dest,kind,left = read(),read(),vars[read()]
        local right = operand(kind)
        vars[dest] = op==6 and left+right or left*right
      elseif op>=8 and op<=10 then
        local dest,k1,k2 = read(),read(),read()
        local left,right = operand(k1),operand(k2)
        if op==8 then vars[dest]=left-right
        elseif op==9 then vars[dest]=trunc(left/right)
        else vars[dest]=math.fmod(left,right) end
      elseif op==11 then count=read(); loop=pc
      elseif op==12 then
        count=count-1
        if count>0 then pc=loop end
      elseif op==15 or op==20 then
        local dest,kind = read(),read()
        local value,write = operand(kind),read()
        if op==15 then
          assert(dest==10,"Invalid portrait pivot")
          pivot = (write==23 and pivot or 0)+value
        else fields[dest] = (write==23 and fields[dest] or 0)+value end
      elseif op==16 then
        local dest,base = read(),vars[read()]
        local size,offset = operand(read()),operand(read())
        vars[dest] = wave(30,base+offset,size)
      elseif op==21 then position()
      elseif op==22 then transform()
      elseif op==23 then
        local var,target = read(),read()
        fields[target]=vars[var]
      elseif op==24 then run=true; position(); transform(); return
      elseif op==25 then mode=read()
      elseif op>=26 and op<=30 then start(slots,fields,op,read)
      elseif op==31 then delay=read(); return
      elseif op==32 then
        fade={current=read(),target=read(),period=read(),delay=0}
        color=read()
      elseif op==33 then
        if fade then waitFade=true; return end
      else error("Unknown portrait command "..op) end
    end
    error("Unterminated portrait commands")
  end
  for i=1,512 do
    if tick() then return poses end
    if fade then
      if fade.delay==0 then
        amount=fade.current
        if amount==fade.target then fade=nil
        else
          fade.current=amount+(amount<fade.target and 1 or -1)
          fade.delay=fade.period
        end
      else fade.delay=fade.delay-1 end
    end
    poses[i]={x=x,y=y,pivot=pivot,rotation=floor(angle/16)*math.pi/2048,
      width=floor(80*w/256),height=floor(80*h/256),fade=amount,color=color}
  end
  error("Unterminated portrait animation")
end

return Motion
