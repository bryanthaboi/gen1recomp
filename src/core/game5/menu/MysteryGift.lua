-- overlay 91, text bank 80
local GiftFeed=require("src.online.GiftFeed")
local MysteryGift=require("src.core.game5.MysteryGift")
local Scenes=require("src.core.game5.Scenes")
local Screen={}

local bank,rowsPerPage=80,6
local floor=math.floor
local white,black={1,1,1},{0,0,0}

local function line(g,id)
  local text=g.text:get(bank,id):gsub("\n?{be01:0}\n?","\f"):gsub("{be00:0}","")
  return (text:gsub("\f$",""):gsub("[ \n]+\n","\n"))
end

local function show(g,state)
  state.screen,state.index=Screen,state.index or 1
  g.service,g.mode=state,"services"
  local result=coroutine.yield()
  return result
end

local function choose(g,prompt,ids,index)
  local rows={}
  for i,id in ipairs(ids) do rows[i]=g.text:get(bank,id) end
  local picked=show(g,{rows=rows,prompt=line(g,prompt),index=index})
  if picked and picked<#rows then return picked end
end

local function write(g,p)
  local own=g.player
  g.player=p
  local ok,saved=pcall(require("src.core.game5.Persistence").write,g)
  g.player=own
  return ok and saved==true
end

local function commit(g,p,change)
  local before=require("src.core.game5.script.Script").snapshot(p).mysteryGift
  change()
  if write(g,p) then return true end
  p.mysteryGift=before
  g:say(line(g,144))
end

local function titles(p)
  local rows={}
  for i,row in ipairs(MysteryGift.cards(p)) do rows[i]=MysteryGift.card(row.card).title end
  return rows
end

