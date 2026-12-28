-- The player of move picture scripts (src/battle/battle_anim_system.c). A run
-- goes from the first tick to the last at once, without drawing, and keeps
-- what the screen shows at every tick; Draw.lua paints one of them.
--
-- A battler is 0 to 3: player, foe, then their partners. A type says where it
-- stands: 0 player, 1 foe, and in double battles 2 and 4 on the player's side,
-- 3 and 5 on the other. Nothing here may use the battle's random numbers.
local U=require("src.core.game4.battle.anim.Util")
local Binary=require("src.import.gen5.Binary")
local Sprites=require("src.core.game4.battle.anim.Sprites")
local Spl=require("src.core.game4.battle.anim.Spl")
local System={}
System.__index=System
local floor,abs,min=math.floor,math.abs,math.min
local s16,s8=U.s16,U.s8
local OVERLAY=7
-- A script that is still running after this many ticks is broken.
local LIMIT=1500

-- ------- tables beside the program's code

local cache=setmetatable({},{__mode="k"})
function System.words(cart,offset,size,kind)
  local tables=cache[cart]
  if not tables then tables={};cache[cart]=tables end
  local key=offset..(kind or "s32")
  if not tables[key] then
    local r,out,width=Binary.reader(cart:tableAt(OVERLAY,offset,size)),{},4
    kind=kind or "s32"
    if kind=="u8" then width=1 elseif kind=="s16" or kind=="u16" then width=2 end
    for i=0,size/width-1 do out[i]=r[kind](i*width) end
    tables[key]=out
  end
  return tables[key]
end
function System:table(offset,size,kind) return System.words(self.cart,offset,size,kind) end

local function script(cart,path,id)
  local r,out=Binary.reader(cart:member(path,id)),{}
  for i=0,floor(r.size/4)-1 do out[i]=r.s32(i*4) end
  return out
end

-- ------- tasks: by priority, then age; a new one first runs on the next tick

local function insert(self,task)
  local tasks,at=self.tasks,#self.tasks+1
  while at>1 and tasks[at-1].priority>task.priority do at=at-1 end
  table.insert(tasks,at,task)
  task.born=self.tick
  return task
end
-- run returns true when it is finished. Scripts wait for counted tasks only.
function System:task(run,priority,kind)
  if kind~="free" then
    kind=kind or "count"
    self[kind]=self[kind]+1
  end
  return insert(self,{run=run,priority=priority or 1100,kind=kind})
end
function System:free(run,priority) return self:task(run,priority,"free") end
function System:finish(task)
  if task.dead then return end
  task.dead=true
  if task.kind~="free" and self[task.kind]>0 then self[task.kind]=self[task.kind]-1 end
end
-- Runs once at once, and again from the next tick on.
function System:taskNow(run,priority)
  local task=self:task(run,priority)
  if run(self,task) then self:finish(task) end
end
-- A task of stages. A stage returns true to go on, a number to go to that
-- stage, or "next" to go on within the tick. after runs behind each stage and
-- last on the tick that follows them all.
function System:stages(list,after,last,priority)
  local at=1
  return self:task(function()
    while true do
      local stage=list[at]
      if not stage then if last then last() end return true end
      local go=stage()
      if go=="next" then at=at+1
      else
        if go==true then at=at+1 elseif go then at=go end
        break
      end
    end
    if after then after(at) end
  end,priority)
end
local function runTasks(self)
  local now={}
  for i,task in ipairs(self.tasks) do now[i]=task end
  for _,task in ipairs(now) do
    if not task.dead and task.born<self.tick and task.run(self,task) then self:finish(task) end
  end
  for i=#self.tasks,1,-1 do
    if self.tasks[i].dead then table.remove(self.tasks,i) end
  end
end

-- ------- who stands where

function System:enemy(battler) return self.types[battler]%2==1 end
function System:sign(battler) return self:enemy(battler) and -1 or 1 end
function System:partner(battler)
  local type=self.types[battler]
  if not type then return battler end
  if type<2 then return type end
  for i=0,3 do if i~=battler and self.types[i] and self.types[i]%2==type%2 then return i end end
  return battler
end
local opposing={[0]=1,0,3,2,5,4}
function System:opponent(battler)
  local type=self.types[battler]
  for i=0,3 do if self.types[i]==opposing[type] then return i end end
  -- The one across has fallen. Its partner is still there.
  for i=0,3 do if self.types[i] and self.types[i]%2~=type%2 then return i end end
  return 0
end
function System:battler(role)
  if role==0 then return self.attacker end
  if role==1 then return self.defender end
  if role==2 then return self:partner(self.attacker) end
  if role==3 then return self:partner(self.defender) end
  -- 4 to 7: first and second place of either side.
  for i=0,3 do
    local type=self.types[i]
    if role==4 and (type==0 or type==2) or role==5 and (type==1 or type==3)
      or role==6 and type==4 or role==7 and type==5 then return i end
  end
  return 0
end
-- Where a battler's effects belong on the screen.
function System:coord(battler)
  local at=self.screen
  local index=((self.double and 6 or 0)+self.types[battler])*2
  return at[index],at[index+1]
