-- Overlays 24 to 28 hold one program for each weather of the field.
-- Their positions are screen pixels and their clocks are 30 Hz ticks.
local floor,max=math.floor,math.max
local Kinds={}

local function trunc(n) return n<0 and -floor(-n) or floor(n) end
local function shift(s,x,y) s.x,s.y=s.x+x,s.y+y end

-- Overlay 21 0x021a2654.
local function wrap(s)
  if s.x>0x140 then s.x=s.x%0x140 elseif s.x<-0x40 then s.x=s.x+0x140 end
  if s.y>0x100 then s.y=s.y%0x100 elseif s.y<-0x40 then s.y=s.y+0x100 end
end

-- Overlay 25 +0x240 and +0x2f4, with the sway steps at +0x1050.
local sway={[4]=1,[8]=1,[13]=1,[19]=1,[26]=1,[34]=1,[43]=1,[53]=1,[64]=1,[76]=1,
  [89]=-1,[101]=-1,[112]=-1,[122]=-1,[131]=-1,[139]=-1,[146]=-1,[152]=-1,[157]=-1,[161]=-1,
  [166]=-1,[172]=-1,[179]=-1,[187]=-1,[196]=-1,[206]=-1,[217]=-1,[229]=-1,[240]=-1,[252]=-1,
  [265]=1,[277]=1,[288]=1,[298]=1,[307]=1,[315]=1,[322]=1,[328]=1,[333]=1}
Kinds[1]={sprites={23,24,22,21},light=1,delay=8,
  spawn={1,0x12,1,0x10,-3,1,0}, main={1,0x10}, warm={20,1,18}, leave={0x12,3,16},
  fog={8,0x7fdf,0x7f5f,90,90},
  make=function(w,s,i,count)
    s.frame=w:rnd(4)
    s.fall,s.age,s.step,s.left=0,0,w:rnd(8)+12,w:rnd(0)%30+2
    s.x=w:rnd(0x19e)-32
    s.y=(w.settled and i>=floor(count/2) and -40 or -8)-w:rnd(20)
  end,
  move=function(w,s)
    if w.phase=="out" then
      s.left=s.left-1
      if s.left<0 then return true end
    end
    s.x=s.x+(sway[s.age] or 0)
    if s.fall>s.step then s.y,s.fall=s.y+1,s.fall%s.step end
    wrap(s)
    s.fall,s.age=s.fall+8,(s.age+1)%337
    if s.y<-284 and s.y>-296 or s.y>0xd4 and s.y<0xe8 then
      w.settled=true
      return true
    end
  end}

-- Overlay 26 +0x2d8 and +0x23c.
Kinds[2]={sprites={13,14,12,11},light=2,delay=1,sound=0x691,
  spawn={1,8,2,0,-4,2,1}, main={2,0}, warm={20,10,1}, leave={8,4,1},
  fog={8,0x7fdf,0x7f5f,90,50},
  make=function(w,s)
    local r=w:rnd(0)
    local kind,part=r%3,r%20
    s.frame=kind
    s.vy=2*(part+(kind+1)*16+(kind==2 and 16 or 0))
    s.vx=2*(floor(part/8)+(kind+1)*8+(kind==2 and 8 or 0))
    s.life,s.age,s.splash=r%2+1,0,w:rnd(10)
    s.x,s.y=r%256+15*kind-72,-96
  end,
  move=function(_,s)
    if s.hold then
      s.hold=s.hold-1
      return s.hold<-1
    end
    shift(s,s.vx,s.vy)
    s.age=s.age+2
    if s.age>s.life then
      if s.splash<7 then s.hold=-1 else s.frame,s.hold=3,4 end
    end
  end}

-- Overlay 27 +0x2c4 and +0x250. Each gust lasts 40 ticks.
local gustX,gustY={[0]=6,10,10,6,10,12,20,12},{[0]=4,4,4,8,8,4,4,4}
local function sand(layer)
  return {sprites={34,35,33,32},layers=layer and {43},light=3,delay=1,sound=0x6e3,
    spawn={1,0xf,1,2,-2,4,1}, main={1,2}, warm={24,2,2}, leave={0xf,2,31},
    fog={8,0x7fdf,0x7f5e,90,90},
    make=function(w,s)
      local gust=floor(w.ticks%320/40)
      local r=w:rnd(20)
      s.life,s.age=r+15,0
      s.frame=3-floor(r/6)
      s.push=gustX[gust]
      s.vx,s.vy=gustX[gust]*(s.frame+1),gustY[gust]*(s.frame+1)
      if w:rnd(1000)==777 then s.vy,s.frame=floor(s.vy*3/2),4 end
      s.x,s.y=-6-w:rnd(24),w:rnd(192)-64
    end,
    move=function(_,s)
      shift(s,s.vx,s.vy)
      s.age=s.age+1
      if s.age%5==0 then s.vx=s.vx+s.push end
      wrap(s)
      return s.age>=s.life
    end,
    -- +0x3b4.
    scroll=layer and function(w,dx,dy)
      w.drift=((w.drift or 0)+6)%256
      w.layers[1].x,w.layers[1].y=-2*w.drift-dx,dy-2*w.drift
    end}
