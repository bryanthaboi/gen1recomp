-- The party list when Pokémon enter a facility, text bank 157.
local Entry={}
local ENTER,NOENTRY,SUMMARY,QUIT=117,118,109,115
local FIRST,OUT,BANNED=131,129,130
local CONFIRM,CANCEL=7,8

local function clash(p,s,mon)
  for _,slot in ipairs(s.order) do
    local other=p.party[slot]
    if other.id==mon.id then return 144 end
  end
  for _,slot in ipairs(s.order) do
    local other=p.party[slot]
    if mon.item and mon.item~=0 and mon.item==other.item then return 145 end
  end
  if #s.order==s.count then return 92+s.count end
end

local function placed(s,slot)
  for i,at in ipairs(s.order) do if at==slot then return i end end
end

local function rows(g,s)
  local mon=g.player.party[s.index]
  if s.banned(mon) then return {SUMMARY,QUIT} end
  return {placed(s,s.index) and NOENTRY or ENTER,SUMMARY,QUIT}
end

-- Regions of the plates, for the first slot and the others.
local plates={
  first={plain={4,0,8},chosen={1,0,8},entered={2,0,8},both={2,0,8}},
  other={plain={0,0,104},chosen={7,128,16},entered={0,0,56},both={5,128,16}},
}

local function plate(g,s,slot)
  local mark=placed(s,slot)
  local on=s.index==slot
  local spot=plates[slot==1 and "first" or "other"][mark and (on and "both" or "entered") or on and "chosen" or "plain"]
  s.art[spot[1]]=s.art[spot[1]] or require("src.core.game4.UiArt").screen(g.cart,"a/0/7/6",12,18,6,{bank=spot[1],height=200})
  local label=mark and FIRST-1+mark or s.banned(g.player.party[slot]) and BANNED or OUT
  return s.art[spot[1]],spot[2],spot[3],g.text:get(157,label)
end

function Entry.release(s)
  for _,img in pairs(s.art) do img:release() end
  s.art={}
end

function Entry.draw(g)
  local s,lg=g.service,love.graphics
  local b=g.battle
  local buttons=g.options.buttons
  b:drawEntry(g.player,s.index,g.time,function(slot) return plate(g,s,slot) end)
  if not s.menu and not s.message then
    buttons:draw(g.text:get(157,165),96,168,80,s.index==CONFIRM)
    buttons:draw(g.text:get(157,1),176,168,80,s.index==CANCEL,true)
  end
  local ink={color={0.3,0.3,0.3},shadow={0.7,0.7,0.7}}
  local frame=require("src.core.game5.View").frame
  if s.menu then
    lg.setColor(1,1,1,0.5)
    lg.rectangle("fill",0,0,256,192)
    lg.setColor(1,1,1)
    local list=rows(g,s)
    for i,id in ipairs(list) do
      buttons:draw(g.text:get(157,id),152,168-24*(#list-i),104,s.menu==i,id==QUIT)
    end
    frame(g,8,144,128,48)
    g.font:draw(b:msg(157,18,b:label(g.player.party[s.index])),16,152,ink)
  elseif s.message then
    frame(g,8,144,240,48)
    g.font:draw(b:msg(157,s.message),16,152,ink)
  end
end

function Entry.upper(g) g.battle:drawPartyTop() end

local function there(g,index) return index>=CONFIRM or g.player.party[index]~=nil end

local function move(g,s,key)
  local step=(key=="up" or key=="left") and -1 or 1
  if key=="up" or key=="down" then step=step*2 end
  local index=s.index
  repeat index=(index-1+step)%8+1 until there(g,index)
  if index~=s.index then g.audio:effect(0x548) end
  s.index=index
end

local function act(g,s)
  local id=rows(g,s)[s.menu]
  s.menu=nil
  if id==SUMMARY then
    g.audio:effect(0x54d)
    return g:resume("summary")
  elseif id==QUIT then return g.audio:effect(0x551)
  elseif id==NOENTRY then
    table.remove(s.order,placed(s,s.index))
    return g.audio:effect(0x54d)
  end
  s.message=clash(g.player,s,g.player.party[s.index])
  g.audio:effect(0x54d)
  if s.message then return end
  s.order[#s.order+1]=s.index
  if #s.order==s.count then s.index=CONFIRM end
end

function Entry.press(g,key)
  local s=g.service
  if s.message then
    if key=="a" or key=="b" then s.message=nil end
    return
  elseif s.menu then
    local n=#rows(g,s)
    if key=="up" or key=="down" then
      s.menu=(s.menu-1+(key=="up" and -1 or 1))%n+1
      g.audio:effect(0x548)
    elseif key=="a" then act(g,s)
    elseif key=="b" then
      s.menu=nil
      g.audio:effect(0x551)
    end
    return
  end
  if key=="up" or key=="down" or key=="left" or key=="right" then return move(g,s,key) end
  if key=="b" or key=="a" and s.index==CANCEL then
    g.audio:effect(0x551)
    return g:resume()
  elseif key~="a" then return end
  g.audio:effect(0x54d)
  if s.index<CONFIRM then s.menu=1
  elseif #s.order<s.count then s.message=86+s.count
  else return g:resume("enter") end
end

function Entry.tap(g,x,y)
  local s=g.service
  if s.message then return Entry.press(g,"a") end
  if s.menu then
    local n=#rows(g,s)
    local row=n-math.floor((191-y)/24)
    if x<152 or row<1 then return end
    s.menu=row
    return Entry.press(g,"a")
  end
  if y>=168 then
    if x<96 then return end
    s.index=x<176 and CONFIRM or CANCEL
  else
    local slot=g.battle:partyTap(x,y)
    if not slot or not there(g,slot) then return end
    s.index=slot
  end
  return Entry.press(g,"a")
end

-- The chosen slots in order, or nil. banned(mon) tells who stays out.
function Entry.pick(g,count,banned)
  local s={count=count,banned=banned,order={},index=1,art={}}
  while true do
    local answer=require("src.core.game5.menu.Services").open(g,Entry,s)
    if answer~="summary" then return answer=="enter" and s.order or nil end
    require("src.core.game5.menu.Summary").open(g,g.player.party[s.index])
  end
end

return Entry
