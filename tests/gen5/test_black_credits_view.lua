-- Isolated playback with a single preflight and no player or save service.
local path=os.getenv("BLACK_ROM")
if not path or path=="" then print("Black credits view skipped (set BLACK_ROM)") return end
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Credits=require("src.core.game5.Credits")
local View=require("src.core.game5.CreditsView")
local data=assert(Credits.load(cart))
local audio={}
function audio:play(id,immediate) assert(id==1016 and immediate) self.playing=true end
function audio:fadeMusic(level,ticks) assert(self.playing and level==0 and ticks==64) self.fading=true end
function audio:stopMusic() assert(self.playing) self.playing=false end
local g={audio=audio,cart=cart}
local function start(part)
  local s=assert(View.start(g,part,data))
  g.credits=s
  return s
end

local function advance(count)
  for i=1,count do
    local done,err=View.update(g,1/60)
    assert(done~=nil,err)
    assert(not done or i==count,"early completion")
    if done then return true end
  end
  return false
end

local s=start("credits")
assert(audio.playing and s.phase=="logo")
assert(not View.update(g,0) and s.tick==0)
assert(not advance(100) and s.light==16)
assert(not advance(130) and #s.lines==2 and s.lines[1].y==80 and s.lines[2].y==96)
local seen,paired,upper,lower={},false,false,false
local previous,camera=0,0
for _=1,9000 do
  assert(not advance(1))
  assert(s.row>=previous)
  previous=s.row
  if s.camera~=camera then
    assert(s.camera==camera+1)
    camera=s.camera
  end
  for i,item in ipairs(s.lines) do
    local id=item.row.id
    seen[id]=true
    if id==10 then
      if item.y==391 then lower=true end
      if item.y==191 then upper=true end
    end
    if item.row==data.rows[24] and not paired then
      local partner=s.lines[i-1]
      assert(partner.row==data.rows[23] and partner.y==item.y+2)
      paired=true
    end
  end
  if s.phase=="wipe" then break end
end
assert(s.row==430 and not s.scroll and #s.lines==0 and audio.fading)
assert(upper and lower and paired and camera==6 and not s.queue[1])
for i=0,343 do assert(seen[i],"missing row ID "..i) end
assert(not seen[344],"used the other lookup row")
assert(advance(128))
View.release(s)
View.release(s)
assert(not audio.playing and not s.data and not s.cache)

for _,timeout in ipairs({false,true}) do
  s=start("end")
  s.dismiss=true
  assert(not advance(15) and s.phase=="fadeIn" and s.light==15)
  s.dismiss=true
  assert(not advance(1) and s.phase=="wait" and not s.dismiss and s.tick==0)
  if timeout then
    assert(not advance(900) and s.phase=="wait" and s.tick==900)
  else
    s.dismiss=true
  end
  assert(not advance(1) and s.phase=="fadeOut" and s.light==16)
  assert(advance(16) and s.light==0)
  View.release(s)
end
s=start("end")
s.error="deferred failure"
local done,err=View.update(g,1/60)
assert(done==nil and err==s.error and s.tick==0)
View.release(s)
print("Black credits timeline, LCD handoff, six cameras, ending input, timeout and cleanup passed")