end
Kinds[3],Kinds[12]=sand(false),sand(true)

-- Overlay 25 +0x6c4 and +0x638, with the layer steps at +0x101c.
local windX,windY={[0]=7,11,15,19},{[0]=3,6,3,6}
local snowX,snowY={[0]=7,8,8,8,8,8,7,7,7},{[0]=3,2,1,2,1,2,3,2,3}
Kinds[4]={sprites={31,24,30,29},layers={42},light=4,delay=8,sound=0x6e3,
  spawn={1,6,1,2,-2,2,1}, main={1,2}, warm={20,2,2}, leave={3,1,10},
  fog={4,0x7fff,0x7b18,90,60},
  make=function(w,s)
    local wind=floor(w.ticks%1024/256)
    local kind=w:rnd(4)
    s.life,s.age,s.frame=w:rnd(3)+9,0,kind
    s.push=windX[wind]
    local times=kind+(kind==3 and 2 or 1)
    s.vx,s.vy=windX[wind]*times,windY[wind]*times
    s.x,s.y=-w:rnd(24),w:rnd(168)-32
  end,
  move=function(_,s)
    shift(s,s.vx,s.vy)
    s.age=s.age+1
    if s.age%4==0 then
      s.vx=s.vx+s.push
      if s.vy>1 then s.vy=s.vy-1 end
    end
    wrap(s)
    return s.age>=s.life
  end,
  scroll=function(w,dx,dy)
    w.drift=((w.drift or 0)+1)%252
    local i=floor(w.drift/28)
    w.driftX=((w.driftX or 0)+snowX[i]-trunc(dx/2))%256
    w.driftY=((w.driftY or 0)+snowY[i]-trunc(dy/2))%256
    w.layers[1].x,w.layers[1].y=-w.driftX,-w.driftY
  end}

-- Overlay 25 +0xb94 and +0xa84. A stone bounces after it lands.
Kinds[5]={sprites={2,3,1,0},light=5,delay=1,sound=0x6e4,quiet=true,
  spawn={0,8,1,1,-4,2,1}, main={1,1}, warm={20,10,1}, leave={8,4,1},
  fog={9,0x7fdf,0x7f80,60,60},
  make=function(w,s)
    local r=w:rnd(0)
    local chance,part=r%100,r%23
    local kind=chance<30 and 0 or chance<95 and 1 or 2
    s.frame,s.seed=2-kind,r
    s.vy=part+10*(kind+1)+(kind==2 and 3 or 0)
    s.vx=floor(part/4)+4*(kind+1)-(kind==2 and 2 or 0)
    s.age,s.life=0,r%4+1
    s.x,s.y=r%270+15*kind-64,r%16-8
  end,
  move=function(_,s)
    if not s.bounce then
      s.age=s.age+1
      if s.age-1<=s.life then
        shift(s,s.vx,s.vy)
        wrap(s)
      else
        s.bounce,s.vx,s.vy,s.frame=s.seed%4*2+8,2,2,s.frame+3
      end
      return
    end
    if s.bounce<0 then return true end
    shift(s,s.vx,s.bounce%2==0 and s.vy or -s.vy)
    if s.bounce%4==0 then s.vx,s.vy=max(0,s.vx-1),max(0,s.vy-1) end
    s.bounce=s.bounce-1
  end}

-- Overlay 26 +0x1270 to +0x1594. Brightness, wait and sound of each
-- flash. The table at +0x15dc gives the ticks a flash takes to fade.
local fade={[18]=15,[19]=15,[20]=15,[21]=15,[22]=15,[23]=20,[24]=20,[25]=30,
  [26]=30,[27]=35,[28]=35,[29]=35,[30]=40,[31]=40}
