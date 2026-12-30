-- The party list, text bank 157: the one of the field menu, and the one
-- that asks for a single Pokémon.
local Inventory=require("src.core.game5.Inventory")
local Letters=require("src.core.game5.Mail")
local Scenes=require("src.core.game5.Scenes")
local DSMenus=require("src.mods.DSMenus")
local Member={}
local SWITCH,SUMMARY,ITEM,MAIL,QUIT,GIVE,TAKE=108,109,110,111,115,123,124
local soft={color={11/31,10/31,10/31},shadow={20/31,20/31,21/31}}

function Member.release() end

local function rows(g,s)
  if s.rows then return s.rows end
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
  b:drawParty(p,s.index,g.time,g.text:get(157,s.prompt),note,s.from)
  local frame=require("src.core.game5.View").frame
  if s.line then
    frame(g,0,144,256,48)
    for i,line in ipairs(g.font:wrap(s.line,240)) do g.font:draw(line,8,136+16*i,soft) end
    if s.yes~=nil then
      g.options.buttons:draw(g.text:get(430,22,true),192,96,64,s.yes)
      g.options.buttons:draw(g.text:get(430,23,true),192,120,64,not s.yes)
    end
    return lg.setColor(1,1,1)
  end
  if not s.menu then return end
  lg.setColor(0,0,0,0.5)
  lg.rectangle("fill",0,0,256,192)
  lg.setColor(1,1,1)
  local list=rows(g,s)
  for i,id in ipairs(list) do
    local label=type(id)=="table" and id.label or g.text:get(157,id)
    g.options.buttons:draw(label,152,168-24*(#list-i),104,s.menu==i,id==QUIT)
  end
  frame(g,8,144,128,48)
  g.font:draw(b:msg(157,s.about or 18,b:label(p.party[s.index])),16,152,soft)
end

function Member.upper(g) g.battle:drawPartyTop() end

local function act(g,s)
  local id=rows(g,s)[s.menu]
  if s.rows then
    g.audio:effect(id==QUIT and 0x551 or 0x54d)
    s.menu=nil
    return g:resume(id)
  end
  s.menu=nil
  if id==QUIT then return g.audio:effect(0x551) end
  g.audio:effect(0x54d)
  return g:resume(id==SUMMARY and "summary" or s.index)
end

function Member.press(g,key)
  local s=g.service
  if s.line then
    if s.yes~=nil and (key=="up" or key=="down") then
      s.yes=not s.yes
      g.audio:effect(0x548)
    elseif key=="a" or key=="b" then
      g.audio:effect(key=="a" and 0x54d or 0x551)
      return g:resume(key=="a" and s.yes~=false)
    end
    return
  end
  if s.menu then
    local n=#rows(g,s)
    if key=="up" or key=="down" then
      s.menu=(s.menu-1+(key=="up" and -1 or 1))%n+1
      g.audio:effect(0x548)
    elseif key=="a" then return act(g,s)
    elseif key=="b" then
      s.menu=nil
      g.audio:effect(0x551)
      if s.rows then return g:resume(QUIT) end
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
  if s.line then
    if s.yes==nil then return Member.press(g,"a") end
    if x<192 or y<96 or y>=144 then return end
    s.yes=y<120
    return Member.press(g,"a")
  end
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

local function show(g,s) return require("src.core.game5.menu.Services").open(g,Member,s) end

local function leave(g,s)
  g.service,g.mode=s,"services"
  Scenes.cover(g,"services",6)
  g.service=nil
end

local function tell(g,s,id,...)
  for page in Inventory.say(g.battle.data,id,...):gmatch("[^\f]+") do
    s.line=page
    show(g,s)
  end
  s.line=nil
end

local function sure(g,s,id,...)
  local pages={}
  for page in Inventory.say(g.battle.data,id,...):gmatch("[^\f]+") do pages[#pages+1]=page end
  for i,page in ipairs(pages) do
    s.line,s.yes=page,i==#pages or nil
    s.answer=show(g,s)
  end
  s.line,s.yes=nil,nil
  return s.answer
end

local function menu(g,s,list,about)
  s.rows,s.menu,s.about=list,1,about
  local row=show(g,s)
  s.rows,s.menu,s.about=nil,nil,nil
  return row
end

-- The rows of a Pokémon in the field menu, with the ones of mods.
function Member.rows(g,mon)
  local out={}
  local function add(id,action) out[#out+1]={label=g.text:get(157,id),action=action,place=#out+1} end
  local Moves=require("src.core.game5.field.Moves")
  if not mon.egg then
    for _,move in ipairs(mon.moves) do
      if Moves.known[move.id] or move.id==19 and require("src.core.game5.Services").canUse(g.player,19) then
        out[#out+1]={label=g.battle:move(move.id).name,move=move.id,place=#out+1}
      end
    end
  end
  add(SUMMARY,"SUMMARY")
  add(SWITCH,"SWITCH")
  if not mon.egg then
    if Letters.held(mon) then add(MAIL,"MAIL") else add(ITEM,"ITEM") end
  end
  local list=DSMenus.party(g,out,mon,function(move) return move==19 or Moves.known[move] end) or out
  list[#list+1]=QUIT
  return list
end

local function hold(g,s,mon,id)
  local p,info=g.player,Inventory.info(g.cart,id)
  if Letters.is(id) then return require("src.core.game5.menu.Mail").give(g,mon,id) end
  if info.pocket==4 or info.machine then return tell(g,s,80) end
  local name,label=g.battle:label(mon),g.text:get(54,id)
  local old=mon.item~=0 and mon.item or nil
  if old and not sure(g,s,58,name,g.text:get(54,old)) then return end
  if old~=id and not Inventory.hold(g.cart,p,s.index,id) then return tell(g,s,63) end
  if old then tell(g,s,64,"",g.text:get(54,old),label)
  else tell(g,s,86,name,label) end
end

local function give(g,s,mon)
  leave(g,s)
  Scenes.reveal(g,6)
  local id=require("src.core.game5.script.Collectors").pick(g)
  Scenes.reveal(g,6)
  if id then return hold(g,s,mon,id) end
end

local function take(g,s,mon)
  local name,old=g.battle:label(mon),mon.item~=0 and mon.item or nil
  if not old then return tell(g,s,61,name) end
  if not Inventory.hold(g.cart,g.player,s.index) then return tell(g,s,63) end
  tell(g,s,62,name,g.text:get(54,old))
end

-- GIVE in the Bag asks who takes the item.
function Member.hand(g,id)
  if #g.player.party==0 then return end
  local s={prompt=12,index=1}
  local slot=show(g,s)
  if slot then hold(g,s,g.player.party[slot],id) end
  leave(g,s)
  return Scenes.reveal(g,6)
end

-- The party of the field menu.
function Member.open(g,switchPage)
  local p=g.player
  local s={prompt=9,index=1}
  while true do
    s.prompt,s.from=9,nil
    local slot=show(g,s)
    if not slot then
      leave(g,s)
      Scenes.reveal(g,6)
      return "menu"
    end
    local mon=p.party[slot]
    local row=menu(g,s,Member.rows(g,mon))
    local action=type(row)=="table" and (row.native or row).action
    if type(row)~="table" then action=nil
    elseif row.onSelect then return row.onSelect(mon,g)
    elseif row.move then
      leave(g,s)
      Scenes.reveal(g,6)
      return require("src.core.game5.field.Moves").use(g,row.move,mon,switchPage)
    end
    if action=="SUMMARY" then
      leave(g,s)
      Scenes.reveal(g,6)
      local result,at=require("src.core.game5.menu.Summary").open(g,mon,{list=p.party,index=slot,ready=true})
      Scenes.reveal(g,6)
      if result=="close" then return result end
      s.index=at or slot
    elseif action=="SWITCH" then
      s.prompt,s.from=11,slot
      local other=show(g,s)
      if other and other~=slot then require("src.core.game5.Party").swap(p,slot,other) end
    elseif action=="MAIL" then
      require("src.core.game5.menu.Mail").held(g,mon)
    elseif action=="ITEM" then
      local choice=menu(g,s,{GIVE,TAKE,QUIT},19)
      if choice==GIVE then give(g,s,mon) elseif choice==TAKE then take(g,s,mon) end
    end
  end
end

return Member
