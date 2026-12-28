-- A disposable field save with C-Gear powered on, no custom backgrounds.
assert(home:match("/entralink%-skins") and os.getenv("BLACK_CONTINUE")=="1")
local Skins=require("src.core.game5.native.Skins")
local data=require("tests.black.skins_fixture")
local prefix=home.."/saves/pokeblack.sav"
local function read(path)
  local file=io.open(path,"rb")
  if not file then return end
  local s=file:read("*a")
  file:close()
  return s
end
local before=assert(read(prefix))
local function write(name,s)
  local file=assert(io.open(prefix..name,"wb"))
  assert(file:write(s))
  assert(file:close())
end
local function check(gear,dex)
  T(0,c.BLACK_DETAILS)
  local t=assert(core:inspect():match("skins [^\n]+"))
  print(t)
  assert(t==("skins %d %d"):format(gear,dex),t)
end
local function reload()
  assert(free())
  T(0,c.BLACK_LOAD)
  assert(f.save_status==3)
  F(540)
  assert(free())
end
local function openDex()
  P("X")
  F(78)
  tap(192,42)
  F(119)
  assert(f.overlay==212)
end
local function closeDex()
  P("X")
  F(175)
  assert(free())
end
local function redgreen(min)
  min=min or 248
  local n=0
  for i=0,256*192-1 do
    local offset=i*4
    local r,g,b=core.bottom[offset],core.bottom[offset+1],core.bottom[offset+2]
    -- The C-Gear blends these stripes with the dark frame behind the controls.
    if b<=16 and ((r>=min and g<=16) or (r<=16 and g>=min)) then n=n+1 end
  end
  print("Test colors",n)
  return n
end

assert(not read(prefix..".cgb") and not read(prefix..".pds"))
local gear=assert(Skins.prepare("gear",data.gear))
local dex=assert(Skins.prepare("dex",data.dex))
assert(gear==Skins.prepare("gear",gear) and dex==Skins.prepare("dex",dex))
assert(gear:sub(0x2001,0x2004)=="\160\160\161\160")
assert(Skins.prepare("dex",data.dex.."\1\0\0\0")==dex)
assert(not Skins.prepare("dex",data.dex.."\0\0\0\0"))
assert(not Skins.prepare("gear",string.rep("\0",0x2600)))
assert(not Skins.prepare("gear",data.gear:sub(1,-3).."\255\255"))
assert(not Skins.prepare("gear","\0"..gear:sub(2)))
assert(not Skins.prepare("dex",data.dex:sub(1,-2)))
F(555)
assert(free() and has(c.BLACK_CGEAR))
S("original-gear")
assert(redgreen(80)<2000)
openDex()
S("original-dex")
assert(redgreen()<2000)
closeDex()
write(".cgb",gear)
write(".pds",dex)
reload()
S("custom-gear")
assert(redgreen(80)>20000)
check(3,0)
openDex()
S("custom-dex")
check(3,3)
assert(redgreen()>30000)
closeDex()
write(".cgb","\0"..gear:sub(2))
write(".pds","\0"..dex:sub(2))
reload()
S("bad-checksum-gear")
assert(redgreen(80)<2000)
openDex()
S("bad-checksum")
check(-4,-4)
assert(redgreen()<2000)
closeDex()
assert(os.remove(prefix..".cgb"))
assert(os.remove(prefix..".pds"))
reload()
S("restored-gear")
assert(redgreen(80)<2000)
openDex()
S("restored-dex")
assert(redgreen()<2000)
check(0,0)
closeDex()
assert(before==read(prefix),"background overrides changed the save")
print("Local C-Gear and Pokédex graphics, validation and restore passed")
