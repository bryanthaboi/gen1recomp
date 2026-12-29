-- Field applications run in the current event. A selection resumes the
-- same coroutine, so scene changes cannot drop a pending transaction.
local Party = require("src.core.game5.Party")
local DSMenus = require("src.mods.DSMenus")
local DSMechanics = require("src.mods.DSMechanics")
local Ready = require("src.core.game5.menu.Ready")
local Apps = {}

local function choose(g,mode,cursor)
  g.mode,g.cursor=mode,cursor or 1
  return coroutine.yield()
end

function Apps.useItem(g,id,switchPage)
  local Inventory=require("src.core.game5.Inventory")
  local p,data=g.player,g.battle.data
  local own=DSMechanics.itemEffect(id)
  if own then
    if own.field==false then return end
    local index
    if own.needsTarget then
      if #p.party==0 then return end
      g.usingPotion=true
      index=choose(g,"party")
      switchPage(g)
      g.usingPotion=nil
      if not index or p.party[index].egg then return end
    end
    local result,texts=DSMechanics.useItem(id,{target=index and p.party[index],slot=index})
    if result=="consumed" then Inventory.remove(p,id) end
    if #texts==0 and not result then texts[1]=g.text:get(18,91) end
    for _,text in ipairs(texts) do g:say(text) end
    return
  end
  if id==450 then
    if not require("src.core.game5.field.Ride").toggle(g) then return g:say(g.battle:msg(3,56,p.name)) end
    return
  end
  if id==447 then
    if not require("src.core.game5.field.Fishing").use(g) then g:say(g.battle:msg(3,56,p.name)) end
    return
  end
  if id==471 then
    if not require("src.core.game5.field.Dowsing").toggle(g) then g:say(g.battle:msg(3,56,p.name)) end
    return
  end
  if id==442 then return require("src.core.game5.menu.TownMap").open(g) end
  if id==465 then return require("src.core.game5.Recorder").open(g) end
  if id==94 then
    local Moves=require("src.core.game5.field.Moves")
    if not Moves.open(g) then return g:say(g.battle:msg(3,56,p.name)) end
    Inventory.remove(p,id)
    g:say(g.battle:msg(3,63,p.name,g.text:get(54,id)))
    return Moves.scent(g)
  end
  if id==466 then
    if #p.party==0 then return end
    g.usingPotion=true
    local index=choose(g,"party")
    switchPage(g)
    g.usingPotion=nil
    local mon=index and p.party[index]
    if not mon then return end
    if not require("src.core.game5.Progression").bloom(g,mon) then return g:say(Inventory.say(data,81)) end
    g.audio:cry(mon.id)
    return g:say(Inventory.say(data,166,g.battle:label(mon)))
  end
  if require("src.core.game5.Mail").is(id) then
    return require("src.core.game5.menu.Mail").use(g,id,switchPage)
  end
  if id==78 then return require("src.core.game5.Services").escape(g) end
  local Repel=require("src.core.game5.Repel")
  if Repel.isItem(id) then return Repel.use(g,id) end
  if #p.party==0 or not Inventory.usable(g.cart,id) then return end
  local info=Inventory.info(g.cart,id)
  local index=1
  if not info.reviveAll then
    g.usingPotion=true
    index=choose(g,"party")
    switchPage(g)
    g.usingPotion=nil
  end
  if not index then return end
  local mon=p.party[index]
  local slot
  if info.singlePP or info.ppUps or info.machine and #mon.moves==4 then
    slot=require("src.core.game5.menu.Services").move(g,mon,info)
    if not slot then return end
  end
  local ok,reason=Inventory.use(data,p,id,index,slot)
  if not ok then return g:say(reason or Inventory.say(data,81)) end
  g:say(reason)
end

function Apps.open(g,choice,switchPage)
  local p=g.player
  if choice==1 then
    local slot=choose(g,"party")
    local index=g.cursor
    switchPage(g)
    if slot=="more" then return require("src.core.game5.menu.Services").party(g,index,switchPage) end
    if slot and slot>1 then
      local ok,reason=Party.swap(p,1,slot)
      if not ok then g:say(reason) end
    end
  elseif choice==2 then
    g.items,g.bagDetail=require("src.core.game5.Inventory").list(g.cart,p),nil
    local first=1
    for i=#g.items,1,-1 do
      if g.bagPage==require("src.core.game5.Inventory").info(g.cart,g.items[i]).pocket then first=i end
    end
    g.bagPage=nil
    local item=choose(g,"bag",first)
    switchPage(g)
    g.items,g.bagDetail=nil,nil
    if item then
      DSMenus.useItem(g,nil,item,nil,function(id) return Apps.useItem(g,id,switchPage) end)
    end
  elseif choice==3 then
    local last=501
    g.national=p.nationalDex==true
    for id,known in pairs(p.seen) do
      if known then
        id=tonumber(id)
        if id<494 then g.national=true end
        last=math.max(last,id)
      end
    end
    g.regional={}
    local first=g.national and 1 or p.seen["494"] and 494 or 495
    for id=first,last do g.regional[#g.regional+1]=id end
    if p.dexUpgrade==true then require("src.core.game5.Dex").open(g) end
    choose(g,"dex")
    switchPage(g)
    g.dex,g.dexDetail=nil,nil
  end
end

function Apps.press(g,key)
  local m=g.mode
  if m=="party" and key=="select" and not g.usingPotion then return g:resume("more") end
  if m=="services" then return require("src.core.game5.menu.Services").press(g,key) end
  if m=="dex" and g.dexDetail then
    if key=="start" or key=="b" or key=="a" then g.dexDetail=nil end
    return
  end
  if m=="dex" and g.dex then return require("src.core.game5.Dex").press(g,key) end
  if key=="y" then
    local id=m=="dex" and Ready.dex or m=="bag" and not g.bagPick and not g.bagDetail and Ready.bagRow(g)
    if id then Ready.toggle(g.player,id) end
    return
  end
  if m=="bag" and g.dualScreen then return require("src.core.game5.Bag").press(g,key) end
  local rows=m=="party" and g.player.party or m=="bag" and g.items or g.regional
  local delta=(key=="left" or key=="up") and -1 or (key=="right" or key=="down") and 1
  if delta and #rows>0 then g.cursor=(g.cursor-1+delta)%#rows+1
  elseif key=="a" and rows[g.cursor] then
    if m=="dex" then
      require("src.core.game5.Dex").inspect(g,rows[g.cursor])
    else return g:resume(m=="party" and g.cursor or rows[g.cursor]) end
  elseif key=="b" or key=="start" then return g:resume() end
end

function Apps.pc(g)
  return require("src.core.game5.menu.Mail").pc(g)
end

function Apps.shop(g)
  return require("src.core.game5.menu.Services").shop(g)
end

return Apps
