-- Interactive QA runner for the real cartridge core. In a muted OrbStack guest
-- set BLACK_ROM and POKEPORT_BLACK_RUNTIME, then run luajit tests/black/play.lua
-- <test-name>. Nothing runs in the player's save directory. A command file as
-- the second argument makes a reproducible scenario (or use Lua on stdin).
assert(jit.os~="OSX","Run Black QA via scripts/heartgold-orb in a muted OrbStack guest.")
local ffi=require("ffi")
local bit=require("bit")
local Client=require("src.core.game5.native.Client")
local Walk=require("src.core.game5.native.Walk")
local C=Client.bind()
local name=assert(arg[1],"required: test name")
assert(name:match("^[%w_%-]+$"),"unsafe test name")
local root=os.getenv("BLACK_QA_ROOT") or assert(io.popen("pwd")):read("*l").."/.build/black-full/qa"
assert(not root:find("'",1,true))
local home=root.."/"..name
os.execute("mkdir -p '"..home.."'")
local runtime=assert(Client.locate(),"set POKEPORT_BLACK_RUNTIME")
runtime.profile=home
runtime.data=os.getenv("BLACK_DATA_ROOT") or root.."/extract"
runtime.log=home.."/runtime.log"
runtime.resume=os.getenv("BLACK_CONTINUE")=="1"
local manifest=io.open(runtime.data.."/eidos_manifest.json","rb")
if manifest then manifest:close() else runtime.rom=assert(os.getenv("BLACK_ROM")) end
local core=Client.new(runtime)
local host={native=core}
local peer
local partner=os.getenv("BLACK_PARTNER")
if partner then
  assert(partner:match("^[%w_%-]+$") and partner~=name)
  local other=assert(Client.locate())
  other.profile,other.data=root.."/"..partner,runtime.data
  other.log=other.profile.."/runtime.log"
  other.resume=true
  peer=Client.new(other)
end
io.stdout:setvbuf("no")
local inputs=assert(io.open(home.."/inputs.log","a"))
inputs:setvbuf("line")
local req,frame=core.input,core.frame
local dirs={[0]="U","D","L","R"}
local pad={A=1,B=2,Select=4,Start=8,R=16,L=32,U=64,D=128,RB=256,LB=512,X=1024,Y=2048}
local function buttons(key)
  if type(key)=="number" then return key end
  local code=0
  for s in (key or ""):gmatch("[A-Za-z]+") do
    local mask=assert(pad[s],"No such key "..s)
    code=bit.bor(code,mask)
  end
  return code
end
local function has(mask) return bit.band(frame.flags,mask)~=0 end
local function free() return has(C.BLACK_FREE) and not has(C.BLACK_MOVING) end
local min,max=math.min,math.max
local peak,total=0,0
local runStart,elapsed=os.time(),0
local function tick(btn,flags,x,y)
  req.flags=flags or 0
  req.buttons=buttons(btn)
  req.touch_x,req.touch_y=x or 0,y or 0
  if x then req.flags=bit.bor(req.flags,C.BLACK_TOUCH) end
  if host.route then req.buttons=bit.bor(req.buttons,Walk.input(host,req,C)) end
  if peer then
    peer.input.flags,peer.input.buttons=0,0
    peer:link(core)
    core:link(peer)
    assert(peer:send())
  end
  assert(core:send())
  local ok,err=core:receive(30000)
  if not ok then error((err or "Timed out").." at frame "..tonumber(frame.frame)..", see "..runtime.log) end
  if peer then assert(peer:receive(30000)) end
  if host.route then Walk.after(host,C) end
  elapsed=elapsed+1
  if (req.buttons~=0 or x or bit.band(req.flags,C.BLACK_SAVE+C.BLACK_LOAD)~=0) then
    inputs:write(("%d %d %d %d %d\n"):format(frame.frame,req.buttons,req.flags,x or -1,y or -1))
  end
  total=total+frame.samples
  for i=0,2*frame.samples-1 do peak=max(peak,math.abs(core.sound[i])) end
  return frame
end

