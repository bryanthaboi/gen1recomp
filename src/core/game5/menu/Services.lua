-- Compact lists share the Options panel, cursor and touch geometry.
local Inventory=require("src.core.game5.Inventory")
local Storage=require("src.core.game5.Storage")
local Records=require("src.core.game5.menu.Records")
local DSMenus=require("src.mods.DSMenus")
local Services={}

local Box=require("src.core.game5.menu.Box")

-- box shows the rows over the field with the title as the message below.
local function choose(g,title,rows,selected,box)
  if #rows==0 then g:say("There is nothing here.") return end
  local opts=DSMenus.list(g,title,#rows,box and {wrap=false,pageJump=true})
  g.service={title=title,rows=rows,index=selected or 1,wrap=opts.wrap,pageJump=opts.pageJump,box=box}
  if box then Box.open(g.service) end
  g.mode="services"
  local index=coroutine.yield()
  g.service=nil
  return index
end

-- The question stays in its window beside the rows.
function Services.ask(g,question,rows,selected)
  g:say(question,true)
  local index=Services.choose(g,question,rows,selected,{prompt=true,speech=g.speaker~="system"})
  g.balloon,g.balloonTop=g.speaker,g.textTop
  return index
end

-- The balloon of a speaker stays open until fn is done.
function Services.converse(g,speaker,fn)
  local outer=g.talker
  g.talker=speaker
  local result=fn()
  if speaker and g.balloon==speaker then
    g.speaker,g.scrollFrom=speaker,nil
    require("src.core.game5.Scenes").timed(g,"closeText",8/60)
  end
  g.talker,g.speaker,g.balloon,g.page=outer,nil,nil,nil
  return result
end

-- A screen handles its own keys, touches and drawing until it resumes.
function Services.open(g,screen,state)
  state.screen=screen
  g.service,g.mode=state,"services"
  local result=coroutine.yield()
  g.service=nil
  screen.release(state)
  return result
end

function Services.press(g,key)
  local s=g.service
  if s.screen then return s.screen.press(g,key) end
  if s.box then
    if s.box.prompt and Box.printing(g) then
      if key=="a" or key=="b" then Box.printAll(g) end
      return
    end
    if key=="start" then return end
    if key=="b" then return s.box.cancel~=false and g:resume() end
    if key=="a" then return g:resume(s.index) end
    return Box.press(g,s,key)
  end
  if key=="b" or key=="start" then return g:resume() end
  if key=="a" then return g:resume(s.index) end
  if (key=="up" or key=="down") and s.wrap==false then
    s.index=math.max(1,math.min(#s.rows,s.index+(key=="up" and -1 or 1)))
  elseif key=="up" or key=="down" then s.index=(s.index+(key=="up" and -2 or 0))%#s.rows+1
  elseif s.pageJump==false then return
  elseif key=="left" then s.index=math.max(1,s.index-6)
  elseif key=="right" then s.index=math.min(#s.rows,s.index+6) end
end

local function first(s) return math.floor((s.index-1)/6)*6+1 end

function Services.tap(g,x,y)
  local s=g.service
  if s.screen then return s.screen.tap(g,x,y) end
  if s.box then
    if s.box.prompt and Box.printing(g) then return Box.printAll(g) end
    s.index=Box.at(g,s,x,y) or s.index
    return Box.at(g,s,x,y) and g:press("a")
  end
  if y>=168 then
    if x>=184 then return g:press("b") end
    if #s.rows>6 then return g:press(x<92 and "left" or "right") end
    return
  elseif y>=24 then
    local i=first(s)+math.floor(y/24)-1
    if s.rows[i] then s.index=i return g:press("a") end
  end
end

function Services.update(g,dt,held)
  local s=g.service
  if s and s.screen and s.screen.update then s.screen.update(g,dt,held) end
end

-- The upper screen of a screen that owns both, true when it drew.
function Services.upper(g)
  local s=g.service
  if not (s and s.screen and s.screen.upper) then return false end
  s.screen.upper(g)
  return true
end

function Services.draw(g)
  local ui,s=g.options,g.service
  if s.screen then return s.screen.draw(g) end
  if s.box then return Box.draw(g,s) end
  ui:drawHeader(s.title)
  local start=first(s)
  g.small:draw(s.index.." / "..#s.rows,190,6,ui.ink[8])
  for i=start,math.min(#s.rows,start+5) do
    local y,active=(i-start+1)*24,s.index==i
    ui:drawBar(y,active,1,math.floor(g.time*60))
    local font=g.font:width(s.rows[i])<=240 and g.font or g.small
    font:draw(s.rows[i],8,y+(font==g.font and 4 or 6),ui.ink[active and 7 or 0])
  end
  if #s.rows>6 then
    ui.buttons:draw("Prev",0,168,88,false)
    ui.buttons:draw("Next",96,168,88,false)
  end
  ui.buttons:draw(g.text:get(9,66),184,168,72,false,true)
end

function Services.move(g,mon,info)
  if info.machine then
    return require("src.core.game5.menu.Summary").pick(g,mon,info.machine)
  end
  local rows={}
  for i,move in ipairs(mon.moves) do
    local spec=g.battle:move(move.id)
    rows[i]=spec.name.."   "..move.pp.." / "..g.battle.data:pp(move)
  end
  return choose(g,(Inventory.say(g,info.ppUps and 22 or 21):gsub("\n"," ")),rows)
end

function Services.fly(g)
  local field=require("src.core.game5.Services")
  local place=require("src.core.game5.menu.TownMap").open(g,"fly")
  if place and not field.fly(g,place.zone) then g:say(Inventory.say(g.battle.data,80)) end
end

local function pickBox(g)
  local rows={}
  for box=1,Storage.boxes do
    rows[box]=("Box %02d    %d / %d"):format(box,Records.count(g.player.boxes[box]),Storage.slots)
  end
  return choose(g,"Choose box",rows)
end

local function pickMon(g,box,empty)
  local rows={}
  local group=box==0 and g.player.party or g.player.boxes[box] or {}
  for i=1,box==0 and #group or Storage.slots do
    local mon=group[i]
    rows[i]=("%02d   %s"):format(i,mon and g.battle:label(mon)..(mon.egg and "" or "    Lv. "..mon.level) or "-----")
  end
  local i=choose(g,box==0 and "Party" or "Box "..box,rows)
  if i and not empty and not group[i] then g:say("That slot is empty.") return end
  return i
end

function Services.party(g,index,switchPage)
  local p=g.player
  local mon=p.party[index]
  if not mon then return end
  local rows=mon.egg and {"Switch"} or {"Switch","Give item","Take item"}
  local Mail=require("src.core.game5.Mail")
  local letter=Mail.held(mon)
  if letter and not mon.egg then rows={"Switch",g.text:get(157,111)}
  elseif mon.item and mon.item>0 then rows[3]="Take "..g.text:get(54,mon.item) end
  local names,native=letter and {"SWITCH","MAIL"} or {"SWITCH","GIVE","TAKE"},{}
  local function add(label,action,move)
    rows[#rows+1]=label
    native[#rows]={action=action,move=move,label=label,place=#rows}
  end
  for i,label in ipairs(rows) do native[i]={action=names[i],label=label,place=i} end
  local Moves=require("src.core.game5.field.Moves")
  if not mon.egg then
    if require("src.core.game5.Services").canUse(p,19) then add(g.battle:move(19).name,nil,19) end
    add("Summary","SUMMARY")
    for _,move in ipairs(mon.moves) do
      if Moves.known[move.id] and move.id~=19 then add(g.battle:move(move.id).name,nil,move.id) end
    end
  end
  if mon.egg then add("Summary","SUMMARY") end
  local custom=DSMenus.party(g,native,mon,function(move) return move==19 or Moves.known[move] end)
  if custom then
    rows={}
    for i,row in ipairs(custom) do rows[i]=row.label end
  end
  local selected=choose(g,g.battle:label(mon),rows)
  if not selected then return end
  local picked=(custom or native)[selected]
  if picked.onSelect then return picked.onSelect(mon,g) end
  if picked.move then return Moves.use(g,picked.move,mon,switchPage) end
  local row=picked.native or picked
  if row.action=="SUMMARY" then return require("src.core.game5.menu.Summary").open(g,mon,{list=p.party,index=index,ready=true}) end
  if row.action=="MAIL" then return require("src.core.game5.menu.Mail").held(g,mon) end
  local action=row.place
  if action==1 then
    local other=pickMon(g,0)
    if other then
      local ok,reason=require("src.core.game5.Party").swap(p,index,other)
      if not ok then g:say(reason) end
    end
    return
  end
  local item
  if action==2 then
    local ids,names={},{}
    for _,id in ipairs(Inventory.list(g.cart,p)) do
      local info=Inventory.info(g.cart,id)
      if not info.machine and info.pocket~=4 then
        ids[#ids+1]=id
        names[#names+1]=g.text:get(54,id).."   ×"..Inventory.count(p,id)
      end
    end
    item=ids[choose(g,"Give item",names)]
    if not item then return end
    if Mail.is(item) then return require("src.core.game5.menu.Mail").give(g,mon,item) end
  end
  local _,message=Inventory.hold(g.cart,p,index,item)
  g:say(message)
end

function Services.pc(g)
  local p=g.player
  while true do
    local option=choose(g,"Storage",{"Deposit","Withdraw","Exchange","Move between boxes","Summary"})
    if not option then return end
    local from=option==1 and 0 or pickBox(g)
    local i=from and pickMon(g,from)
    if i and option==5 then
      local list,at={},nil
      for slot=1,Storage.slots do
        if p.boxes[from][slot] then list[#list+1]=p.boxes[from][slot] end
        if slot==i then at=#list end
      end
      require("src.core.game5.menu.Summary").open(g,list[at],{list=list,index=at})
    elseif i then
      local to,j
      if option==2 then to,j=0,#p.party+1
      elseif option==3 then to,j=0,pickMon(g,0)
      else
        to=pickBox(g)
        if to then
          if option==1 then j=Storage.firstFree(p,to)
          else j=pickMon(g,to,true) end
        end
      end
      if option==2 and j>6 then g:say("Your party is full.")
      elseif option==1 and to and not j then g:say("That box is full.")
      elseif j then
        local ok,reason=Storage.move(p,from,i,to,j)
        for box,place in pairs(ok and {[from]=i,[to]=j} or {}) do
          local stored=box>0 and p.boxes[box][place]
          if stored then require("src.core.game5.Progression").land(g.battle.data,stored) end
        end
        g:say(ok and "Transfer complete." or reason)
      end
    end
  end
end

-- Ordinary shops expand as the player earns badges.
local function ordinary(p)
  local stock={4,17,18,22}
  local tiers={{3,26,19,20,21,78,79},{28},{76},{2,25,27},{77},{24},{}, {23}}
  for i=1,Records.count(p.badges) do
    for _,id in ipairs(tiers[i]) do stock[#stock+1]=id end
  end
  return stock
end

-- An offer lists its items and may hold prices and a Battle Points record.
function Services.trade(g,offer)
  local p,cart=g.player,g.cart
  local prices,points=offer and offer.prices or {},offer and offer.points
  local function price(id)
    local info=Inventory.info(cart,id)
    return prices[id] or info.price/(offer and 1 or 2)
  end
  while true do
    local rows,ids={},{}
    for _,id in ipairs(offer and offer.items or Inventory.list(cart,p)) do
      local info=Inventory.info(cart,id)
      if info and price(id)>0 and info.pocket~=4 and (offer or not info.machine) then
        ids[#ids+1]=id
        rows[#rows+1]=g.text:get(54,id).."   "..price(id)
      end
    end
    local selected=choose(g,points and "BP "..points.points or "Money "..p.money,rows)
    if not selected then return end
    local id=ids[selected]
    local each,amounts=price(id),{}
    for n=1,Inventory.info(cart,id).machine and 1 or 99 do amounts[n]=n.."    "..each*n end
    local count=choose(g,"Quantity",amounts)
    if count and g:ask((offer and "Buy " or "Sell ")..count.." "..g.text:get(54,id).." for "
      ..each*count..(points and " BP?" or "?"),true) then
      local _,message
      if offer then _,message=Inventory.buy(cart,p,id,count,prices[id],points)
      else _,message=Inventory.sell(cart,p,id,count) end
      g:say(message)
    end
  end
end

function Services.shop(g)
  while true do
    local action=choose(g,"Shop",{"Buy","Sell"})
    if not action then return end
    Services.trade(g,action==1 and {items=ordinary(g.player)} or nil)
  end
end

Services.choose=choose
return Services
