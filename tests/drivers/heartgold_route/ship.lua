-- Phases: ticket aboard vermilion
-- Aside: sailback
-- After the credits: the S.S. Ticket from Elm, Oak and the National Dex in
-- Olivine's harbour, and the first trip of the S.S. Aqua: Stanly, the girl in
-- the captain's cabin and below deck, and her grandfather's Metal Coat. Starts
-- in the player's bedroom, where Continue leaves a new Champion, and ends in
-- Vermilion City's Center. The first ship sails on any day. sailback goes back
-- to Olivine City and is only for a Sunday or a Wednesday.
local Fighter=require("tests.drivers.heartgold_route.fighter")
local Inventory=require("src.core.game4.Inventory")
local BEDROOM,HOME,TOWN,LAB=64,63,60,61
local OLIVINE,HARBOUR,PIER,CENTER,MART=77,240,330,226,227
local DECK,CAPTAIN,SE,SW,NE,NW,B1F=307,308,309,310,311,328,329
local QUAY,PORT,INN,SHOP=387,386,358,360
local TICKET,COAT,FLY=456,233,421
local QUEST,DEX,BOAT,PRESENT=0x40CB,0x411A,0x40E1,0x4106
local ARRIVED=235

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function count(id) return Inventory.count(p,id) end
  -- Watches something that only lasts a moment.
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  local function fly(town)
    P.equip(FLY)
    local member=assert(P.knower(19),"Nobody knows Fly")
    local party=assert(P.openMenu(2).panel,"Party")
    if party.cursor%2~=member%2 then tap(member%2==0 and "right" or "left") end
    for _=1,3 do if party.cursor~=member then tap(party.cursor<member and "down" or "up") end end
    assert(party.cursor==member,"Party card "..member)
    tap("z")
    tap("left")
    for _=1,4 do
      local at=party.buttons[party.choice]
      if at and at.field and at.field.move==19 then break end
      tap("down")
    end
    tap("z")
    local map=game.menu
    local function ready() for _=1,120 do if map.fade or map.move then P.tick() end end end
    ready()
    local goal
    for _,row in ipairs(map.towns) do if row.map==town then goal=row end end
    for _=1,60 do
      local key=map.x<goal.x and "right" or map.x>goal.x and "left" or map.y<goal.y+2 and "down" or map.y>goal.y+2 and "up"
      if not key then break end
      tap(key);ready()
    end
    assert(map:destination()==goal,"No flight to map "..town)
    tap("z");tap("z")
    for _=1,60 do P.tick() end
    P.settle()
    assert(p.map==town,"Landed on map "..p.map)
  end
  local film=function() return game.pc and game.pc.film and game.pc.tick>80 end
  local phases={}
  phases.ticket={needs=function()
    assert(flag(2404) and var(PRESENT)==3 and p.map==BEDROOM,"A new Champion in the bedroom")
    assert(count(TICKET)==0 and not flag(242) and var(DEX)==1 and not flag(593) and var(QUEST)==0,"Before the first trip")
  end,run=function()
    walk(HOME,8,6,"down")
    assert(var(PRESENT)==4,"Mom says that Elm called")
    walk(LAB,6,6,"up")
    P.shot("ticket")
    walk(TOWN,684,395)
    fly(OLIVINE)
    P.stock(MART,4,6,"left",{drinks=8,cures={},revive=true})
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(count(TICKET)==1 and flag(242) and p.map==CENTER,"In Olivine with the S.S. Ticket")
  end}
  phases.aboard={needs=phases.ticket.after,run=function()
    moment("oak",function() return p.map==HARBOUR and game.dialog and not game:isPrinting() end)
    walk(HARBOUR,7,6)
    seen("Oak")
    assert(p.nationalDex and var(DEX)==0 and flag(593),"The National Dex")
    walk(HARBOUR,7,8,"down")
    assert(var(BOAT)==1,"The first ship sails on any day")
    walk(PIER,27,23)
    P.shot("pier")
    moment("film",film)
    P.talk("up")
    seen("the ship leaving")
    assert(P.at(DECK,24,15),"Aboard")
    -- He comes round the corner when the player is on the way in.
    P.trigger(DECK,24,14)
    assert(var(QUEST)==2 and flag(533),"The grandfather")
    -- A cabin at a time. The twins stay where they are.
    P.beat(SW,235)
    P.beat(NE,399)
    P.beat(NW,424)
    P.trigger(B1F,38,17)
    assert(var(QUEST)==2 and flag(237),"A sailor stands in the way")
    -- The bed is only a step from Stanly.
    P.trigger(SE,16,4)
    assert(p.hp==p.maxHp,"Rested")
    walk(SE,8,10,"left")
    P.shot("stanly")
  end,after=function()
    assert(var(QUEST)==3 and flag(538) and p.nationalDex and not flag(ARRIVED),"Stanly is back at work")
    assert(p.map==SE,"In his cabin")
  end}
  phases.vermilion={needs=phases.aboard.after,run=function()
    P.beat(B1F,139)
    walk(CAPTAIN,10,3,"down")
    assert(var(QUEST)==4,"The girl runs away")
    P.shot("captain")
    P.beat(B1F,239)
    P.beat(B1F,242)
    walk(B1F,1,12,"down")
    assert(var(QUEST)==6 and count(COAT)==1 and flag(ARRIVED) and p.map==NW,"The Metal Coat, and the ship is there")
    P.shot("grandfather")
    walk(DECK,24,16,"down")
    assert(var(QUEST)==7,"The door opens")
    walk(DECK,24,18)
    -- The way out goes on by itself on the quay.
    P.keys("SS")
    assert(P.at(QUAY,23,21) and var(BOAT)==0 and p.mapUnlock==2,"In Kanto")
    P.shot("quay")
    -- The sailor inside lets everybody from the quay past.
    walk(PORT,7,10,"up")
    walk(INN,8,13,"up")
  end,after=function()
    assert(var(QUEST)==7 and flag(0x9B5) and flag(0x168) and count(COAT)==1,"The first trip is over")
    assert(p.map==INN and p.hp==p.maxHp,"Rested in Vermilion City")
  end}
  phases.sailback={needs=function()
    phases.vermilion.after()
    local day=os.date("*t").wday
    assert(day==1 or day==4,"The ship sails on Sundays and Wednesdays")
  end,run=function()
    if Fighter.supply(p)<3 then P.stock(SHOP,4,6,"left",{drinks=6,cures={},revive=true}) end
    walk(PORT,7,8,"down")
    assert(var(BOAT)==2 and not flag(ARRIVED),"Back to Olivine City")
    walk(QUAY,23,20)
    moment("film2",film)
    P.talk("up")
    seen("the ship leaving")
    P.trigger(SE,16,4)
    assert(flag(ARRIVED),"There after a rest")
    walk(DECK,24,16,"down")
    walk(DECK,24,18)
    P.keys("SS")
    assert(P.at(PIER,27,24) and var(BOAT)==0,"On the pier")
    walk(HARBOUR,7,10,"up")
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(p.map==CENTER and p.hp==p.maxHp and var(QUEST)==7,"Rested in Olivine City")
  end}
  return phases
end
