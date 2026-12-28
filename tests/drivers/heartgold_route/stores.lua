-- Phases: storesgoldenrod storesdraw storessunday storesceladon
-- The department stores of Goldenrod and Celadon City from a finished
-- adventure: every counter, what the customers say after the credits, the
-- vending machines, the lifts, the Daily Drawing, the lady with the TMs, and
-- Whitney's number and photo. Ends in Celadon's Center.
local Inventory=require("src.core.game4.Inventory")
local CENTER,FAR=185,393
local RETURN,FRUSTRATION,WHITNEY=354,348,17

return function(game,P)
  local p,walk=P.player,P.walk
  local S=require("tests.drivers.heartgold_route.side")(game,P)
  local count,flag,told,hush=S.count,S.flag,S.told,S.hush
  local phases={}
  -- One of the cheapest thing on each counter. x and z are in front of it.
  local function shop(map,x,z,dir)
    local had,cash=nil,p.money
    P.few,P.bought=1,nil
    P.shopping=function(items)
      local best
      for _,id in ipairs(items) do
        if Inventory.space(p,id)>0 and (not best or Inventory.price(game.cart,id)<Inventory.price(game.cart,best)) then best=id end
      end
      had=count(best)
      return best
    end
    walk(map,x,z,dir)
    assert(P.bought and count(P.shopping)==had+1 and p.money==cash-Inventory.price(game.cart,P.shopping),"A purchase on map "..map)
    P.few,P.shopping=nil,nil
  end
  -- Each customer says one thing: {map, person, message}.
  local function talk(list)
    for _,who in ipairs(list) do
      -- To the lift of that floor.
      if p.map~=who[1] then walk(who[1],who[1]<300 and 19 or 5,3) end
      hush()
      S.greet(who[2])
      told(who[3])
    end
  end
  -- A drink from the machine by its row, or none.
  local function vend(map,x,z,first)
    local cash,had=p.money,count(30)
    hush()
    S.rows={1,4}
    walk(map,x,z,"up")
    S.rows=nil
    assert(p.money==cash-200 and count(30)>had and count(30)<=had+2,"Fresh Water")
    told(first)
  end
  -- The lift by a row of its list to a floor.
  local function lift(from,car,x,z,row,to)
    walk(from,x,z)
    P.press("up")
    assert(p.map==car,"In the lift")
    S.rows={row}
    S.greet(0)
    S.rows=nil
    walk(car,3,5)
    P.press("down")
    if p.map==car then P.press("down") end
    assert(p.map==to,"The lift goes to map "..to.." but came to "..p.map)
  end

  phases.storesgoldenrod={needs=function() assert(p.badges==16 and S.var(0x4077)==5,"Team Rocket has left") end,run=function()
    talk({{191,0,"592/0"},{191,1,"592/1"},{191,2,"592/3"},{191,3,"592/5"},
      {192,2,"593/0"},{192,3,"593/4"},{192,4,"593/2"}})
    shop(192,21,7,"right")
    shop(192,21,5,"right")
    talk({{193,1,"594/0"},{193,2,"594/2"}})
    shop(193,21,7,"right")
    talk({{194,1,"595/0"},{194,2,"595/2"},{194,3,"595/4"}})
    shop(194,21,7,"right")
    talk({{195,1,"596/17"},{195,3,"596/15"}})
    shop(195,21,7,"right")
    talk({{196,0,"597/2"},{196,1,"597/0"}})
    vend(196,12,4,"597/5")
    -- 6F to 1F, down to the storeroom and up again.
    lift(196,441,19,3,6,191)
    lift(191,441,19,3,7,200)
    lift(200,441,18,7,1,196)
    walk(CENTER,8,13,"up")
  end}
  phases.storesdraw={needs=function() assert(p.badges==16) end,run=function()
    local day=os.date("*t").wday-1
    walk(196,19,3)
    hush()
    S.greet(4)
    told("597/"..18+day)
    -- One prize of each kind. The first is a TM and may be had already.
    for prize,roll in ipairs({0,20,90}) do
      local cash=p.money
      local before=0
      for _,n in pairs(p.inventory) do before=before+n end
      local random=math.random
      math.random=function(a,b) if a==0 and b==99 then return roll end return random(a,b) end
      hush()
      S.greet(2)
      math.random=random
      told("597/10","597/11","597/12")
      local after=0
      for _,n in pairs(p.inventory) do after=after+n end
      assert(p.money==cash-300 and after==before+1,"Prize number "..prize)
    end
    S.no={["597/10"]=true}
    S.greet(2)
    S.no={}
    told("597/14")
    walk(CENTER,8,13,"up")
  end}
  phases.storessunday={needs=function() assert(p.badges==16) end,run=function()
    P.later(((1-os.date("*t").wday)%7)*86400)
    walk(CENTER,11,13)
    local tms=count(RETURN)+count(FRUSTRATION)
    walk(195,19,3)
    hush()
    S.greet(4)
    told("596/0")
    assert(count(RETURN)+count(FRUSTRATION)==tms+(S.heard("596/3") and 0 or 1),"A TM")
    S.greet(4)
    told("596/6")
    -- Whitney has a break on the top floor. She wants to swap numbers first,
    -- and a photo with her on an evening after that.
    P.later((13-os.date("*t").hour)*3600)
    walk(196,8,8)
    hush()
    S.no={["597/25"]=true}
    S.greet(3)
    S.no={}
    told("597/25","597/28")
    assert(not p.contacts[tostring(WHITNEY)],"Not yet")
    S.greet(3)
    told("597/29","597/26","597/27")
    assert(p.contacts[tostring(WHITNEY)] and flag(0x26F),"Whitney's number")
    P.later(6*3600)
    walk(CENTER,10,13)
    walk(196,8,8)
    local n=p.photos and #p.photos or 0
    S.screen=function()
      if not game.pc then return false end
      P.tick()
      return true
    end
    hush()
    S.greet(3)
    S.screen=nil
    told("597/30","597/31","597/32")
    assert(#p.photos==n+1,"A photo with Whitney")
    walk(CENTER,8,13,"up")
  end}
  phases.storesceladon={needs=function() assert(p.badges==16) end,run=function()
    talk({{370,0,"494/0"},{370,1,"494/1"},{370,2,"494/2"},{371,2,"495/0"},{371,3,"495/1"}})
    shop(371,14,8,"right")
    shop(371,18,10,"up")
    talk({{372,1,"496/2"},{372,2,"496/1"},{372,3,"496/0"},{372,4,"496/3"}})
    shop(372,17,6,"up")
    talk({{373,1,"497/17"},{373,2,"497/16"}})
    shop(373,21,9,"down")
    talk({{374,2,"498/0"},{374,3,"498/1"},{374,4,"498/2"}})
    shop(374,19,8,"down")
    shop(374,17,8,"down")
    talk({{375,0,"499/0"},{375,1,"499/1"}})
    vend(375,15,4,"499/3")
    lift(375,442,5,3,6,370)
    walk(FAR,8,13,"up")
  end}
  for _,phase in pairs(phases) do
    phase.after=function() assert(not game.menu and not game.events.thread,"Back in a Center") end
  end
  return phases
end