local function status()
  print(("f%d root=%d proc=%d/%d flags=%02x zone=%d map=%d pos=(%d,%d,%d) %s %s party=%d badges=%d money=%d bgm=%d pcm=%d/%d save=%d"):format(
      frame.frame,frame.root,frame.overlay,frame.sub,frame.flags,frame.zone,frame.map,frame.x,frame.z,frame.height,
      dirs[frame.direction] or "-",free() and "idle" or has(C.BLACK_BATTLE) and "battle" or has(C.BLACK_MOVING) and "moving" or "busy",
      frame.party,frame.badges,frame.money,frame.bgm,peak,total,frame.save_status))
  peak,total=0,0
end

-- Write the framebuffer verbatim as 256 x 384 PNG, including the two
-- screens in physical order. The LCD shows RGB regardless of alpha.
ffi.cdef[[
unsigned long crc32(unsigned long, const void *, unsigned int);
unsigned long compressBound(unsigned long);
int compress2(unsigned char *, unsigned long *, const unsigned char *, unsigned long, int);
]]
local zlib=ffi.load(jit.os=="Linux" and "libz.so.1" or "z")
local function be(n)
  return string.char(bit.band(bit.rshift(n,24),255),bit.band(bit.rshift(n,16),255),
    bit.band(bit.rshift(n,8),255),bit.band(n,255))
end
-- Scripted checkpoints still advance one video frame for their state
-- checks. Only encode one if the caller explicitly asked to see it.
local selected=os.getenv("BLACK_CAPTURE") or os.getenv("BLACK_INTRO_REVIEW")
local single=os.getenv("BLACK_SINGLE_SHOT")
local trace=os.getenv("BLACK_TRACE_TRANSITIONS")=="1"
local function wantsImage(label)
  return trace or (label and (label==selected or
    single and (label==single or label==single.."-crops")))
