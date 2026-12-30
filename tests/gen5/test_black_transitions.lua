local T=require("tests.harness").suite("Black transitions")
local Scenes=require("src.core.game5.Scenes")
local Gift=require("src.core.game5.Gift")
local Encounter=require("src.core.game5.Encounter")
local Menu=require("src.core.game5.Menu")

local g={time=0,mode="field"}
local advances=0
local script=coroutine.create(function()
  Scenes.cover(g,"field",8)
  advances=advances+1
  Scenes.reveal(g,8)
  g.mode="dialogue"
end)
function g:resume() assert(coroutine.resume(script)) end
g:resume()
T.eq(g.mode,"fade","suspend before warp")
T.eq(g.cover.view,"field","retain the old view")
for i=0,8 do
  g.time=i/60
  Scenes.update(g,1/60)
  T.eq(select(2,Scenes.brightness(g)),i/8,"outgoing brightness")
end
T.eq(advances,1,"swap only under full cover")
T.eq(g.mode,"dialogue","next script controls input")
for i=0,8 do
  g.time=(8+i)/60
  T.eq(select(2,Scenes.brightness(g)),1-i/8,"incoming brightness")
end
g.blackHold=true
T.eq(select(2,Scenes.brightness(g)),1,"hold during the healing fanfare")

local menu=Menu.new()
menu.openAt=5
for tick=0,4 do
  T.eq(menu:scroll(5+tick/60),math.max(0,192-tick*64),"lower LCD scroll")
end
menu.openAt,menu.closeAt=nil,10
for tick=0,4 do
  T.eq(menu:scroll(10+tick/60),math.min(192,tick*64),"lower LCD exit")
end

for i,slot in ipairs({{53,73,90,83,66,96},{128,68,128,81,128,66},{202,73,165,83,189,96}}) do
  local x,y,scale,alpha=Gift.pose(i,0)
  T.check(x==slot[1] and y==slot[2] and scale==0.5 and alpha==0,"silhouette")
  local _,peak=Gift.pose(i,2)
  T.check(peak<y-20,"first jump")
  for tick=4,12 do
    x,y,scale=Gift.pose(i,tick)
    T.check(x==slot[3] and y==slot[4] and scale==0.75,"intermediate hold")
  end
  _,peak=Gift.pose(i,14)
  T.check(peak<y-20,"second jump")
  x,y,scale,alpha=Gift.pose(i,16)
  T.check(x==128 and y==94 and scale==1 and alpha==1,"arrive at spotlight")
  T.eq(Gift.touch(slot[5],slot[6]),i,"touch circle")
  T.eq(Gift.camera(i,18),Gift.camera(i,nil,0),"cancel starts on close-up")
  T.eq(Gift.camera(i,nil,18),39,"cancel returns to all three balls")
  T.eq(Gift.camera(i,nil,nil,60),100+60*(i-1),"chosen ball push")
end
T.eq(Gift.touch(128,176),"pick","task-menu tap")
T.eq(Gift.touch(105,119),nil,"between balls")
local function level(scene,tick,lower) return select(2,Encounter.phase(scene,tick,lower)) end
local grass={length=30,rampAt=10,rampStep=4}
for _,tick in ipairs({8,24}) do
  T.eq(level(grass,tick,false),1,"two encounter flashes")
  T.eq(level(grass,tick,true),0,"lower panel unaffected")
end
T.eq(Encounter.phase(grass,32),nil,"hold the field for capture")
T.eq(Encounter.phase(grass,44),0,"captured view starts undistorted")
T.eq(Encounter.phase(grass,64),10,"one model frame every two ticks")
T.eq(level(grass,94,true),1,"both screens finish white")
local rival={cutin=true,record=13,length=111}
for _,tick in ipairs({8,24,52}) do
  T.eq(level(rival,tick),1,"upper screen flash before the name cut-in")
end
T.eq(Encounter.phase(rival,78),0,"models start after the white hold")
T.eq(Encounter.phase(rival,154),38,"silhouette gives way to portraits and names")
T.eq(level(rival,304),1,"both screens covered before the camera sweep")
T.eq(level(rival,387),1,"hold black until the battle opens")
local water=Encounter.ripple(2)
T.eq(water[412],-0x400,"a drop falls in the middle")
water=Encounter.ripple(3)
T.same({water[411],water[413],water[379],water[445]},{-256,-256,-256,-256},"the drop spreads")
water=Encounter.ripple(40)
T.eq(water[0],0,"the border of the water is still")
local hold={time=0}
local fade=coroutine.create(function()
  Scenes.cover(hold,"battle",16,false,118)
  hold.mode="field"
end)
function hold:resume() assert(coroutine.resume(fade)) end
hold:resume()
for tick=1,134 do
  hold.time=tick/60
  Scenes.update(hold,1/60)
  if tick<134 then T.eq(select(2,Scenes.brightness(hold)),math.min(1,tick/16),"battle exit fade and hold") end
end
T.eq(hold.mode,"field","release field after blackout")
T.finish()
