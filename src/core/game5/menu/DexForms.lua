-- The FORMS page, overlay 208 0x021c3b6c, and its comparison of two forms.
local Info=require("src.core.game5.menu.DexInfo")
local Forms={}
local path,common="a/1/5/9","a/0/8/3"
local floor,min,max=math.floor,math.min,math.max
local TURN,CHOOSE,BACK,SLIDE=0x54a,0x54c,0x551,0x645
local FRAMES=32

local function rgb(r,g,b) return {r/255,g/255,b/255} end
local light={color=rgb(255,255,255),shadow=rgb(165,165,173)}

local counts=require("src.core.game5.Party").forms

local function has(mask,n) return floor((mask or 0)/2^n)%2==1 end

-- 0x021c53f4 lists each form or gender that was seen, then its shiny look.
function Forms.entries(g,id)
  local p,key=g.player,tostring(id)
  local count,ratio=counts[id] or 1,g.battle.data:personal(id).genderRatio
  local form,look=Info.shown(g,id)
  if form>=count then form=0 end
  local looks=p.seenLooks and p.seenLooks[key] or 2^(look==2 and 1 or look==4 and 2 or look==8 and 3 or 0)
  local plain,shiny=p.seenForms and p.seenForms[key],p.seenShinyForms and p.seenShinyForms[key]
  if not plain and not shiny then plain=2^form end
  local masks={[0]=plain,shiny}
  local genders=ratio==254 and {1} or (ratio==0 or ratio==255) and {0} or {0,1}
  local list,at={},1
  for f=0,count-1 do
    local own={}
    for _,gender in ipairs(genders) do
      for s=0,1 do
        local mine=2^(2*s+gender)
        local shown=f==form and mine==look
        local seen
        if count==1 then seen=has(looks,2*s+gender)
        else seen=not own[s] and not (f==form and s==(look>2 and 1 or 0)) and has(masks[s],f) end
        if shown or seen then
          own[s]=true
          if shown then at=#list+1 end
          list[#list+1]={form=f,look=mine,shiny=s==1,group=count>1 and f or gender,
            kind=count>1 and "form" or ratio==255 and "name" or "gender",gender=gender}
        end
      end
    end
  end
  return list,at
end

local function id(s) return s.list[s.index] end

local function shown(g,s)
  local e=s.forms[s.first]
  g.player.dexShown=g.player.dexShown or {}
  g.player.dexShown[tostring(id(s))]={form=e.form,look=e.look}
end

function Forms.enter(g,s,fresh)
  if fresh then s.comparing,s.behind=nil,nil end
  s.forms,s.first=Forms.entries(g,id(s))
  s.second=s.first%#s.forms+1
  s.motion,s.playing,s.dragging,s.pressed=nil,{},nil,nil
end

local function go(g,s,kind,by) s.motion={kind=kind,at=g.time,by=by} end

local function flash(g,s,button) s.pressed={button=button,at=g.time} end

local function other(g,s,by)
  if #s.forms<3 then return end
  repeat s.second=(s.second-1+by)%#s.forms+1 until s.second~=s.first
  s.playing[2]=nil
  g.audio:effect(TURN)
end

function Forms.skip(g,s,species) return s.comparing and #Forms.entries(g,species)<2 end

function Forms.press(g,s,key)
  if s.motion or s.dragging then return true end
  if key=="select" then
    s.behind,s.playing=not s.behind,{}
    g.audio:effect(TURN)
    flash(g,s,"select")
    return true
  elseif key=="start" then
    s.playing={g.time,g.time}
    g.audio:effect(CHOOSE)
    flash(g,s,"start")
    return true
  end
  local many=#s.forms>1
  if s.comparing then
    if key=="a" and many then
      g.audio:effect(CHOOSE)
      go(g,s,"swap")
    elseif key=="b" then
      g.audio:effect(BACK)
      go(g,s,"apart")
    elseif key=="l" or key=="left" then other(g,s,-1)
    elseif key=="r" or key=="right" then other(g,s,1) end
    return key~="up" and key~="down"
  end
  if not many then return key=="a" or key=="l" or key=="r" end
  if key=="a" then
    s.playing={}
    g.audio:effect(CHOOSE)
    go(g,s,"together")
    return true
  elseif key=="l" or key=="r" then
    s.playing={}
    g.audio:effect(TURN)
    flash(g,s,key)
    go(g,s,"next",key=="l" and 1 or -1)
    return true
  end
