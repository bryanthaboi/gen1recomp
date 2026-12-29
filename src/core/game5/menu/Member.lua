-- The party list when an event asks for one Pokémon, text bank 157.
local Member={}
local SUMMARY,QUIT=109,115

function Member.release() end

local function rows(g,s)
  local mon=g.player.party[s.index]
  if s.banned and s.banned(mon) then return {SUMMARY,QUIT} end
  return {s.action,SUMMARY,QUIT}
end

function Member.draw(g)
  local s,lg=g.service,love.graphics
  local b,p=g.battle,g.player
  local note=s.note and function(slot)
    return nil,nil,nil,g.text:get(157,s.note(p.party[slot]))
  end
  b:drawParty(p,s.index,g.time,g.text:get(157,s.prompt),note)
  if not s.menu then return end
  lg.setColor(1,1,1,0.5)
  lg.rectangle("fill",0,0,256,192)
  lg.setColor(1,1,1)
  local list=rows(g,s)
  for i,id in ipairs(list) do
    g.options.buttons:draw(g.text:get(157,id),152,168-24*(#list-i),104,s.menu==i,id==QUIT)
  end
  require("src.core.game5.View").frame(g,8,144,128,48)
  g.font:draw(b:msg(157,18,b:label(p.party[s.index])),16,152,{color={0.3,0.3,0.3},shadow={0.7,0.7,0.7}})
end

function Member.upper(g) g.battle:drawPartyTop() end

local function act(g,s)
  local id=rows(g,s)[s.menu]
  s.menu=nil
  if id==QUIT then return g.audio:effect(0x551) end
  g.audio:effect(0x54d)
  return g:resume(id==SUMMARY and "summary" or s.index)
end

function Member.press(g,key)
  local s=g.service
  if s.menu then
    local n=#rows(g,s)
    if key=="up" or key=="down" then
      s.menu=(s.menu-1+(key=="up" and -1 or 1))%n+1
      g.audio:effect(0x548)
    elseif key=="a" then return act(g,s)
    elseif key=="b" then
      s.menu=nil
      g.audio:effect(0x551)
    end
    return
  end
  local step=(key=="up" or key=="left") and -1 or (key=="down" or key=="right") and 1
  if step then
    if key=="up" or key=="down" then step=step*2 end
    local index=s.index
    repeat index=(index-1+step)%6+1 until g.player.party[index]
    if index~=s.index then g.audio:effect(0x548) end
    s.index=index
  elseif key=="b" then
    g.audio:effect(0x551)
    return g:resume()
  elseif key=="a" then
    g.audio:effect(0x54d)
    if not s.action then return g:resume(s.index) end
    s.menu=1
  end
end

function Member.tap(g,x,y)
  local s=g.service
  if s.menu then
    local row=#rows(g,s)-math.floor((191-y)/24)
    if x<152 or row<1 then return end
    s.menu=row
    return Member.press(g,"a")
  end
  if y>=168 then return x>=184 and Member.press(g,"b") end
  local slot=g.battle:partyTap(x,y)
  if not slot or not g.player.party[slot] then return end
  s.index=slot
  return Member.press(g,"a")
end

-- The chosen slot, or nil. With action a choice opens a menu first,
-- banned(mon) leaves that row out, note(mon) names a line for the plate.
function Member.pick(g,options)
  options=options or {}
  local s={prompt=options.prompt or 9,action=options.action,banned=options.banned,note=options.note,index=1}
  while true do
    local answer=require("src.core.game5.menu.Services").open(g,Member,s)
    if answer~="summary" then return answer end
    require("src.core.game5.menu.Summary").open(g,g.player.party[s.index])
  end
end

return Member