end
-- Where pictures of a type stand, without their height.
function System:typePosition(type)
  local at=self:table(0x1AA44,0x18,"s16")
  return at[type*2],at[type*2+1]
end
-- The battler a flag names; 0x800 more counts by place instead.
local slots={[2]={0,2},[4]={4,4},[8]={1,3},[16]={5,5}}
function System:named(role)
  if role>=0x800 then
    local wanted=slots[role-0x800] or slots[2]
    for i=0,3 do
      if self.types[i]==wanted[1] or self.types[i]==wanted[2] then return i end
    end
    return 0
  end
  role=role%256
  local battler=role<8 and self.attacker or self.defender
  if role==4 or role==16 then return self:partner(battler) end
  return battler
end
-- Empty rows under a battler's picture.
function System:height(battler) return self.battlers[battler].height or 0 end
-- Every picture the flags ask for, each with its place.
local function add(self,out,battler,skip)
  local pic=self.pics[battler]
  if pic and battler~=skip then
    out[#out+1]={pic=pic,battler=battler,x=pic.x,y=pic.y}
  end
end
local function has(flags,bit) return floor(flags/bit)%2==1 end
System.has=has
function System:pictures(flags)
  local out,a,d={},self.attacker,self.defender
  if has(flags,64) or has(flags,32) then
    local skip=not has(flags,64) and a or nil
    local foe=self:opponent(a)
    if not skip then add(self,out,a) end
    if self:partner(a)~=a or not skip then add(self,out,self:partner(a),skip) end
    add(self,out,foe,skip)
    local other=self:partner(foe)
    if not self.double or other~=foe then add(self,out,other,skip) end
    return out
  end
  if has(flags,2) then add(self,out,a) end
  if self.double and has(flags,4) then add(self,out,self:partner(a)) end
  if has(flags,8) then add(self,out,d) end
  if self.double and has(flags,16) then add(self,out,self:partner(d)) end
  return out
end
-- The battler copies made so far, one for each flag.
function System:copies(flags)
  local out={}
  for _,bit in ipairs({2,4,8,16}) do
    if has(flags,bit) then
      local sprite=self.copySprites[#out]
      out[#out+1]={sprite=sprite,x=sprite and sprite.x or 0,y=sprite and sprite.y or 0}
    end
  end
  return out
end

-- ------- battler pictures (src/pokepic.c)

local function newPic(battler,at)
  return {battler=battler,x=at.x,y=at.y,shadowH=at.shadowHeight or 0,xo=0,yo=0,w=256,h=256,
    rx=0,ry=0,rz=0,px=0,py=0,cx=0,cy=0,cw=0,ch=0,cropped=false,alpha=31,vanished=at.vanished or false,home={x=at.x,y=at.y},
    fade=0,color=0}
end
function System:fadePic(pic,from,to,delay,color)
  pic.fading,pic.from,pic.to,pic.wait,pic.delay,pic.target=true,from,to,0,delay,color
end
local function tickPic(pic)
  if not pic.fading then return end
  if pic.wait>0 then pic.wait=pic.wait-1 return end
  pic.wait=pic.delay
  pic.fade,pic.color=pic.from,pic.target
  if pic.from==pic.to then pic.fading=false
  else pic.from=pic.from+(pic.from<pic.to and 1 or -1) end
end
-- Only a part of a picture, without its size and turns or its shadow.
function System:cropPic(pic,x,y,w,h) pic.cropped,pic.cx,pic.cy,pic.cw,pic.ch=true,x,y,w,h end

-- ------- background palettes: the battle's (banks 0-7), the copied battler's
-- (8) and the move's (9)

local banks={battle=1,copy=256,move=512}
function System:blendBanks(mask,amount,color)
  for name,bit in pairs(banks) do
    if has(mask,bit) then
      local bank=self.palettes[name]
      bank.amount,bank.color,bank.gray=amount,color,false
    end
  end
end
local function stepFade(self)
  local f=self.fade
  if f.waited<f.wait then f.waited=f.waited+1 return end
  f.waited=0
  self:blendBanks(f.mask,f.cur,f.color)
  if f.cur==f.to then self.fade=nil
  elseif f.cur<f.to then f.cur=min(f.to,f.cur+f.step)
  else f.cur=math.max(f.to,f.cur-f.step) end
end
-- A negative wait takes bigger steps instead. The first step is immediate.
function System:fadeBanks(mask,wait,from,to,color)
  wait=s8(wait)
  self.fade={mask=mask,step=wait<0 and 2-wait or 2,wait=wait<0 and 0 or wait,cur=from,to=to,color=color}
  self.fade.waited=self.fade.wait
  local f=self.fade
  self:blendBanks(mask,from,color)
  if f.cur==f.to then self.fade=nil
  elseif f.cur<f.to then f.cur=min(f.to,f.cur+f.step)
  else f.cur=math.max(f.to,f.cur-f.step) end
  if not self.fadeTask then
    self.fadeTask=self:free(function()
      if self.fade then stepFade(self) end
      if not self.fade then self.fadeTask=nil return true end
    end,2^32-2)
  end
end
-- One stretch of a palette moved between two strengths, a step every delay ticks.
function System:paletteBlend(apply,delay,by,from,to,priority)
  local blend={active=true}
  local cur,timer=from,delay
  if from>=to then by=-by end
  blend.task=self:free(function()
    if not blend.active then return end
    timer=timer+1
    if timer<delay then return end
    timer=0
    apply(cur)
    if cur==to then blend.active=false return end
    cur=cur+by
    if by>0 and cur>to or by<=0 and cur<to then cur=to end
  end,priority)
  return blend
end

-- ------- what lies behind the battlers

-- Layer 3 is the scenery, layer 2 is free for effects. A layer shows "battle",
-- a move background or a battler's picture, moved by -x and -y. lines replaces
-- x for each row of the screen.
local function layer(priority) return {x=0,y=0,priority=priority,shown=true} end
function System:clearLayer2() self.bg2.image=nil end
function System:setBlend(over,eva,evb)
  self.blend={over=over,eva=min(16,eva),evb=min(16,evb)}
end

local function flips(self,work,arg)
  local value=work.args[arg]
  if value==2 then
    if self:enemy(self.attacker)==self:enemy(self.defender) then return self:enemy(self.defender) end
    return not self:enemy(self.defender)
  end
  return value~=0 and not self:enemy(self.defender)
end
local function loadBackground(self,work,id)
  local files=self:table(0x19128,0x49C)
  local bg=self.bg3
  local at=id*5
  bg.image={char=files[at],palette=files[at+1],screen=files[at+(flips(self,work,7) and 3 or 2)],id=id}
  local bank=self.palettes.move
  bank.amount,bank.gray,bank.cycle=0,false,nil
end
System.loadBackground=loadBackground
local function battleBackground(self)
  self.bg3.image="battle"
  local bank=self.palettes.battle
  bank.amount,bank.gray=0,false
end

local function stopEffects(self,kind)
  for _,effect in ipairs(self.effects) do
    if kind==5 or effect.kind==kind then effect.stop=true end
  end
end
local function register(self,effect,kind)
  effect.kind=kind
  self.effects[#self.effects+1]=effect
  return effect
end
local cycles={[0]=0,0,22,0,2,0,[7]=28,[11]=24,[14]=20,[17]=18,[19]=4,[22]=10,[28]=14,[29]=16,
  [44]=30,[52]=8,[53]=6,[57]=26,[58]=12}
local starters={
  [2]=function(self,work) -- keeps moving the scenery
    local args=self.args
    local e=register(self,{dx=args[0],dy=args[1],x=args[2],y=args[3]},1)
    if flips(self,work,6) then e.dx,e.dy,e.x,e.y=-e.dx,-e.dy,-e.x,-e.y end
    work.stopKind=1
    self:free(function()
      if e.stop then return true end
      e.x,e.y=e.x+e.dx,e.y+e.dy
      if e.dx~=0 then self.bg3.x=s16(e.x) end
      if e.dy~=0 then self.bg3.y=s16(e.y) end
    end,0x1001)
  end,
  [4]=function(_,work) work.stopKind=1 end,
  [32]=function(self,work) -- moves sixteen bands at different speeds
    local e=register(self,{},2)
    if not work.stopKind then work.stopKind=2 end
    local steps,by=self:table(0x18E00,0x20,"s16"),flips(self,work,6) and -1 or 1
    local count=0
    self:free(function()
      if e.stop then self.bg3.lines=nil return true end
      count=count+1
      local lines={}
      for i=0,191 do lines[i]=i<128 and s16(steps[floor(i/8)]*by*count) or 0 end
      self.bg3.lines=lines
    end,0x1000)
  end,
  [64]=function(_,work) if not work.stopKind then work.stopKind=2 end end,
  [128]=function(self,work) -- changes the colours in turn
    local e=register(self,{},3)
    if not work.stopKind then work.stopKind=3 end
    local member=cycles[work.bg] or 0
    local r=Binary.reader(require("src.core.game4.UiArt").member(self.cart,"a/0/0/9",member))
    local offsets,durations={},{}
    while r.u8(#offsets)~=0xFF do offsets[#offsets+1]=r.u8(#offsets) end
    while r.u16(0x80+2*#durations)~=0xFF98 do durations[#durations+1]=r.u16(0x80+2*#durations) end
    local index,timer=1,255
    self:free(function()
      if e.stop then return true end
      if timer<durations[index]-2 then timer=timer+1 return end
      local bank=self.palettes.move
      bank.cycle,bank.amount,bank.gray={member=member+1,offset=offsets[index]*16},0,false
      timer=0
      index=index>=#offsets and 1 or index+1
    end,0x1001)
  end,
  [256]=function(_,work) if not work.stopKind then work.stopKind=3 end end,
}
local effectBits={2,4,32,64,128,256}
local function startEffects(self,work)
  for _,bit in ipairs(effectBits) do
    if has(work.flags,bit) then starters[bit](self,work) end
  end
end
local function stopMarked(self,work) if work.stopKind then stopEffects(self,work.stopKind) end end
local function stepBlend(work,last)
  local done=0
  if work.eva<work.evaTo then work.eva=work.eva+2 else done=done+1 end
  if work.evb>work.evbTo then work.evb=work.evb-2 else done=done+1 end
  if done<2 then return false end
  work.eva,work.evb=work.evaTo+(last or 0),work.evbTo-(last or 0)
  return true
end

local switches={
  [0]=function(self,work) -- melt from the scenery into a background
    if work.step==0 then
      self.bg2.image,self.bg2.shown="battle",true
      self.bg2.priority,self.bg3.priority=3,3
      work.step=1
      return true
    end
    if work.step==1 then
      loadBackground(self,work,work.bg)
      self:setBlend(true,work.evb,work.eva)
      startEffects(self,work)
      work.step=2
    end
    local done=stepBlend(work)
    self:setBlend(true,work.evb,work.eva)
    return not done
  end,
  [1]=function(self,work) -- through black or white
    local color=work.white~=0 and 0x7FFF or 0
    if work.step==0 then
      self:fadeBanks(0xFF,work.wait,0,16,color)
      self:blendBanks(0x200,16,color)
      work.step=1
    end
    if work.step==1 then
      if self.fade then return true end
      loadBackground(self,work,work.bg)
      self:fadeBanks(0x200,work.wait,16,0,color)
      startEffects(self,work)
      self.switchState,work.step=2,2
      return true
    end
    return self.fade~=nil
  end,
  [2]=function(self,work) startEffects(self,work) return false end,
  [3]=function(self,work) -- melt back into the scenery
    if work.step==0 then
      self.bg2.shown=true
      self.bg3.priority,self.bg2.priority=3,1
      self:setBlend(true,work.eva,work.evb)
      startEffects(self,work)
      work.step=2
    end
    if work.step==2 then
      if stepBlend(work,2) then work.step=3 end
      self:setBlend(true,work.eva,work.evb)
      return true
    end
    if work.step==3 then
      stopMarked(self,work)
      self.bg3.x,self.bg3.y=0,0
      battleBackground(self)
      work.step=4
      return true
    end
    if work.step==4 then
      self:setBlend(false,16,16)
      self.bg2.shown,self.bg2.image,self.bg2.priority=false,nil,1
      work.step=5
      return true
    end
    return false
  end,
  [4]=function(self,work) -- back through black or white
    local color=work.white~=0 and 0x7FFF or 0
    if work.step==0 then
      startEffects(self,work)
      self:fadeBanks(0x200,work.restoreWait,0,16,color)
      self:blendBanks(0xFF,16,color)
      work.step=1
    end
    if work.step==1 then
      if self.fade then return true end
      stopMarked(self,work)
      battleBackground(self)
      self.bg3.x,self.bg3.y=0,0
      self:fadeBanks(0xFF,work.restoreWait,16,0,color)
      work.step=2
    end
    if self.fade then return true end
    self.switchState=2
    return false
  end,
  [5]=function(self,work) startEffects(self,work) stopMarked(self,work) return false end,
}
local function newSwitch(self)
  local args={}
  for i=0,9 do args[i]=self.args[i] end
  local work={args=args,step=0,wait=0,restoreWait=0,white=args[4]%256,eva=0,evb=31,evaTo=29,evbTo=2,flags=0,func=0,bg=0}
  if args[5]==1 then work.evaTo,work.evbTo=15,7
  elseif args[5]==2 then work.eva,work.evb=7,15 end
  self.switchState=1
  return work
end
local function startSwitch(self,work)
  self:free(function()
    if switches[work.func] and switches[work.func](self,work) then return end
    self.switchState=0
    return true
  end,1100)
end

-- ------- battler copies

-- Layer 2 or a sprite takes the place of a battler's picture.
local function picPlace(self,battler)
  local pic=self.pics[battler]
  if not pic then return 0,0 end
  return pic.x,pic.y-pic.shadowH
end
System.picPlace=picPlace
function System:stopFollow(slot)
  local task=self.follows[slot==4 and 5 or slot]
  if task then self:finish(task) end
  self.follows[slot==4 and 5 or slot]=nil
end

-- ------- sounds

-- Sounds pan towards the target's side.
local function pan(self,value)
  value=s8(value)
  local a,d=self:enemy(self.attacker),self:enemy(self.defender)
  if a and not d then return -value end
  if a==d then return a and abs(value) or -abs(value) end
  return value
end
function System:sound(id,at,kind)
  self.record.sounds[#self.record.sounds+1]={at=self.tick,id=id,pan=at,kind=kind}
  if kind==nil then
    local last=self.tick+self.length(id)
    self.playing[id]=last
  elseif kind=="stop" then self.playing[id]=nil end
end
function System:soundPlaying(id)
  if id then return (self.playing[id] or 0)>self.tick end
  for _,last in pairs(self.playing) do if last>self.tick then return true end end
  return false
end
local function sweep(self,id,from,to,by,interval)
  self:sound(id,from)
  local at,counter=from,0
  self:task(function()
    counter=counter+1
    if counter<=interval then return end
    counter,at=0,at+by
    local going=by~=0
    if from<to then going=going and at<to else going=going and at>to end
    self:sound(id,at,"pan")
    return not (going and self:soundPlaying(id))
  end,1100,"soundCount")
end

-- ------- script commands

local function word(self)
  local value=self.script[self.at]
  if not value then error("move picture script ran past its end") end
  self.at=self.at+1
  return value
end
local function jump(self) self.at=self.at+(self.script[self.at] or error("move picture jump")) end
local function maybe(self,yes) if yes then jump(self) else self.at=self.at+1 end end
-- Runs the command again on the next tick until ready.
local function wait(self,ready)
  self.delay=ready and 0 or 1
  if not ready then self.at=self.at-1 end
end
local function emitters(self)
  local count=0
  for _,ps in pairs(self.particles) do count=count+#ps.emitters end
  return count
end
local function arguments(self,count)
  for i=0,9 do self.args[i]=i<count and word(self) or 0 end
  for _=11,count do word(self) end
end
System.functions,System.spriteFunctions,System.placements={},{},{}

local function emitter(self,index,slot,resource,callback)
  local ps=assert(self.particles[index],"move picture without particles")
  self.current=index
  ps.perspective=self.perspective[index]
  if self.flipY[index] then ps.up=-ps.up end
  local made=ps:emit(resource)
  if made and System.placements[callback] then System.placements[callback](self,made) end
  -- One that removes itself is not handed on to the functions.
  self.emitterSlots[slot]=made and not made.res.selfEnd and made or nil
end
local function loadParticles(self,path,index,id)
  self.particles[index]=Spl.new(self.cart,path,id,self.random)
  self.delay,self.waiting=2,true
end

local commands
commands={
  [0]=function(self) self.delay,self.waiting=word(self),true end,
  function(self) wait(self,self.count==0) end,
  function(self)
    for i=1,3 do
      if not self.loops[i] then
        local count=word(self)
        self.loops[i]={left=count,at=self.at}
        return
      end
    end
  end,
  function(self)
    for i=3,1,-1 do
      local loop=self.loops[i]
      if loop then
        loop.left=loop.left-1
        if loop.left==0 then self.loops[i]=nil else self.at=loop.at end
        return
      end
    end
  end,
  function(self)
    self.at=self.at-1
    self.delay=1
    if not self.ending then self.ending=true return end
    if emitters(self)>0 or self.count>0 or self.soundCount>0 then self.soundWait=0 return end
    if self:soundPlaying() then
      self.soundWait=self.soundWait+1
      if self.soundWait<=90 then return end
    end
    self.active=false
  end,
  function(self) self:sound(word(self),0) end,
  [8]=function(self) word(self);word(self) end, -- blends the lower screen only
  [9]=function(self) self:setBlend(false,8,8) end,
  [10]=function(self)
    self.calls[#self.calls+1]=self.at+1
    jump(self)
  end,
  [11]=function(self) self.at=assert(table.remove(self.calls),"move picture return") end,
  [12]=function(self)
    local index=word(self)
    local value=word(self)
    if index<10 then self.args[index]=value end
  end,
  [13]=function(self)
    if self.variant%2==1 then self.at=self.at+1 end
    jump(self)
  end,
  [14]=function(self) maybe(self,word(self)==self.variant) end,
  [15]=jump,
  [16]=function(self)
    local work=newSwitch(self)
    work.bg=word(self)
    local value=word(self)%4294967296
    work.func,work.flags=value%65536,floor(value/65536)
    startSwitch(self,work)
  end,
  [17]=function(self)
    local param,value=word(self),s16(word(self))
    for _,e in ipairs(self.effects) do
      if e.kind==1 then e[param==0 and "dx" or param==1 and "dy" or "x"]=value break end
    end
  end,
  [18]=function(self)
    local work=newSwitch(self)
    work.bg=word(self)
    local value=word(self)%4294967296
    work.func,work.flags=value%65536+3,floor(value/65536)
    startSwitch(self,work)
  end,
  [19]=function(self) wait(self,self.switchState==2) end,
  [20]=function(self) wait(self,self.switchState==0) end,
  [21]=function(self) loadBackground(self,newSwitch(self),word(self)) end,
  [22]=function(self) local id=word(self) self:sound(id,pan(self,word(self))) end,
  [23]=function(self) self:sound(nil,pan(self,word(self)),"pan") end,
  [24]=function(self)
    local id,from,to,by=word(self),pan(self,word(self)),pan(self,word(self)),abs(s8(word(self)))
    sweep(self,id,from,to,from<to and by or from>to and -by or 0,word(self)%256)
  end,
  [25]=function(self)
    local id,at,interval,left=word(self),pan(self,word(self)),word(self)%256,word(self)%256
    local counter=interval
    self:task(function()
      counter=counter+1
      if counter<=interval then return end
      counter,left=0,left-1
      self:sound(id,at)
      return left==0
    end,1100,"soundCount")
  end,
  [26]=function(self)
    local id,at,left=word(self),pan(self,word(self)),word(self)%256
    self:task(function()
      left=left-1
      if left>=0 then return end
      self:sound(id,at)
      return true
    end,1100,"soundCount")
  end,
  [29]=function(self)
    local ready=self.soundCount==0
    if not ready then self.soundWait=0
    elseif self:soundPlaying() then
      self.soundWait=self.soundWait+1
      ready=self.soundWait>90
      if ready then self.playing={} end
    end
    if ready then self.soundWait=0 end
    wait(self,ready)
  end,
  [31]=function(self)
    local battler,follow=self:battler(word(self)),word(self)
    local bg=self.bg2
    local bank=self.palettes.copy
    bank.amount,bank.gray=0,false
    bg.image,bg.shown,bg.priority={battler=battler,pic=self.pics[battler] and self.pics[battler].image},true,1
    local function place()
      local x,y=picPlace(self,battler)
      bg.x,bg.y=40-x,40-y
    end
    place()
    if follow==1 then self.follows[5]=self:free(function() place() end,0x1001) end
  end,
  [32]=function(self) word(self);self:clearLayer2();self:stopFollow(4) end,
  [34]=function(self)
    local work=newSwitch(self)
    local ours,theirs=word(self),word(self)
    word(self)
    work.bg=self:enemy(self.defender) and ours or theirs
    startSwitch(self,work)
  end,
  [35]=function(self)
    local id,from,to,by=word(self),s8(word(self)),s8(word(self)),s8(word(self))
    sweep(self,id,from,to,by,word(self)%256)
  end,
  [36]=function(self)
    local id,from,to,by=word(self),pan(self,word(self)),pan(self,word(self)),pan(self,word(self))
    sweep(self,id,from,to,by,word(self)%256)
  end,
  [44]=function(self) self:sound(word(self),0,"stop") end,
  [45]=function(self)
    local id,count=word(self),word(self)
    arguments(self,count)
    -- Damage is counted from the first hit or shake of the target.
    if (id==36 or id==11 or id==18 or id==43 or id==48) and not self.record.hit then self.record.hit=self.tick end
    local run=System.functions[id]
    if run then run(self,self.args)
    elseif id~=0 then self.record.missing["function "..id]=true end
  end,
  [46]=function(self) emitter(self,word(self),0,word(self),word(self)) end,
  [47]=function(self) emitter(self,word(self),word(self),word(self),word(self)) end,
  [48]=function(self)
    local index,list=word(self),{}
    for i=1,6 do list[i]=word(self) end
    local pick=self:table(0x18EA8,0x90)[self.types[self.attacker]*6+self.types[self.defender]]
    emitter(self,index,0,list[pick] or list[1],word(self))
  end,
  [49]=function(self)
    local index,list=word(self),{}
    for i=1,4 do list[i]=word(self) end
    local pick=self:table(0x18F38,0x90)[self.types[self.attacker]*6+self.types[self.defender]]
    emitter(self,index,0,list[pick+1] or list[1],word(self))
  end,
  [50]=function(self) wait(self,emitters(self)==0) end,
  [51]=function(self) loadParticles(self,"a/0/2/9",word(self),word(self)) end,
  [52]=function(self) local index=word(self) word(self) loadParticles(self,"a/0/9/6",index,word(self)) end,
  [53]=function(self) self.particles[word(self)]=nil end,
  -- Read by the placement of the emitter made just before.
  [55]=function(self) self.at=self.at+1+self.script[self.at] end,
  [56]=function(self) self.managers.battler=true end,
  -- Copies made from one set of colours keep sharing it.
  [57]=function(self) self.copyColors[word(self)]={amount=0,color=0} end,
  [58]=function(self)
    local battler,follow,slot,colors=self:battler(word(self)),word(self),word(self),word(self)
    local pic=self.pics[battler]
    local x,y=picPlace(self,battler)
    local sprite=Sprites.battler(battler,pic and pic.image,x,y)
    local palette=self.copyColors[colors] or {}
    self.copyColors[colors],sprite.palette=palette,palette
    palette.amount,palette.color,palette.tone=0,0,nil
    self:addSprite("battler",sprite)
    sprite.shown=pic~=nil and not pic.vanished
    self.copySprites[slot]=sprite
    if follow==1 and pic then
      self.follows[slot]=self:free(function()
        sprite.x,sprite.y=picPlace(self,battler)
      end,0x1001)
    end
  end,
  [59]=function(self) self.managers.battler=nil end,
  [60]=function(self)
    local slot=word(self)
    if self.copySprites[slot] then self:removeSprite(self.copySprites[slot]) end
    self.copySprites[slot]=nil
  end,
  [61]=function(self) self:stopFollow(word(self)) end,
  [62]=function(self) local index=word(self) self.perspective[index]=word(self) end,
  [63]=function(self) local index=word(self) self.flipY[index]=word(self)~=0 end,
  [64]=function(self)
    if self:enemy(word(self)==0 and self.attacker or self.defender) then self.at=self.at+1 end
    jump(self)
  end,
  [65]=function(self)
    local mode,at,param=word(self),pan(self,word(self)),word(self)
    self.record.sounds[#self.record.sounds+1]={at=self.tick,id=mode,kind="cry",pan=at,param=param}
    self.cryEnd=self.tick+self.cryLength(mode)
  end,
  [66]=function(self)
    local ready=(self.cryEnd or 0)<=self.tick
    if ready then word(self) end
    wait(self,ready)
  end,
  [67]=function(self) for i=0,9 do self.args[i]=0 end end,
  [68]=function(self) self:changePic(word(self)) end,
  [69]=function(self) word(self) self:restorePic(self.attacker) end,
  [70]=function(self)
    self.at=self.at+self.weather
    jump(self)
  end,
  [71]=function(self) maybe(self,false) end,
  [72]=function(self) maybe(self,self:enemy(self.attacker)==self:enemy(self.defender)) end,
  [73]=function(self) self.managers[word(self)]=true for _=1,7 do word(self) end end,
  [74]=function(self) word(self);word(self) end,
  [75]=function(self) for _=1,3 do word(self) end end,
  [76]=function(self) word(self);word(self) end,
  [77]=function(self) word(self);word(self) end,
  [78]=function(self)
    local manager,id=word(self),word(self)
    local sprite=self:newSprite(manager,word(self),word(self),word(self),word(self))
    word(self);word(self)
    arguments(self,word(self))
    local run=System.spriteFunctions[id]
    if run then run(self,self.args,manager,sprite)
    else self.record.missing["sprite function "..id]=true self:removeSprite(sprite) end
  end,
  [79]=function(self)
    local manager,slot=word(self),word(self)
    self.slotSprites[slot]=self:newSprite(manager,word(self),word(self),word(self),word(self))
    word(self);word(self)
  end,
  [80]=function(self)
    local manager=word(self)
    for i=#self.sprites,1,-1 do
      if self.sprites[i].manager==manager then table.remove(self.sprites,i) end
    end
    self.managers[manager]=nil
  end,
  [81]=function(self)
    local slot,shown=word(self),word(self)
    if self.copySprites[slot] then self.copySprites[slot].shown=shown~=0 end
  end,
  [82]=function(self) self:startCopies(word(self),word(self),word(self)) end,
  [83]=function(self) self.draws[word(self)]=nil end,
  [85]=function(self)
    -- The scenery and sprites flash white and come back.
    local steps=math.max(1,word(self)%256)
    local count,from=0,0
    self.bright=0
    self:free(function()
      if count<steps then
        count=count+1
        self.bright=from+U.div((16-2*from)*count,steps)
      elseif from==0 then count,from=0,16
      else self.bright=0 self:setBlend(false,8,8) return true end
    end,0x1001)
  end,
  [86]=function(self)
    local work=newSwitch(self)
    work.bg=word(self)
    local value=word(self)%4294967296
    work.func,work.flags=value%65536,floor(value/65536)
    value=word(self)%4294967296
    local kind,amount=value%65536,floor(value/65536)
    if kind%2==0 then amount=-amount end
    if kind==1 or kind==2 or kind==5 or kind==6 then work.wait=amount end
    if kind>=3 and kind<=6 then work.restoreWait=amount end
    startSwitch(self,work)
  end,
  [87]=function(self) maybe(self,self.follower) end,
}
System.commands=commands

-- ------- pictures and sprites

-- Another picture in the attacker's place: the target's (0), its own (1), the
-- substitute (2) or its own from the other side (3).
function System:changePic(mode)
  local pic=self.pics[self.attacker]
  if not pic then return end
  pic.image=mode==1 and (self.battlers[self.attacker].image or self.attacker) or {battler=self.attacker,mode=mode,target=self.defender}
  local at=self.swap and self.swap(self.attacker,mode,self.defender)
  if at then
    pic.y,pic.home.y,pic.shadowH=at.y,at.y,at.shadowHeight or 0
  end
end
function System:restorePic(battler)
  local pic=self.pics[battler]
  if not pic then return end
  local at=self.battlers[battler]
  pic.image,pic.y,pic.home.y,pic.shadowH=at.image or battler,at.y,at.y,at.shadowHeight or 0
end

function System:addSprite(manager,sprite)
  sprite.manager=manager
  self.sprites[#self.sprites+1]=sprite
  return sprite
end
function System:newSprite(manager,char,palette,cell,anim)
  local x,y=self:coord(self.defender)
  return self:addSprite(manager,Sprites.new(self.cart,char,palette,cell,anim,x,y))
end
-- A second sprite with the same picture.
function System:cloneSprite(manager,sprite)
  local x,y=self:coord(self.defender)
  return self:addSprite(manager,Sprites.clone(sprite,x,y))
end
function System:removeSprite(sprite)
  for i,other in ipairs(self.sprites) do
    if other==sprite then table.remove(self.sprites,i) return end
  end
end
-- Sprites reach the screen only on ticks when somebody draws their manager,
-- and running animations advance then.
function System:drawSprites(manager)
  local out={}
  for _,sprite in ipairs(self.sprites) do
    if sprite.manager==manager then
      if sprite.shown then out[#out+1]=Sprites.snapshot(sprite) end
      Sprites.draw(sprite)
    end
  end
  self.drawn[manager]=out
end
-- In double battles a copy also keeps a battler in front of its partner.
function System:startCopies(role,index,slot)
  local sprite=self.copySprites[slot]
  if not sprite then return end
  local type=self.types[self:battler(role)]
  sprite.shown=false
  if self.double then
    local front,back
    if role==0 then front=type==3 or type==4 back=not front
    elseif role==2 then front=type==5 or type==2 back=not front
    elseif role==1 then front=type==3 or type==4
    else front=type==2 or type==5 end
    sprite.shown=not back
    sprite.priority=front and 1 or 255
  end
  local token={}
  self.draws[index]=token
  self:free(function()
    if self.draws[index]~=token then return true end
    self:drawSprites("battler")
  end,0x1000)
end

-- ------- running

local function runScript(self)
  if self.waiting then
    if self.delay==0 then self.waiting=false else self.delay=self.delay-1 end
    return
  end
  repeat
    local op=word(self)
    local command=commands[op]
    if not command then error("unknown move picture command "..tostring(op)) end
    command(self)
  until self.delay~=0 or not self.active
end

local function copy(from)
  local out={}
  for k,v in pairs(from) do out[k]=v end
  return out
end
-- What the screen shows at the end of a tick.
local function keep(self)
  local frame={pics={},sprites={},parts={},bg2=copy(self.bg2),bg3=copy(self.bg3),
    blend=self.blend,bright=self.bright,brightAll=self.brightAll,window=self.window and copy(self.window),
    battle=copy(self.palettes.battle),copy=copy(self.palettes.copy),move=copy(self.palettes.move)}
  for battler,pic in pairs(self.pics) do
    local kept=copy(pic)
    kept.home=nil
    frame.pics[battler]=kept
  end
  for _,list in pairs(self.drawn) do
    for _,sprite in ipairs(list) do frame.sprites[#frame.sprites+1]=sprite end
  end
  -- Lower numbers lie in front.
  table.sort(frame.sprites,function(a,b)
    if a.bg~=b.bg then return a.bg>b.bg end
    if a.priority~=b.priority then return a.priority>b.priority end
    return a.id>b.id
  end)
  for index=0,15 do
    local ps=self.particles[index]
    local list=ps and ps:list()
    if list then frame.parts[#frame.parts+1]=list end
  end
  self.record[#self.record+1]=frame
end

local function step(self)
  self.tick=self.tick+1
  self.drawn={}
  runScript(self)
  runTasks(self)
  for _,ps in pairs(self.particles) do ps:update() end
  for _,pic in pairs(self.pics) do tickPic(pic) end
  keep(self)
end

-- ctx: battlers (0 to 3, each with type, x, y, shadowHeight, vanished),
-- attacker, defender, double, variant, weather (0 none, 1 rain, 2 sand, 3 sun,
-- 4 hail), follower, power, damage, friendship, swap, and lengths of sounds
-- and cries in ticks.
function System.new(cart,path,id,ctx)
  local self=setmetatable({cart=cart,script=script(cart,path,id),at=0,tick=0,delay=0,active=true,
    tasks={},count=0,soundCount=0,soundWait=0,args={},loops={},calls={},effects={},follows={},draws={},
    particles={},emitterSlots={},perspective={},flipY={},managers={},sprites={},copySprites={},copyColors={},slotSprites={},
    drawn={},playing={},switchState=0,bright=0,
    bg2=layer(1),bg3=layer(3),blend={over=false,eva=8,evb=8},
    palettes={battle={amount=0,color=0},copy={amount=0,color=0},move={amount=0,color=0}},
    battlers=ctx.battlers,attacker=ctx.attacker,defender=ctx.defender,double=ctx.double or false,
    variant=ctx.variant or 0,weather=ctx.weather or 0,follower=ctx.follower or false,
    power=ctx.power or 0,damage=ctx.damage or 0,friendship=ctx.friendship or 0,swap=ctx.swap,
    length=ctx.length or function() return 20 end,cryLength=ctx.cryLength or function() return 20 end,
    random=Spl.random(ctx.seed or id*7919+1),types={},pics={},record={sounds={},missing={}}},System)
  self.screen=self:table(0x1A648,0x34,"s16")
  self.bg3.image="battle"
  for i=0,9 do self.args[i]=0 end
  for i=0,15 do self.perspective[i],self.flipY[i]=1,false end
  for battler,at in pairs(ctx.battlers) do
    self.types[battler]=at.type
    self.pics[battler]=newPic(battler,at)
    self.pics[battler].image=at.image or battler
  end
  return self
end
-- Every tick from the first command to the end of the script.
function System.run(cart,path,id,ctx)
  local self=System.new(cart,path,id,ctx)
  while self.active do
    step(self)
    if self.tick>=LIMIT then error(("move picture %s/%d never ends (at %d, tasks %d)"):format(path,id,self.at,self.count)) end
  end
  self.record.length=self.tick
  return self.record
end
-- One tick, for tests.
System.step=step
return System