end

-- 0x021c6d6c, the middle of a step on the bar.
local function knob(s)
  local count,at=#s.forms-1,s.second-(s.second>s.first and 2 or 1)
  local from,to=156+floor(at*65/count),156+floor((at+1)*65/count)
  if at==0 then return from end
  return at==count-1 and to-1 or floor((from+to-1)/2)
end

local function slide(g,s,x)
  s.knob=max(156,min(220,x))
  local count=#s.forms-1
  local at=0
  while at<count-1 and s.knob>=156+floor((at+1)*65/count) do at=at+1 end
  local to=at+1
  if to>=s.first then to=to+1 end
  if to~=s.second then
    s.second,s.playing[2]=to,nil
    g.audio:effect(SLIDE)
  end
end

function Forms.drag(g,s,x) if s.dragging then slide(g,s,x) end end

function Forms.lift(g,s) s.dragging,s.knob=nil,nil end

function Forms.tap(g,s,x,y)
  if y>=152 and y<168 and x>=64 and x<192 then return Forms.press(g,s,x<128 and "select" or "start") end
  if s.motion then return true end
  if s.comparing then
    if y>=168 then
      if x>=232 then return Forms.press(g,s,"b") end
      if x>=104 and x<144 then return Forms.press(g,s,"a") end
      if x>=168 and x<192 then return Forms.press(g,s,"l") end
      if x>=192 and x<216 then return Forms.press(g,s,"r") end
      return x>=48
    end
    if #s.forms>2 and x>=144 and x<232 and y>=40 and y<64 then
      s.dragging=true
      g.audio:effect(SLIDE)
      slide(g,s,x)
    end
    return true
  end
  if y>=168 then return end
  if #s.forms>1 and y<16 and (x<24 or x>=232) then return Forms.press(g,s,x<24 and "l" or "r") end
  return Forms.press(g,s,"a")
end

function Forms.update(g,s)
  local m=s.motion
  if not m or (g.time-m.at)*60<FRAMES then return end
  s.motion=nil
  if m.kind=="next" then
    s.first=(s.first-1+m.by)%#s.forms+1
    s.second=s.first%#s.forms+1
    shown(g,s)
  elseif m.kind=="swap" then
    s.first,s.second=s.second,s.first
    s.playing[1],s.playing[2]=s.playing[2],s.playing[1]
    shown(g,s)
  else
    s.comparing=m.kind=="together" or nil
    s.playing[2]=s.comparing and s.playing[2]
  end
end

function Forms.title(s) return s.comparing and 182 or 181 end

function Forms.ground(g,s,a,upper)
  if upper then return a.wall(4) end
  a.floor(32,4)
end

local function label(g,s,e)
  if e.kind=="form" then
    return g.text:get(244,Info.metric(g,id(s),e.form))
  end
  return e.kind=="name" and g.text:get(70,id(s)) or g.text:get(234,114+e.gender)
end

local function plate(g,s,a,e,x)
  love.graphics.setColor(1,1,1,0.75)
  a.cell(path,10,26,e.shiny and 1 or 0,0,x,0,nil,4)
  love.graphics.setColor(1,1,1)
  local put=require("src.core.game5.menu.DexDetail").put
  put(g,label(g,s,e),x+64,e.shiny and 9 or 17,light,"center")
  if e.shiny then put(g,g.text:get(234,188),x+64,25,light,"center") end
  love.graphics.setColor(1,1,1)
end

local function mon(g,s,slot,e,x,y)
  local from=s.playing[slot]
  local look=Info.mon(g,id(s),e.form,e.look)
  g.battle:sprite(look,x-g.battle:lean(look,s.behind),y,1,from and g.time-from or 0,s.behind,true)
end

-- 0x021c87bc, where each of the two stands.
local CENTER,LEFT,RIGHT,ROW=129,68,189,149

