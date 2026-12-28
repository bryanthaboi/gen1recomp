-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/portrait_test.lua
local T=require("tests.harness").suite("HeartGold battle portraits")
local Portrait=require("src.core.game4.battle.Portrait")
local Motion=require("src.core.game4.battle.PortraitMotion")

local function words(...)
  local out={}
  for _,v in ipairs({...}) do
    out[#out+1]=string.char(v%256,math.floor(v/256)%256,math.floor(v/65536)%256,math.floor(v/16777216)%256)
  end
  return table.concat(out)
end

local finish=string.char(255,0,0,0)
local front=string.char(0,5,1, 0,2,253,0, 1,1,2,0, 254,2,0,0)..finish:rep(7)
local back=string.char(3,5,0)..finish:rep(10)
local info=front..back..string.char(251,3,2)
local script=words(25,29, 29,24,0,35,6,3, 29,24,0,38,-32,2, 24,0)
local cart={member=function(_,path,id)
  if path=="a/1/8/0" and id==0 then return info end
  if path=="a/0/9/0" and id==5 then return script end
end}
local timing=Portrait.timing(cart,0,false)
T.eq(timing.cryDelay,8/30,"zero cry delay defaults to eight ticks")
T.eq(timing.shadowHeight,-5,"signed shadow lift")
T.eq(timing.shadowXOffset,3,"shadow position")
T.eq(timing.duration,9/30,"loop includes the cel transition tick")
T.eq(Portrait.timing(cart,0,true).cryDelay,3/30,"other facing uses its own timing")
local seq={}
for i=0,9 do seq[#seq+1]=Portrait.frame(cart,0,false,i/30) end
T.same(seq,{1,1,2,2,1,1,1,2,2,1},"cel loop followed by a resting frame")
local pose=Portrait.pose(cart,0,false,0)
T.eq(pose.x,-3,"signed cel offset before motion starts")
pose=Portrait.pose(cart,0,false,2/30)
T.eq(pose.x,6,"linear motion and cel offset combine")
T.eq(pose.y,4,"scale mode keeps the feet anchored")
T.eq(pose.sy,70/80,"affine height in 8.8 units")
T.eq(Portrait.pose(cart,0,false,12/30).x,0,"animation plays only once")
T.eq(Portrait.pose({},0,true,1).sx,1,"headless fallback without archives")
local motion=Motion.compile(words(11,2,26,24,0,30,36,7,16384,0,2,24,12,0))
T.eq(#motion,4,"motion loop")
T.check(motion[1].y==7 and motion[2].y==0 and motion[3].y==7,"sine motion starts on the allocation tick")
T.raises(function() Motion.compile(words(99)) end,"portrait command","reject unsupported opcode")

local path=os.getenv("HEARTGOLD_ROM")
if path and path~="" then
  local f=assert(io.open(path,"rb"))
  cart=require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local function at(species,back,tick) return Portrait.pose(cart,species,back,tick/30) end
  T.eq(at(16,false,1).frame,1,"Pidgey first cel")
  T.eq(at(16,false,2).frame,2,"Pidgey alternate cel")
  T.eq(at(16,false,11).frame,1,"Pidgey rests while its motion continues")
  T.eq(at(16,true,11).x,-4,"back cel uses an independent offset")
  T.eq(at(19,false,0).y,-4,"Rattata starts its hop")
  T.eq(at(152,false,0).sy,76/80,"Chikorita send-out scale")
  T.eq(Portrait.timing(cart,163,false).duration,24/30,"motion outlasts the Hoothoot cel loop")
  T.eq(Portrait.lift(cart,29,false),23,"female-only species uses its available height")
  for id=1,493 do
    for _,backView in ipairs({false,true}) do
      local t=Portrait.timing(cart,id,backView)
      assert(#t.motion>0 and t.duration>0)
      for i=0,math.ceil(t.duration*30) do
        local sample=at(id,backView,i)
        assert(sample.frame==1 or sample.frame==2)
        assert(sample.sx>0 and sample.sy>0 and math.abs(sample.x)<100 and math.abs(sample.y)<100)
      end
      local rest=Portrait.pose(cart,id,backView,t.duration)
      assert(rest.frame==1 and rest.x==0 and rest.y==0 and rest.rotation==0 and rest.sx==1 and rest.sy==1)
    end
  end
  for _,id in ipairs({16,19,29,152,155,158,161,163}) do
    for _,backView in ipairs({false,true}) do
      local a,b=Portrait.decode(cart,id,backView)
      assert(#a==80*80*4 and #b==#a and a~=b)
    end
  end
  local old=love
  local function image(w,h,_,pixels)
    return {w=w,h=h,pixels=pixels,setFilter=function() end,release=function() end}
  end
  love={graphics={newImage=function(data) return data end},image={newImageData=image}}
  local first=Portrait.get(cart,16,false,1)
  T.eq(Portrait.get(cart,16,false,at(16,false,0)),first,"numeric frame and pose reuse a texture")
  T.neq(Portrait.get(cart,16,false,at(16,false,2)),first,"alternate texture")
  local flashed
  for i=0,32 do
    local sample=at(26,false,i)
    if sample.fade==16 then flashed=Portrait.get(cart,26,false,sample); break end
  end
  T.check(flashed and flashed.pixels:find(string.char(255,255,0,255),1,true),"scripted palette flash")
  T.check(not Portrait.shadow(cart,0),"size zero suppresses the shadow")
  for size,coverage in ipairs({138,232,400}) do
    local shadow=Portrait.shadow(cart,size)
    local visible=0
    for i=4,#shadow.pixels,4 do if shadow.pixels:byte(i)>0 then visible=visible+1 end end
    T.check(shadow.w==64 and shadow.h==16 and visible==coverage,"shadow silhouette "..size)
  end
  love=old
end
T.finish()