local function pickCard(g,p,prompt,index)
  local cards=MysteryGift.cards(p)
  local rows=titles(p)
  rows[#rows+1]=g.text:get(bank,149)
  local picked=show(g,{rows=rows,prompt=line(g,prompt),cards=cards,index=index})
  if picked and cards[picked] then return picked end
end

local function throwAway(g,p,index)
  local row=MysteryGift.cards(p)[index]
  if not row.taken then g:say(line(g,120)) return end
  g.service.card=row
  if not g:ask(line(g,123),true) then return end
  if commit(g,p,function() MysteryGift.trash(p,index) end) then
    g.service.card=nil
    g:say(line(g,121))
    return true
  end
end

local function album(g,p)
  local index=1
  while true do
    index=pickCard(g,p,147,math.min(index,#MysteryGift.cards(p)+1))
    if not index then return end
    local action=show(g,{card=MysteryGift.cards(p)[index],prompt=line(g,116),
      buttons={g.text:get(bank,117),g.text:get(bank,118),g.text:get(bank,119)},index=3})
    if action==1 then
      local other=pickCard(g,p,122,index)
      if other and other~=index then commit(g,p,function() MysteryGift.swap(p,index,other) end) end
    elseif action==2 then throwAway(g,p,index) end
  end
end

local function room(g,p)
  local cards=MysteryGift.cards(p)
  if #cards<MysteryGift.slots then return true end
  if MysteryGift.waiting(p)==#cards then g:say(line(g,137)) return end
  if not g:ask(line(g,93)) then return end
  local index=pickCard(g,p,92)
  return index and throwAway(g,p,index)
end

local function search(g,p)
  local job=GiftFeed.fetch(g.version or "black")
  local answer,gifts=show(g,{job=job,since=g.time,prompt=line(g,105)}),job.gifts
  GiftFeed.cancel(job)
  if not answer then return end
  if answer~="ok" then g:say(line(g,144)) return end
  local offers,had=MysteryGift.offers(g.battle.data,p,gifts)
  if not offers[1] then g:say(line(g,had and 138 or 139)) return end
  return offers
end

local questions={96,99,102}
local function receive(g,p)
  if not room(g,p) then return end
  local route=choose(g,86,{87,88,89,90},2)
  if not route or not g:ask(line(g,questions[route])) then return end
  local offers=search(g,p)
  if not offers then return end
  local rows,cards={},{}
  for i,offer in ipairs(offers) do rows[i],cards[i]=offer.card.title,{card=offer.encoded} end
  rows[#rows+1]=g.text:get(bank,90)
  local index
  repeat
    index=show(g,{rows=rows,cards=cards,prompt=line(g,106),index=index})
    if not offers[index] then return end
    g.service.card=cards[index]
  until g:ask(line(g,110))
  local slot
  if commit(g,p,function() slot=MysteryGift.receive(p,offers[index]) end) then
    g.service.card=MysteryGift.cards(p)[slot]
    g.audio:effect(1562)
    g:say(line(g,114))
  end
end

local function about(g)
  local topic
  repeat
    topic=choose(g,126,{127,128,129,130},topic)
    if topic then g:say(line(g,131+topic)) end
  until not topic
end

function Screen.run(g)
  local p=assert(g.continue)
  Scenes.cover(g,"titlesave",6)
  g:scene("mysterygift")
  Scenes.reveal(g,6)
  local actions,picked={receive,album,about}
  g.service={screen=Screen}
  repeat
    picked=choose(g,79,{80,81,131,82},picked)
    if picked then actions[picked](g,p) end
  until not picked
  g.service=nil
  Scenes.cover(g,"mysterygift",6)
  g:scene("title")
  Scenes.reveal(g,6)
end

function Screen.tick(g)
  local s=g.service
  local job=s and s.job
  if not job or g.mode~="services" then return false end
  local answer=GiftFeed.poll(job)
  if answer=="pending" or g.time-s.since<1.5 then return false end
  g:resume(answer)
  return true
end

function Screen.press(g,key)
  local s=g.service
  if key=="b" then return g:resume() end
  local rows=s.rows or s.buttons
  if s.job or not rows then return end
  if key=="a" or key=="start" then return g:resume(s.index) end
  local step=(key=="up" or key=="left") and -1 or (key=="down" or key=="right") and 1 or 0
  if s.rows and #rows>rowsPerPage and (key=="left" or key=="right") then
    s.index=math.max(1,math.min(#rows,s.index+step*rowsPerPage))
  else s.index=(s.index-1+step)%#rows+1 end
end

local function first(s) return floor((s.index-1)/rowsPerPage)*rowsPerPage+1 end

function Screen.tap(g,x,y)
  local s=g.service
  if s.buttons then
    if y<168 then return end
    s.index=math.min(3,1+floor(x/88))
  elseif s.rows and x>=24 and x<232 and y<rowsPerPage*24 then
    local index=first(s)+floor(y/24)
    if not s.rows[index] then return end
    s.index=index
  elseif s.job then return g:press("b")
  else return end
  g:press("a")
end

local function label(font,text,x,y) font:draw(text,x,y,{color=white,shadow=black}) end

local function picture(g,card,x,y)
  local lg=love.graphics
  if card.kind==1 then
    g.battle:sprite(card.egg and 650 or {id=card.species,form=card.form>0 and card.form or nil,
      gender=card.gender==1 and 1 or 0,shiny=card.shiny},x,y,1,0)
  else
    g.giftIcons=g.giftIcons or {}
    if not g.giftIcons[card.item] then
      local tile,palette=require("src.core.game5.Inventory").icon(g.cart,card.item)
      g.giftIcons[card.item]=require("src.core.game4.UiArt").tiles(g.cart,"a/0/2/5",tile,palette,4,4)
    end
    lg.draw(g.giftIcons[card.item],x-32,y-32,0,2)
  end
end

local function drawCard(g,row)
  local lg,a=love.graphics,g.startArt
  local card=MysteryGift.card(row.card)
  lg.setColor(white)
  lg.draw(a.long,24,0,0,1,144/112)
  local font=g.font:width(card.title)<=184 and g.font or g.small
  label(font,card.title,40,5)
  picture(g,card,72,58)
  lg.setColor(white)
  label(g.small,g.text:get(bank,152),124,32)
  local name=card.kind==2 and g.text:get(54,card.item) or card.egg and g.text:get(70,650)
    or g.battle:name(card.species,card.form)
  label(g.font,name,124,46)
  if row.on then
    label(g.small,g.text:get(bank,153),124,66)
    label(g.small,("%d/%d/%d"):format(row.on[2],row.on[3],2000+row.on[1]),124,78)
  end
  for i,text in ipairs(g.small:wrap(g.text:get(bank,157+card.place),200)) do
    if i<=4 then label(g.small,text,32,86+i*12) end
  end
end

local function drawRows(g,s)
  local lg,a=love.graphics,g.startArt
  local start=first(s)
  for i=start,math.min(#s.rows,start+rowsPerPage-1) do
    local y=(i-start)*24
    lg.setColor(white)
    lg.draw(i==s.index and a.selected or a.short,24,y)
    label(g.font:width(s.rows[i])<=176 and g.font or g.small,s.rows[i],40,y+4)
    if s.cards and s.cards[i] and s.cards[i].on and not s.cards[i].taken then
      lg.setColor(1,0.3,0.3)
      lg.circle("fill",203,y+12,3)
    end
  end
  lg.setColor(white)
  if #s.rows>rowsPerPage then
    label(g.small,("%d/%d"):format(floor((start-1)/rowsPerPage)+1,math.ceil(#s.rows/rowsPerPage)),232,130)
  end
end

local function drawButtons(g,s)
  g.buttons=g.buttons or require("src.core.game5.menu.Buttons").new(g.cart,g.font)
  for i,text in ipairs(s.buttons) do g.buttons:draw(text,(i-1)*88,168,80,s.index==i,i==3) end
end

function Screen.draw(g,index,panels)
  local lg,s=love.graphics,g.service or {}
  if not g.startArt then return end
  local talking=g.mode=="dialogue" or g.mode=="confirm"
  lg.setColor(white)
  lg.draw(g.startArt.bg)
  local card=s.card or index==1 and s.cards and s.cards[s.index]
  if index~=2 and card and (s.card or index==1) then drawCard(g,card)
  elseif index~=1 and s.rows and not s.card then drawRows(g,s) end
  if index~=1 and s.buttons and not talking then drawButtons(g,s) end
  if index==2 then return end
  if g.mode=="dialogue" then panels.message(g,g.page,floor(g.printTime*g.printRate))
  elseif g.mode=="confirm" then panels.confirmation(g)
  elseif s.prompt and not (s.buttons and not index) then
    local lines=g.font:wrap(s.prompt,232)
    panels.message(g,{lines[1],lines[2]})
  end
end

return Screen
