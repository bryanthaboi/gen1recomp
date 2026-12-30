-- The Summary, overlay 131. Never rebuild a move from its ID when switching
-- slots: its remaining PP travels with it.
local Friendship=require("src.core.game5.Friendship")
local Ready=require("src.core.game5.menu.Ready")
local Ribbons=require("src.core.game5.Ribbons")
local Rub=require("src.core.game5.menu.Rub")
local Services=require("src.core.game5.menu.Services")
local View=require("src.core.game5.menu.SummaryView")
local Progression=require("src.core.game5.Progression")
local Summary={quiet=true,draw=View.draw,upper=View.upper}
local floor,max,min,abs=math.floor,math.max,math.min,math.abs
local missing="Missing or damaged Summary data. Please re-import Black."

function Summary.release() end

function Summary.update(g,dt)
  local s=g.service
  local at=s.finger
  s.rub:update(dt,at and at[1],at and at[2])
end

-- Overlay 131 0x021d5bac
local function neighbor(s,step)
  local i=s.index+step
  while s.list[i] do
    local mon=s.list[i]
    if (s.page==0 or not mon.egg) and (s.page~=2 or #Ribbons.held(mon)>0) then return i end
    i=i+step
  end
end

local function show(g,s,index)
  s.index,s.mon=index,s.list[index]
  s.ribbons=not s.mon.egg and Ribbons.held(s.mon) or {}
  s.select,s.ribbon,s.scroll,s.finger=nil,nil,0,nil
  s.rub=Rub.new(Friendship.of(g,s.mon),g.battle.data:personal(s.mon.id,s.mon.form).grounded)
end

local function switch(g,step)
  local s=g.service
  local index=neighbor(s,step)
  if not index then return end
  show(g,s,index)
  s.pressed=step<0 and "up" or "down"
  s.pressedAt=g.time
  g.audio:effect(0x664)
end

local function turn(g,page)
  local s=g.service
  if page==s.page or page<0 or s.mon.egg or page>(#s.ribbons>0 and 2 or 1) then return end
  s.page,s.ribbon,s.scroll=page,nil,0
  g.audio:effect(0x665)
end

local function leave(g,result)
  g.audio:effect(result=="close" and 0x556 or 0x551)
  return g:resume(result)
end

local function register(g)
  local s=g.service
  Ready.toggle(g.player,Ready.summary+s.page)
  g.audio:effect(0x646)
end

-- Overlay 131 0x021db3f0
local function step(g,s,by)
  local at=s.select.index
  local count=(s.learn or 0)>0 and 5 or 4
  repeat at=(at-1+by)%count+1 until at==5 or s.mon.moves[at]
  s.select.index=at
  g.audio:effect(0x548)
end

local function cancel(g)
  local s=g.service
  g.audio:effect(0x551)
  if s.select.picked then s.select.picked=nil
  else s.select=nil end
end

-- Overlay 131 0x021da998
local function choose(g)
  local s=g.service
  local at,from=s.select.index,s.select.picked
  if s.fixed then return end
  if not from then s.select.picked,s.select.since=at,g.time
  else
    local moves=s.mon.moves
    moves[from],moves[at]=moves[at],moves[from]
    s.select.picked=nil
  end
  g.audio:effect(0x54c)
end

-- Overlay 131 0x021daee4
local function forget(g,key)
  local s=g.service
  local select=s.select
  if key=="b" then
    g.audio:effect(0x551)
    if not s.asking then return g:resume() end
    select.index,s.asking,select.picked=select.picked,nil,nil
  elseif s.asking then
    if key=="a" then
      g.audio:effect(0x54c)
      return g:resume(select.picked)
    end
  elseif key=="up" or key=="down" then
    s.warned=nil
    step(g,s,key=="up" and -1 or 1)
  elseif key=="a" then
    if select.index==5 then
      g.audio:effect(0x54c)
      return g:resume()
    end
    if s.learn==0 then
      g.audio:effect(0x54c)
      return g:resume(select.index)
    end
    if Progression.hidden(g.battle.data,s.mon.moves[select.index].id) then
      s.warned=true
      return g.audio:effect(0x54d)
    end
    g.audio:effect(0x54c)
    s.asking,select.picked,select.index,select.since=true,select.index,5,g.time
  end
end

local function scroll(s,by) s.scroll=max(0,min(max(0,24*(#s.ribbons-6)),s.scroll+by)) end

-- Overlay 131 0x021d8ad0
local function ribbon(g,s,key)
  if key=="b" then
    s.ribbon=nil
    return g.audio:effect(0x551)
  end
  local at=s.ribbon+(key=="up" and -1 or key=="down" and 1 or 0)
  if key~="up" and key~="down" or not s.ribbons[at] then return end
  s.ribbon=at
  local y=24*(at-1)+8-s.scroll
  if y>128 then scroll(s,y-128) elseif y<8 then scroll(s,y-8) end
  g.audio:effect(0x548)
end

function Summary.press(g,key)
  local s=g.service
  if key=="select" and not g.dualScreen then
    s.reading=not s.reading
    return g.audio:effect(0x54c)
  end
  if s.learn then return forget(g,key) end
  if s.select then
    if key=="b" then return cancel(g) end
    if key=="up" or key=="down" then return step(g,s,key=="up" and -1 or 1) end
    if key=="a" then return choose(g) end
    return
  end
  if s.ribbon then return ribbon(g,s,key) end
  if key=="b" then return leave(g)
  elseif key=="start" then if s.ready then return leave(g,"close") end
  elseif key=="y" then if s.ready then register(g) end
  elseif key=="up" then switch(g,-1)
  elseif key=="down" then switch(g,1)
  elseif key=="left" then turn(g,s.page-1)
  elseif key=="right" then turn(g,s.page+1)
  elseif key=="a" and s.page==1 then
    s.select={index=1}
    g.audio:effect(0x54c)
  elseif key=="a" and s.page==2 then
    s.ribbon=floor((s.scroll+23)/24)+1
    g.audio:effect(0x54c)
  end
end

-- Overlay 131 0x021dba14
local function panel(s,x,y)
  if x<8 or x>=144 then return end
  for i=1,(s.learn or 0)>0 and 5 or 4 do
    local top=i==5 and 160 or 32*i-16
    if y>=top and y<top+32 and (i==5 or s.mon.moves[i]) then return i end
  end
end

local function touchMove(g,s,x,y)
  local at=panel(s,x,y)
  if not at then return end
  if s.learn then
    if s.asking then
      if at==5 then return forget(g,"a") end
      return
    end
    s.select.index,s.warned=at,nil
    return forget(g,"a")
  end
  g.audio:effect(0x54c)
  s.select=s.select or {}
  local from=s.select.picked
  s.select.index=at
  if from then return choose(g) end
  if not s.fixed then s.held={from=at,y=y} end
end

function Summary.tap(g,x,y)
  local s=g.service
  if s.reading then
    s.reading=nil
    return
  end
  if y>=168 and not s.learn then
    if x<120 then
      if not s.select and not s.ribbon then turn(g,floor(x/40)) end
    elseif x>=232 then return Summary.press(g,"b")
    elseif s.select or s.ribbon then return
    elseif x<144 then return Summary.press(g,"y")
    elseif x<168 then return Summary.press(g,"up")
    elseif x<192 then return Summary.press(g,"down")
    elseif x>=200 and x<224 then return Summary.press(g,"start") end
    return
  end
  if s.learn and y>=168 and x>=232 then return forget(g,"b") end
  if (s.page==1 or s.learn) and x<144 then return touchMove(g,s,x,y) end
  if s.page==2 and x>=8 and x<144 then
    s.rolling={y=y,from=s.scroll}
    local at=floor((y-8+s.scroll)/24)+1
    if s.ribbons[at] and at~=s.ribbon then
      s.ribbon=at
      g.audio:effect(0x54c)
    end
    return
  end
  if g.dualScreen and not s.select and x>=160 and y<152 then s.finger=not s.mon.egg and {x,y} or nil return end
  if not g.dualScreen and not s.learn and x>=152 and y>=32 and y<128 then return Summary.press(g,"select") end
end

function Summary.drag(g,x,y)
  local s=g.service
  if s.finger then
    s.finger[1],s.finger[2]=x,y
    return
  end
  if s.rolling then
    s.scroll=s.rolling.from
    return scroll(s,s.rolling.y-y)
  end
  if not s.held or not s.select then return end
  if abs(y-s.held.y)>8 then s.select.picked=s.held.from end
  if s.select.picked then s.select.index=panel(s,x,y) or s.select.index end
end

function Summary.lift(g)
  local s=g.service
  local at=s.finger
  if at and not s.rub.held then s.rub:update(1/60,at[1],at[2]) end
  s.rolling,s.finger=nil,nil
  if not s.held then return end
  s.held=nil
  if s.select and s.select.picked then return choose(g) end
end

local function begin(g,s)
  if not pcall(g.cart.archive,g.cart,View.path) then
    g:say(missing)
    return
  end
  function s.more(by) return neighbor(s,by)~=nil end
  show(g,s,s.index)
  if s.learn then s.select={index=s.learn>0 and 5 or 1} end
  return Services.open(g,Summary,s)
end

-- opts.list and opts.index let Up and Down change the Pokémon. opts.ready
-- shows the Ready box and the cross, which returns "close". opts.fixed
-- keeps the order of the moves. Returns the last index shown as well.
function Summary.open(g,mon,opts)
  if not mon then return end
  opts=opts or {}
  local s={list=opts.list or {mon},index=opts.list and opts.index or 1,page=opts.page or 0,
    ready=opts.ready,fixed=opts.fixed}
  if s.page>0 and mon.egg or s.page==2 and #Ribbons.held(mon)==0 then s.page=0 end
  local result=begin(g,s)
  return result,s.index
end

-- Asks which move to forget for the move numbered learn, or which one to
-- take with 0. Returns its slot, or nothing when the player goes back.
function Summary.pick(g,mon,learn)
  local s={list={mon},index=1,page=1,learn=learn}
  return begin(g,s)
end

return Summary