local function sprites(g,s)
  local m,one,two=s.motion,s.forms[s.first],s.forms[s.second]
  local t=m and min(1,(g.time-m.at)*60/FRAMES)
  if not m then
    if not s.comparing then return mon(g,s,1,one,CENTER,ROW) end
    mon(g,s,1,one,LEFT,ROW)
    return mon(g,s,2,two,RIGHT,ROW)
  end
  if m.kind=="next" then
    local to=s.forms[(s.first-1+m.by)%#s.forms+1]
    mon(g,s,1,one,CENTER-m.by*240*t,ROW)
    return mon(g,s,2,to,CENTER+m.by*240*(1-t),ROW)
  elseif m.kind=="swap" then
    local rise=60*math.sin(math.pi*t)
    mon(g,s,1,one,LEFT+(RIGHT-LEFT)*t,ROW-rise)
    return mon(g,s,2,two,RIGHT+(LEFT-RIGHT)*t,ROW+rise)
  end
  if m.kind=="apart" then t=1-t end
  mon(g,s,1,one,CENTER+(LEFT-CENTER)*t,ROW)
  mon(g,s,2,two,368+(RIGHT-368)*t,ROW)
end

local function button(g,s,a,name,cell,x,y)
  local held=s.pressed and s.pressed.button==name and floor((g.time-s.pressed.at)*60)
  if held and held>=16 then s.pressed,held=nil,nil end
  a.cell(path,13,27,held and floor(held/4)%2==0 and cell+1 or cell,3,x,y,nil,4)
end

local function counted(s)
  local groups,seen,shiny={},0,0
  for _,e in ipairs(s.forms) do
    if not groups[e.group] then groups[e.group],seen=true,seen+1 end
    if e.shiny then shiny=shiny+1 end
  end
  return seen,shiny
end
Forms.counted=counted

function Forms.draw(g,s,a,upper)
  local lg=love.graphics
  local put=require("src.core.game5.menu.DexDetail").put
  if upper then
    lg.setColor(1,1,1,0.75)
    a.screen(12,35,2,0,0)
    lg.setColor(1,1,1)
    local e=s.forms[s.first]
    g.battle:icon({id=id(s),form=e.form,gender=e.gender},112,112,0)
    put(g,g.text:get(70,id(s)),184,129,light,"center")
    put(g,g.text:get(234,184),24,153,light)
    put(g,g.text:get(234,185),24,169,light)
    local seen,shiny=counted(s)
    put(g,tostring(seen),226,153,light,"right")
    put(g,tostring(shiny),226,169,light,"right")
    lg.setColor(1,1,1)
    return
  end
  if s.comparing then
    plate(g,s,a,s.forms[s.first],0)
    if #s.forms>1 then plate(g,s,a,s.forms[s.second],128) end
    if #s.forms>2 then
      a.cell(path,13,27,23,3,144,48,nil,4)
      a.cell(path,13,27,24,3,s.knob or knob(s),48,nil,4)
    end
  else
    plate(g,s,a,s.forms[s.first],64)
    if #s.forms>1 then
      -- a/1/5/9 member 46
      local tick,bob=floor(g.time*60)%62,0
      if tick>=32 then bob=({1,2,3,2,1})[floor((tick-32)/6)+1] end
      local press=s.pressed and s.pressed.button
      a.cell(path,16,29,press=="l" and 5 or 4,6,128-bob,96,nil,4)
      a.cell(path,16,29,press=="r" and 3 or 2,6,228+bob,96,nil,4)
    end
  end
  button(g,s,a,"select",27,64,152)
  button(g,s,a,"start",25,128,152)
end

function Forms.over(g,s) return sprites(g,s) end

function Forms.footer(g,s,a)
  if not s.comparing then return end
  love.graphics.draw(a.footer)
  a.cell(common,20,21,3,19,0,168)
  a.cell(common,20,21,2,19,24,168)
  a.cell(path,13,27,s.motion and s.motion.kind=="swap" and floor((g.time-s.motion.at)*15)%2==0 and 22 or 21,3,104,168,nil,4)
  if #s.forms>2 then
    a.cell(common,20,21,4,19,168,168)
    a.cell(common,20,21,5,19,192,168)
  end
  a.cell(common,20,21,1,19,232,168)
  return true
end

return Forms
