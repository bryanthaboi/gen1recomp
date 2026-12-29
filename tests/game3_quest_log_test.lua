package.path='./?.lua;./?/init.lua;'..package.path
local Q=require('src.core.game3.quest_log')
local Json=require('src.link.Json')
local s={name='RED',map='FR_A',x=1,y=2,party={},flags={},money=3000}
local function frame(x) return {x=x,y=32,actors={{id=255,x=x,y=32,graphicsId=0,facing='right'}}} end
Q.record(s,'ArrivedInLocation',{[1]='PALLET TOWN'},frame(16))
for n=1,10 do Q.sample(s,frame(16+n),6) end
local saved=Q.export(s)
assert(#saved.scenes==1 and #saved.scenes[1].frames>1)
s.x=80
assert(saved.scenes[1].frames[1].x==16)
local restored=Q.restore(Json.decode(Json.encode(saved)))
local before=Json.encode(s)
local last={map='FR_A',frames={frame(16)},events={{key='SavedGameAtLocation',args={'X'},frame=1}}}
local p=assert(Q.playback(restored,last))
assert(p:current().map=='FR_A' and p:number()==1)
assert(p.fade==16,'a scene must start black')
local function settle(q) for _=1,40 do if q.done or not q.fadeStep then return end q:update({}) end error('fade never ended') end
p:update({a=true}); assert(p:current().map=='FR_A','input must wait for the fade in')
settle(p); assert(p.fade==0 and p:number()==1)
p:update({a=true}); assert(not p:isFinal(),'A must fade out before the next scene')
local peak=0
for _=1,40 do if p:isFinal() then break end p:update({}); peak=math.max(peak,p.fade) end
assert(p:isFinal() and peak==16,'the scene must change at full black')
settle(p); assert(not p.done)
p:update({b=true}); assert(p.done)
local two=Q.restore(Json.decode(Json.encode(saved)))
two.scenes[2]=Json.decode(Json.encode(two.scenes[1])); two.scenes[2].map='FR_B'
local skip=assert(Q.playback(two,last)); settle(skip)
skip:update({b=true}); assert(not skip.done and skip.skipped,'B must fade, not cut')
for _=1,40 do if skip:isFinal() then break end assert(skip:current().map=='FR_A'); skip:update({}) end
assert(skip:isFinal() and not skip.done,'B must land on the final scene')
settle(skip); assert(skip.done and skip.fade==0)
assert(Json.encode(s)==before,'playback changed live session')
for n=1,8 do s.map='FR_'..n; Q.record(s,'ArrivedInLocation',{[1]=tostring(n)},frame(n)) end
assert(#Q.export(s).scenes==4,'history must be bounded to four scenes')
assert(Q.restore(nil).version==1 and not Q.playback(Q.restore(nil)))
assert(#Q.restore({version=99,scenes={{}}}).scenes==0)
local copy=Q.export(s);copy.scenes[1].events[1].args[1]='CHANGED'
assert(Q.export(s).scenes[1].events[1].args[1]~='CHANGED','save aliases recorder')
for n=1,3000 do Q.sample(s,frame(n),6) end
local out=Q.export(s)
for _,scene in ipairs(out.scenes) do assert(#scene.frames<=Q.MAX_FRAMES and #scene.events<=Q.MAX_EVENTS) end
local a=assert(Q.playback(out)); for n=1,10000 do a:update({}) end;assert(a.done,'auto playback must finish')
local fat={x=500,y=500,actors={{id=255,x=500,y=500}}}
for n=1,60 do fat.actors[#fat.actors+1]={id=n,x=500+n*4,y=500+(n%3)*4} end
fat.actors[#fat.actors+1]={id=99,x=5000,y=5000}
local old={version=1,scenes={{map='FR_A',frames={fat},events={{key='ArrivedInLocation',args={'X'},frame=1}}}}}
local trimmed=Q.restore(old).scenes[1].frames[1].actors
assert(#trimmed<=Q.MAX_ACTORS and trimmed[1].id==255,'old saves must shed actor bloat')
for _,a in ipairs(trimmed) do assert(a.id~=99 and a.id~=60,'far actors must be dropped') end
print('PASS Quest Log history, persistence, limits, playback, skips and isolation')