end
local function png(label,top,bottom)
  local bytes=769*384
  local pixels=ffi.new("uint8_t[?]",bytes)
  for y=0,383 do
    local screen=y<192 and (top or core.top) or (bottom or core.bottom)
    for x=0,255 do
      local a,b=1+y*769+3*x,4*((y%192)*256+x)
      pixels[a],pixels[a+1],pixels[a+2]=screen[b],screen[b+1],screen[b+2]
    end
  end
  -- An ad-hoc capture needs an immutable identity. Polling should call
  -- status(), not S(). Repeated requests for one picture do no disk I/O
  -- after the initial existence check and don't return a stale file name.
  local interactive=label==nil or label=="now"
  if interactive then
    label=("frame-%08x"):format(tonumber(zlib.crc32(0,pixels,bytes)))
    local seen=io.open(home.."/"..label..".png","rb")
    if seen then seen:close() return false end
  end
  local dest=home.."/"..label..".png"
  local n=ffi.new("unsigned long[1]",zlib.compressBound(bytes))
  local data=ffi.new("uint8_t[?]",n[0])
  assert(zlib.compress2(data,n,pixels,bytes,2)==0)
  local file=assert(io.open(dest,"wb"))
  local function chunk(id,s)
    local crc=tonumber(zlib.crc32(0,id..s,4+#s))
    file:write(be(#s)..id..s..be(crc))
  end
  file:write("\137PNG\r\n\26\n")
  chunk("IHDR",be(256)..be(384).."\8\2\0\0\0")
  chunk("IDAT",ffi.string(data,n[0]))
  chunk("IEND","")
  file:close()
  if interactive then print("Captured",label,frame.frame) end
  return true
end

local function snapshot(label,top,bottom,manual)
  assert(label==nil or label:match("^[%w_%-]+$"))
  assert(frame.video==C.BLACK_SCREEN,"requires a rendered frame")
  if not manual and not wantsImage(label) then return false end
  return png(label,top,bottom)
end
local function shot(label,btn,flags,manual)
  tick(btn,bit.bor(C.BLACK_VIDEO,flags or 0))
  snapshot(label,nil,nil,manual)
  status()
end
local function step(n,key)
  for _=1,n do tick(key) end
end
local function press(keys,hold,wait)
  for key in keys:gmatch("[^ ,]+") do step(hold or 4,key) step(wait or 12) end
end
local function tap(x,y,hold,wait)
  for _=1,hold or 5 do tick(0,0,x,y) end
  step(wait or 12)
end
local function inspect(filter)
  tick(0,C.BLACK_INSPECT+C.BLACK_DETAILS)
  status()
  local s=core:inspect()
  for line in s:gmatch("[^\n]+") do
    if not filter or line:lower():find(filter:lower()) or line:match("^party") then print(line) end
  end
end
local function detail(filter)
  tick(0,C.BLACK_DETAILS)
  for line in core:inspect():gmatch("[^\n]+") do
    if not filter or line:find(filter) then print(line) end
  end
end
local function mash(n,key,every,stop)
  every=every or 16
  for i=0,n-1 do
    tick(i%every<4 and (key or "A") or 0)
    if stop and stop() then return true end
  end
end
local function auto(n)
  local idle=0
  return mash(n or 2400,"A",16,function()
    idle=free() and (idle+1) or 0
    return idle>=4
  end)
end
local function walk(x,z,kind,id,h)
  assert(free(),"not ready for movement")
  local r={x=x,z=z,h=h or frame.height,map=frame.map,zone=frame.zone,kind=kind or 0,
    id=id,use=kind==1,age=0}
  host.route=r
  local moved=0
  for i=1,9000 do
    tick()
    if not host.route then break end
    if frame.path_length>0 then moved=moved+1 end
  end
  host.route=nil
  step(4)
  print(("walk %d steps to %d,%d: now %d,%d zone=%d"):format(moved,x,z,frame.x,frame.z,frame.zone))
end
local function obj(id,use)
  tick(0,C.BLACK_INSPECT)
  local kind,x,z,h=core:inspect():match("object "..id.." (%d+) (%-?%d+) (%-?%d+) (%-?%d+)")
  assert(x,"no such object")
  walk(tonumber(x),tonumber(z),2,id,tonumber(h))
  if free() and use~=false and tonumber(kind)>1 then press("A") end
end
local function save()
  assert(free(),"not in the field")
  tick(0,C.BLACK_SAVE)
  for _=1,3000 do
    if frame.save_status~=1 then break end
    tick()
  end
  status()
  assert(frame.save_status==2,"save failed")
  step(20)
end
local function camera()
  local v={}
  for i=0,15 do v[#v+1]=("%.4g"):format(frame.camera[i]) end
  print(table.concat(v,","))
  print("player",Walk.project(frame,frame.x,frame.z))
end
local function swap()
  assert(peer and not host.route)
  core,peer=peer,core
  req,frame=core.input,core.frame
  host.native=core
  _G.core,_G.r,_G.f,_G.peer=core,req,frame,peer
end
local function radio()
  for _,instance in ipairs({core,peer}) do
    local v=instance.frame
    print(("radio %s state=%d tx=%d rx=%d parents=%d children=%d drops=%d zone=%d"):format(
      instance.paths.profile:match("[^/]+$"),v.radio_state,v.radio_sent,v.radio_heard,
      v.radio_parents,v.radio_children,v.radio_dropped,v.zone))
  end
end
local export={f=frame,r=req,c=C,T=tick,F=step,P=press,M=mash,S=shot,snapshot=snapshot,I=inspect,D=detail,
  tap=tap,free=free,has=has,auto=auto,go=walk,obj=obj,save=save,cam=camera,
  status=status,host=host,home=home,core=core,Walk=Walk,bit=bit,swap=swap,radio=radio,peer=peer,
  wantsImage=wantsImage}
for key,value in pairs(export) do _G[key]=value end
inputs:write("# new session\n")
local function main()
  tick(0,C.BLACK_VIDEO)
  status()
  if arg[2] then return assert(loadfile(arg[2]))() end
  -- Only direct console requests opt in to an image. A scenario loaded
  -- with dofile still sees the normal quiet checkpoint functions in _G.
  local console=setmetatable({
    S=function(label,btn,flags) return shot(label,btn,flags,true) end,
    snapshot=function(label,top,bottom) return snapshot(label,top,bottom,true) end,
  },{__index=_G,__newindex=_G})
  print("Ready")
  for line in io.lines() do
    if line:match("^%s*quit%s*$") then break end
    local fn,msg=loadstring(line)
    if fn then
      local ok,err=pcall(setfenv(fn,console))
      if not ok then print("error",err) end
    else print("syntax",msg) end
    print("Ready")
  end
end
local ok,why=xpcall(main,debug.traceback)
core:close()
if peer then peer:close() end
inputs:close()
print(("Played %d frames in %ds"):format(elapsed,os.time()-runStart))
if not ok then error(why) end