local function grey(n) return {n,n,n} end
local function bolts(w)
  local list={}
  local r=w:rnd(100)
  if r<=75 then
    local level=w:rnd(3)+24
    list[1]={level,fade[level],w:rnd(300)+240,13,0x692}
  else
    for _=1,w:rnd(2)+1 do
      list[#list+1]={w:rnd(3)+18,8,floor(w:rnd(8)/3),10,0x693}
    end
    local level=w:rnd(1)+30
    list[#list+1]={level,fade[level],w:rnd(300)+240,10,0x692}
  end
  return list
end
local function lightning(w)
  local sky=w.sky
  if not sky then
    sky={wait=w:rnd(3)}
    w.sky=sky
  end
  if sky.sound then
    sky.sound=sky.sound-1
    if sky.sound<=0 then w:cue(sky.id); sky.sound=nil end
  end
  if sky.flash then
    if not w:lit() then return end
    sky.flash=nil
  end
  if sky.wait>0 then sky.wait=sky.wait-1 return end
  if not sky.list or not sky.list[sky.at] then
    sky.list,sky.at=bolts(w),1
    w:fadeLight({9,9,12},4)
    sky.wait=10
    return
  end
  local bolt=sky.list[sky.at]
  w:flash(grey(bolt[1]),4,bolt[2])
  sky.flash,sky.wait,sky.sound,sky.id,sky.at=true,bolt[3],bolt[4],bolt[5],sky.at+1
end

-- Overlay 26 +0x6f8 and +0x6a0, with the speeds at +0x15c8.
local speed={[0]=10,10,13,10,16}
Kinds[6]={sprites={17,14,16,15},layers={41},light=6,sound=0x690,
  spawn={1,0xf,2,0,-3,1,1}, main={2,0}, warm={20,5,1}, leave={0xf,3,1},
  fog={9,0x7fdf,0x7f80,80,50},
  -- +0x408.
  enter=function(w)
    local at=w.ticks
    if at==0 then w:weatherLight(60)
    elseif at==91 then w:fadeLight({6,6,10},8)
    elseif at==108 then w:flash({30,30,8},4,60); w:cue(0x692)
    elseif at==172 then w:startFog()
    elseif at==220 then w:loop(); w:show(1,true) end
    return at>=172
  end,
  make=function(w,s)
    local r=w:rnd(0)
    s.frame=r%3
    s.v=floor((r%16+14*(s.frame+1))*speed[floor(w.ticks%300/60)]/10)
    s.x,s.y=r%384-128,r%40-80
  end,
  move=function(_,s)
    shift(s,s.v,s.v)
    return s.y>=192
  end,
  tick=function(w) if w.phase=="main" then lightning(w) end end,
  scroll=function(w,dx,dy)
    w.drift=((w.drift or 0)+9)%256
    w.layers[1].x,w.layers[1].y=-w.drift-dx,dy-w.drift
  end}

-- Overlay 26 +0xb98 to +0xe4c. Positions are eighths of a pixel.
local wind={[0]={208,24},{288,16},{240,24},{304,24},{192,24},{256,16}}
local stretch={[0]=0x1100,0x1200,0x1300,0x1300,0x1300,0x1200,0x1100,
  0x1000,0x1000,0x1200,0x1300,0x1200,0x1200,0x1100}
local paths={
  [0]={height=0xc0,make=function(_,s,r)
    s.ax,s.ay=r%24+16,r%24+8
    s.wx,s.wy=0,0
    s.x,s.y=(r%8-8)*8,(r%160-16)*8
  end},
  {height=0xa0,make=function(_,s,r)
    s.ax,s.ay=r%43+0x56,r%43*2+0x102
    s.x,s.y=(r%336-80)*8,(r%40-80)*8
  end},
  {height=0xc0,make=function(w,s,r)
    s.ax,s.ay=r%24+0x50,r%24+14
    s.wx,s.wy=w.windX,w.windY
    s.x,s.y=(r%8-8)*8,(r%160-16)*8
  end},
}
local function calm(w)
  w.part,w.partAt,w.partEnd=1,0,w:rnd(400)+60
  if w.phase=="out" then return end
  w:fogTo(0x7f80,10)
  w:show(2,false)
  w:loop()
end
-- +0xf24. Parts 1 and 2 are still and windy. 3 and 4 lead between them.
local function gusts(w)
  local out=w.phase=="out"
  if not w.part then calm(w) end
  w.partAt=w.partAt+1
  if not out and w.part<3 and w.partAt==w.partEnd-24 then w:cue(0x71f) end
  if w.part==2 and not out and w.partAt<=w.partEnd-0x4a then
    w.puff=(w.puff or w:rnd(16)+50)-1
    if w.puff<=0 then
      w:cue(0x71e,(w:rnd(27)+100)/127)
      w.puff=nil
    end
  end
  if w.partAt>=w.partEnd then
    if w.part==1 then
      w.part,w.partAt,w.partEnd=3,0,16
      if not out then w:fogTo(0x7f70,10); w:loop(0x720) end
    elseif w.part==2 then
      w.part,w.partAt,w.partEnd=4,0,16
      if not out then
        w:show(2,false)
        w.layers[1].sx,w.layers[1].sy=1,1
      end
    elseif w.part==3 then
      w.part,w.partAt,w.partEnd=2,0,w:rnd(400)+60
      if not out then
        w:show(2,true)
        w.layers[1].sx,w.layers[1].sy=0.5,1.5
      end
    else calm(w) end
  end
  local scale=0x800
  if w.part==1 then
    local near=w.partEnd-w.partAt<9
    w.windX,w.windY=near and 0xa0 or 0,near and 0x10 or 0
  elseif w.part==2 then
    local now=wind[floor(w.partAt%432/72)]
    w.windX,w.windY=now[1],now[2]
    scale=stretch[floor(w.partAt%224/16)]
  else w.windX,w.windY=0xa0,0x10 end
  w.layers[2].sx,w.layers[2].sy=scale/0x1000,scale/0x1000
end
Kinds[7]={sprites={6,7,5,4},layers={40,39},light=7,sound=0x690,
  spawn={1,4,1,0,-4,1,1}, main={1,0}, warm={20,5,1}, leave={4,4,0},
  fog={9,0x7fdf,0x7f80,10,50},
  enter=function(w)
    if w.ticks==0 then w:weatherLight(60)
    elseif w.ticks==91 then w:startFog(); w:show(1,true) end
    return w.ticks>=91
  end,
  tick=function(w)
    if w.phase~="in" or w.ticks>=91 then gusts(w) end
  end,
  make=function(w,s)
    local r=w:rnd(0)
    if w.part==2 and r%2==1 then return true end
    local pick=r%100
    local n=1
    if w.part==2 then n=pick>50 and 0 or 2
    elseif w.part==3 or w.part==4 then n=pick>80 and 2 or 1 end
    s.path,s.frame,s.fine=paths[n],n,true
    s.path.make(w,s,w:rnd(0))
  end,
  move=function(w,s)
    local x,y=w.windX or 0,w.windY or 0
    if s.wx then
      if x~=0 then s.wx,s.wy=x+(s.frame==2 and s.ax or 0),y+(s.frame==2 and s.ay or 0) end
      x,y=s.wx+(s.frame==0 and s.ax or 0),s.wy+(s.frame==0 and s.ay or 0)
    else x,y=x+s.ax,y+s.ay end
    shift(s,x,y)
    return trunc(s.x/8)>=0x100 or trunc(s.y/8)>=s.path.height
  end,
  -- +0x1108.
  scroll=function(w,dx,dy)
    local a,b=w.layers[1],w.layers[2]
    a.at,b.at=a.at or {0,0},b.at or {0,0}
    if (w.windX or 0)==0 then a.at={(a.at[1]+3)%256,(a.at[2]+8)%256}
    else
      a.at={(a.at[1]+9)%256,(a.at[2]+3)%256}
      b.at={(b.at[1]+9)%256,(b.at[2]+2)%256}
    end
    for _,l in ipairs({a,b}) do l.x,l.y=-l.at[1]-dx,dy-l.at[2] end
  end}

-- Overlay 25 +0xef4 and +0xe90. A bright band crosses the screen.
Kinds[8]={sprites={27,28,26,25},light=8,delay=1,
  spawn={2,0x10,20,2,-2,4,2}, main={20,2}, warm={20,10,1}, leave={0x10,2,100},
  fog={8,0x7fff,0x7f57,90,120},
  make=function(w,s)
    local r,q=w:rnd(0),w:rnd(0)
    s.age,s.life=0,r%5+7
    s.dx,s.everyX,s.everyY=r%2==1 and 1 or -1,r%6+3,q%5+4
    s.x,s.y=r%384-64,q%256-8
    wrap(s)
    local top=50-trunc(s.x/3)
    local depth=206-trunc(s.x/3)
    local bottom=depth>=0 and top+(depth>0 and q%depth or 0) or top-q%-depth
    if top<=s.y and s.y<=bottom then s.life,s.frame=s.life*2,r%20
    else s.frame=r%4 end
  end,
  move=function(_,s)
    s.age=s.age+1
    if s.age%s.everyX==0 then s.x=s.x+s.dx end
    if s.age%s.everyY==0 then s.y=s.y+1 end
    return s.age>=s.life
  end}

-- Overlay 28.
Kinds[9]={light=9,delay=1,fog={9,0x7fdf,0x7f78,90,60},leave={0,0,1}}

return Kinds
