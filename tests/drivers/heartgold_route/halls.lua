-- Phases: frontier recruits towersingle palmer towerlost towerdouble towerpartner factory hall castle arcade doubles records prizes tutor trainerhouse goldtower goldfactory goldcastle goldarcade
-- Behind Olivine, after Red: Route 40 and its gate, the Battle Frontier.
local Maps=require("src.core.game4.Maps")
local Inventory=require("src.core.game4.Inventory")
local Roster=require("src.core.game4.battle.Roster")
local Save=require("src.core.game4.frontier.Save")
local FRONTIER,GATE40,ACCESS,CENTER,TOWER,FACTORY,HALL,CASTLE,ARCADE=272,366,411,528,265,275,276,277,278
local MART,SILVER,CAVE,DONPHAN,GOLDUCK,SUDOWOODO=530,90,460,232,55,185
local OLIVINE,ROUTE40,PLATEAU=226,94,58

-- What a rest at a desk keeps otherwise than a save from the menu: the scene is
-- entered anew.
local RESTED={"save.flags.2406","save.flags.32","actors","save.vars.1638","save.vars.1639","save.hidden","save.roamers.history"}

return function(game,P)
  require("tests.drivers.heartgold_route.rooms")(game,P)
  local walk=P.walk
  local function flag(id) return P.player.flags[tostring(id)]==true end
  local function var(id) return P.player.vars[tostring(id)] or 0 end
  local phases={}
  -- On foot from Olivine, back by air, there by air, and out on foot again.
  phases.frontier={needs=function()
    assert(flag(0x964) and P.player.badges==16,"After Red")
    assert(not flag(0x9CB) and not flag(0x9CF),"Never been to the Frontier")
  end,run=function()
    walk(OLIVINE,8,13,"up")
    walk(GATE40,5,10)
    walk(ACCESS,14,30)
    P.shot("access")
    assert(flag(0x9CF),"Been there")
    walk(FRONTIER,48,45)
    P.shot("frontier")
    assert(flag(0x9CB),"On the Fly map")
    P.fly(77)
    P.fly(ACCESS)
    assert(P.at(ACCESS,8,15),"Before the Center")
    walk(CENTER,8,13,"up")
    walk(ROUTE40,238,268)
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(P.player.map==CENTER and flag(0x9CB) and P.player.spawn==25,"At the Frontier's Center")
  end}
  -- A team for the Frontier: two Donphan and a Golduck from Mt. Silver, who
  -- come with the strongest one and whoever flies. The others wait in the Box.
  local function balls()
    P.shopping=2
    walk(MART,4,6,"left")
    P.shopping=nil
  end
  local function hunt(map,x,z,species,slot)
    local p,n=P.player,0
    local before=#p.party+#p.box
    walk(map,x,z)
    P.catching=species
    game.world.random=function(...)
      if select("#",...)~=1 or ...~=100 then return math.random(...) end
      n=n+1
      return n%3==0 and slot or 1
    end
    for _=1,200 do
      if not P.catching then break end
      for _,dir in ipairs({"up","down","left","right"}) do
        local to=game.world:step(p.map,p.x,p.z,dir,p.starter,p.liftUp,p)
        local kind=to and not to.warp and game.world:tile(to.map,to.x,to.z)%256
        if to and to.map==map and (kind==2 or kind==8) then P.step(dir) break end
      end
    end
    game.world.random=P.quiet
    assert(not P.catching and #p.party+#p.box==before+1 and p.caught[tostring(species)],"Caught species "..species)
  end
  -- Somebody of the player's, by species: the strongest, or the nth of them.
  local function mine(species,nth)
    local list={}
    for _,from in ipairs({P.player.party,P.player.box}) do
      for _,mon in ipairs(from) do if type(species)=="table" and species[mon.species] or mon.species==species then list[#list+1]=mon end end
    end
    table.sort(list,function(a,b) if a.level~=b.level then return a.level>b.level end return a.pid<b.pid end)
    return list[nth or 1]
  end
  local function place(mon)
    for i,one in ipairs(P.player.party) do if one==mon then return i end end
  end
  local starters={[154]=true,[157]=true,[160]=true}
  -- Takes the party out of the Boxes at the Frontier's Center.
  local function gather(...)
    P.party={...}
    P.rows("BILL","MOVE POK")
    walk(CENTER,11,13,"up")
    P.choose=nil
    assert(not P.party,"The Boxes did not open")
  end
  phases.recruits={needs=phases.frontier.after,run=function()
    balls()
    walk(ACCESS,10,17)
    P.fly(SILVER)
    walk(514,8,13,"up")
    hunt(CAVE,20,21,DONPHAN,83)
    hunt(CAVE,20,21,DONPHAN,83)
    hunt(CAVE,20,21,GOLDUCK,92)
    walk(SILVER,811,262)
    P.fly(ACCESS)
    gather(mine(starters),mine(DONPHAN),mine(GOLDUCK),mine(DONPHAN,2),mine({[16]=true,[17]=true,[18]=true,[163]=true,[164]=true}),mine(SUDOWOODO))
    if not P.knower(57) then P.teach(422,place(mine(GOLDUCK))) end
    P.teach(407,place(mine(DONPHAN)))
    P.teach(423,place(mine(DONPHAN,2)))
    -- Each holds something else, which has to come back from every challenge.
    local held=0
    for id=213,327 do
      if held<4 and (P.player.inventory[tostring(id)] or 0)>0 and Inventory.holdable(game.cart,id) then
        held=held+1
        if (P.player.party[held].item or 0)==0 then P.hold(id,held) end
      end
    end
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(#P.player.party==6 and place(mine(DONPHAN,2)) and place(mine(GOLDUCK)) and P.knower(19),"A team for the Frontier")
  end}
  -- ------- the desks

  local desks={tower={TOWER,15,6,"up"},partner={TOWER,11,6,"up"},factory={FACTORY,21,7,"up"},hall={HALL,7,9,"left"},
    castle={CASTLE,6,9,"left"},arcade={ARCADE,14,6,"up"}}
  local function points() return Save.points(P.player) end
  -- One visit to a desk, up to where the player walks again or the DS starts
  -- over. Answers with the trainers that were fought.
  -- What the player's own have, which no challenge may change.
  local function own()
    local out={}
    for i,mon in ipairs(P.player.party) do
      local ids={}
      for _,id in ipairs(mon.moves) do ids[#ids+1]=type(id)=="table" and id.id or id end
      out[i]=table.concat({mon.species,mon.level,mon.exp or 0,mon.pid,mon.item or 0,table.concat(ids,"/")}," ")
    end
    for id,n in pairs(P.player.inventory) do out[#out+1]=id.." x"..n end
    out[#out+1]="money "..P.player.money
    table.sort(out)
    return table.concat(out,"\n")
  end
  local function challenge(where,team,...)
    local before=own()
    local slots={}
    for i,mon in ipairs(team or {}) do slots[i]=assert(place(mon),"In the party") end
    P.team=team and slots
    P.bouts=0
    P.rows(...)
    local first=#P.log
    P.fresh()
    walk(unpack(desks[where]))
    P.choose=nil
    if P.player and not game.title then
      assert(own()==before,"The challenge changed something:\n"..before.."\nto\n"..own())
    end
    local met={}
    for i=first+1,#P.log do met[#met+1]=P.log[i] end
    print("  "..where..": "..table.concat(met," ").."; "..(P.player and points() or "?").." BP")
    return met
  end
  -- What the player says to the rooms' menus: goes on, but for one answer
  -- before a battle, by its number in this visit. Nobody keeps videos.
  local function answers(before,words)
    P.pick=function(lines)
      for i,text in ipairs(lines) do
        if text=="REST" and before==P.bouts+1 then return words end
        -- The Castle's screens are looked into once each, before a battle.
        if text=="OPPONENT" then return P.visits and table.remove(P.visits,1) or "BATTLE" end
      end
      return 0
    end
  end
  local function single() return {mine(starters),mine(DONPHAN),mine(GOLDUCK)} end
  -- Wins sets until a streak is that long. A lost one starts at the bottom.
  local function streak(where,team,stat,goal,...)
    local began,lost,most=os.clock(),0,goal>21 and 200 or 10
    while Save.stat(P.player,stat)<goal do
      local held=Save.stat(P.player,stat)
      if #challenge(where,team(),...)<(where=="hall" and 10 or 7) or Save.stat(P.player,stat)<=held then
        lost=lost+1
        print(("  streak lost at %d, %d times so far"):format(Save.stat(P.player,stat),lost))
        assert(lost<most,"Never came to "..goal.." wins")
      end
    end
    print(("  streak of %d after %d losses, %.0f s"):format(goal,lost,os.clock()-began))
  end
  phases.towersingle={needs=phases.recruits.after,run=function()
    answers(4,"REST")
    P.luck=true
    local bp=points()
    local met,before=challenge("tower",single(),"SINGLE","CHALLENGE")
    assert(#met==3 and game.title,"Three battles, and a rest")
    answers()
    P.continue(RESTED)
    P.luck=nil
    assert(#P.log==7 and P.player.map==TOWER,"Continue goes on with the other four")
    assert(Save.stat(P.player,1)==7 and Save.flag(P.player,8) and points()==bp+3,"A streak of seven, for 3 BP")
  end,after=function()
    assert(Save.stat(P.player,0)>=7,"The record of the single battles")
  end}
  phases.palmer={needs=phases.towersingle.after,run=function()
    answers()
    P.luck=true
    streak("tower",single,1,21,"SINGLE","CHALLENGE")
    assert(P.log[#P.log]==305,"Battle 21 is against Palmer")
    assert(Save.flag(P.player,13),"His silver trophy")
    P.luck=nil
  end,after=function()
    assert(Save.stat(P.player,0)>=21,"A record of 21 single battles")
  end}
  phases.towerlost={needs=phases.palmer.after,run=function()
    answers()
    P.luck="bad"
    local met=challenge("tower",single(),"SINGLE","CHALLENGE")
    P.luck=nil
    assert(#met<7 and not Save.flag(P.player,8),"Lost, and the streak with it")
    -- What was won before the loss counts.
    local record=Save.stat(P.player,0)
    P.save()
    P.off();P.continue()
    -- Given up before the third battle, which keeps what was won until then.
    answers(3,"RETIRE")
    met=challenge("tower",single(),"SINGLE","CHALLENGE")
    assert(#met==2 and Save.stat(P.player,1)==2 and not Save.flag(P.player,8),"Given up")
    -- The power goes in the second battle. The guide notices.
    answers()
    P.power=2
    local bp=points()
    met=challenge("tower",single(),"SINGLE","CHALLENGE")
    assert(#met==2 and game.title,"Switched off")
    P.continue(RESTED)
    assert(P.player.map==TOWER and Save.stat(P.player,1)==0 and not Save.flag(P.player,8),"The challenge is over")
    assert(Save.stat(P.player,0)==record and points()==bp,("The record %d and the points %d became %d and %d"):format(record,bp,Save.stat(P.player,0),points()))
    challenge("tower",single(),"SINGLE","CHALLENGE")
  end,after=function() assert(Save.stat(P.player,0)>=21,"The record stays") end}
  phases.towerdouble={needs=phases.towersingle.after,run=function()
    P.luck=true
    -- Now and then two of the foes get the better of them.
    for try=1,6 do
      answers(3,"REST")
      local met=challenge("tower",{mine(starters),mine(DONPHAN),mine(GOLDUCK),mine(SUDOWOODO)},"DOUBLE","CHALLENGE")
      if game.title then
        assert(#met==2,"A rest after two double battles")
        answers()
        P.continue(RESTED)
      end
      if Save.stat(P.player,3)==7 then break end
      print("  the double battles were lost, "..try.." times so far")
    end
    P.luck=nil
    assert(#P.log>=7 and Save.stat(P.player,3)==7,"Seven double battles")
  end,after=function() assert(Save.stat(P.player,2)>=7,"The record of the double battles") end}
  -- Two of one's own and one of the five who wait in the partners' room.
  phases.towerpartner={needs=phases.towerdouble.after,run=function()
    P.refuse="communicate with a friend"
    P.luck=true
    -- In, and out again by the attendant without a partner.
    local before=own()
    challenge("partner",{mine(starters),mine(DONPHAN)},"CHALLENGE")
    assert(P.player.map==271,"Where the partners wait")
    P.fresh()
    local desk=game.world:object(271,0)
    walk(271,desk.x,desk.z+1,"up")
    assert(P.player.map==TOWER and own()==before and #P.log==0,"Out of the room, with everything")
    walk(TOWER,11,9)
    challenge("partner",{mine(starters),mine(DONPHAN)},"CHALLENGE")
    P.refuse=nil
    assert(P.player.map==271,"In again")
    answers(3,"REST")
    P.fresh()
    for _,o in ipairs(game.world:objects(271)) do
      if o.id==3 and P.player.map==271 then walk(271,o.x,o.z+1,"up") end
    end
    assert(#P.log==2 and game.title,"A rest after two battles with a partner")
    answers()
    P.continue(RESTED)
    P.luck=nil
    assert(#P.log==7 and P.player.map==TOWER and Save.stat(P.player,5)==7,"Seven battles with a partner")
  end,after=function() assert(Save.stat(P.player,4)>=7,"The record with a partner") end}
  -- What happens at the other four desks: a rest and Continue, the streak up to
  -- the Frontier Brain, a loss, giving up and a power cut. stat is the number
  -- of the streak, best that of the record.
  local function play(where,stat,best,print,team,goal,brain,...)
    local set=where=="hall" and 10 or 7
    local before=own()
    answers(3,"REST")
    P.luck=true
    local met=challenge(where,team(),...)
    assert(#met==2 and game.title,"A rest after two battles")
    answers()
    P.continue(RESTED)
    assert(#P.log==set and Save.stat(P.player,stat)==set and own()==before,"Continue goes on with the others")
    assert(points()>0,"Battle Points for the first set")
    P.save();P.off();P.continue(RESTED)
    streak(where,team,stat,goal,...)
    assert(P.log[#P.log-goal%set]==brain,"The Frontier Brain came")
    assert(var(print)==2,"The silver print: "..var(print))
    -- Even with bad luck a strong team wins a set or two.
    P.luck="bad"
    for _=1,8 do
      met=challenge(where,team(),...)
      if #met<set then break end
    end
    P.luck=nil
    assert(#met<set and not Save.going(P.player,where,0),"Lost, and the streak with it")
    P.save();P.off();P.continue(RESTED)
    answers(2,"RETIRE")
    P.luck=true
    met=challenge(where,team(),...)
    assert(#met==1 and not Save.going(P.player,where,0),"Given up")
    -- The power goes in the second battle. The one at the desk notices.
    answers()
    P.power=2
    local bp,record=points(),Save.stat(P.player,best)
    met=challenge(where,team(),...)
    assert(#met==2 and game.title,"Switched off")
    P.continue(RESTED)
    assert(P.player.map==desks[where][1] and not Save.going(P.player,where,0),"The challenge is over")
    assert(Save.stat(P.player,best)==record and points()==bp and own()==before,"All else stays")
    P.luck=nil
  end
  local function nobody() end
  -- The three rentals with the best stats, and no trades.
  local function rentals(s)
    local list,worth={0,1,2,3,4,5},{}
    for i,record in ipairs(s.party) do
      local mon=Roster.mon(game.cart,record)
      worth[i-1]=mon.maxHp+mon.speed+math.max(mon.attack,mon.specialAttack)*2
    end
    table.sort(list,function(a,b) return worth[a]>worth[b] end)
    return list
  end
  phases.factory={needs=phases.recruits.after,run=function()
    P.rent=rentals
    play("factory",11,10,0x404E,nobody,21,309,"SINGLE","50","CHALLENGE")
  end,after=function() assert(Save.stat(P.player,10)>=21,"The Factory's record") end}
  phases.hall={needs=phases.recruits.after,run=function()
    play("hall",35,34,0x404F,function() return {mine(P.luck=="bad" and GOLDUCK or starters)} end,50,307,"SINGLE","CHALLENGE","YES")
  end,after=function() assert(Save.species(P.player,0,mine(starters).species)>=50,"The Hall's record") end}
  phases.castle={needs=phases.recruits.after,run=function()
    P.visits={"SELF","OPPONENT","BATTLE","SELF","OPPONENT"}
    play("castle",71,70,0x4050,single,21,313,"SINGLE","CHALLENGE")
  end,after=function() assert(Save.stat(P.player,70)>=21,"The Castle's record") end}
  phases.arcade={needs=phases.recruits.after,run=function()
    play("arcade",95,94,0x4051,single,21,311,"SINGLE","CHALLENGE")
  end,after=function() assert(Save.stat(P.player,94)>=21,"The Arcade's record") end}
  -- One set of double battles in each of the four.
  phases.doubles={needs=function() assert(var(0x4051)==2,"The Arcade's print") end,run=function()
    P.rent,P.visits=rentals,nil
    answers()
    P.luck=true
    for _,row in ipairs({{"factory",nobody,7,"DOUBLE","50","CHALLENGE"},{"castle",single,7,"DOUBLE","CHALLENGE"},
      {"arcade",single,7,"DOUBLE","CHALLENGE"},
      {"hall",function() return {mine(DONPHAN),mine(DONPHAN,2)} end,10,"DOUBLE","CHALLENGE","YES"}}) do
      local bp=points()
      local met
      for _=1,30 do
        met=challenge(row[1],row[2](),unpack(row,4))
        if #met==row[3] then break end
      end
      assert(#met==row[3] and P.player.map==desks[row[1]][1] and points()>=bp,"A set of doubles in the "..row[1])
    end
    P.luck=nil
    P.save();P.off();P.continue(RESTED)
  end,after=nobody}
  -- The second visits, with other teams, for the gold prints. They take many
  -- streaks and minutes, so they are only played when they are asked for.
  for name,row in pairs({goldtower={"tower",single,1,0,0x404D,306,"SINGLE","CHALLENGE"},
    goldfactory={"factory",nobody,11,10,0x404E,310,"SINGLE","50","CHALLENGE"},
    goldcastle={"castle",single,71,70,0x4050,314,"SINGLE","CHALLENGE"},
    goldarcade={"arcade",single,95,94,0x4051,312,"SINGLE","CHALLENGE"}}) do
    phases[name]={needs=function() assert(var(row[5])==2,"The silver print first") end,run=function()
      answers()
      P.rent,P.visits=rentals,nil
      P.luck=true
      streak(row[1],row[2],row[3],49,unpack(row,7))
      P.luck=nil
      assert(P.log[#P.log]==row[6],"Battle 49 was against "..P.log[#P.log])
      assert(var(row[5])==4,"The gold print: "..var(row[5]))
      P.save();P.off();P.continue(RESTED)
    end,after=function() assert(Save.stat(P.player,row[4])>=49,"A record of 49") end}
  end
  -- The five record boards, for single and double battles and with a partner.
  phases.records={needs=phases.palmer.after,run=function()
    local before=own()
    for _,at in ipairs({{TOWER,13,6,1},{FACTORY,22,7,2},{HALL,7,9,5},{CASTLE,6,9,4},{ARCADE,16,6,6}}) do
      for mode,words in pairs({[0]="SINGLE","DOUBLE","MULTI"}) do
        P.boards,P.once={},true
        P.rows(words)
        walk(at[1],at[2],at[3],"up")
        for _,seen in ipairs(P.boards) do print("  board "..table.concat(seen," ",1,2).." "..(seen[3] or "")) end
        local none=at[1]==HALL and mode>1
        assert(none and #P.boards==0 or not none and #P.boards==1 and P.boards[1][1]==at[4] and P.boards[1][2]==mode,"The board of place "..at[4])
      end
    end
    P.boards,P.choose,P.once=nil,nil,nil
    assert(own()==before,"Looking changes nothing")
  end,after=nobody}
  -- What the points buy: an item, a TM, scratch cards until one wins, and a
  -- move from a tutor.
  local function count(id) return P.player.inventory[tostring(id)] or 0 end
  phases.prizes={needs=phases.palmer.after,run=function()
    P.once=true
    local function buy(x,z,dir,...)
      local before,bp={},points()
      for id in pairs(P.player.inventory) do before[id]=count(id) end
      P.rows(...)
      walk(FRONTIER,x,z,dir)
      P.choose=nil
      local got
      for id in pairs(P.player.inventory) do
        if count(id)~=(before[id] or 0) then got=(got and got..", " or "")..id.." x"..count(id)-(before[id] or 0) end
      end
      print("  bought "..tostring(got).." for "..bp-points().." BP")
      return got,bp-points()
    end
    local got,paid=buy(47,43,"left","TRAINING ITEMS #1","PROTEIN","YES")
    assert(got and paid==1,"An item for 1 BP")
    local bp=points()
    P.rows("TRAINING ITEMS #1","RARE CANDY","YES")
    walk(FRONTIER,47,43,"left")
    assert(bp<48 and points()==bp and P.told("enough BP") or bp>=48 and points()==bp-48,"48 points or no candy")
    for _=1,12 do
      if points()<1 then break end
      buy(47,37,"left","SCRATCH","YES")
    end
    P.choose=nil
  end,after=nobody}
  -- The starter learns whatever the first tutor row sells.
  phases.tutor={needs=phases.prizes.after,run=function()
    P.once=true
    P.shown=place(mine(starters))
    local function moves() return table.concat(mine(starters).moves," ") end
    local before,bp=moves(),points()
    if bp<48 then print("  only "..bp.." BP") end
    P.rows(" BP","YES")
    walk(531,8,7,"up")
    P.choose,P.shown=nil,nil
    print("  "..before.." -> "..moves().." for "..bp-points())
    assert(bp<48 or moves()~=before and points()<bp,"A move for points")
  end,after=nobody}
  -- One battle a day against Cal in the basement, by the Frontier's rules.
  phases.trainerhouse={needs=phases.recruits.after,run=function()
    walk(ACCESS,10,17)
    P.fly(PLATEAU) -- Fly crosses into Kanto from there only
    P.fly(50)
    local before,seen=own(),#P.log
    P.losing,P.luck=true,true
    local bp=points()
    P.fresh()
    walk(499,8,12,"up")
    P.luck=nil
    assert(#P.log==seen+1 and own()==before,"A battle that changes nothing")
    print("  "..(P.lost and "lost" or "won").." against Cal")
    assert(points()==bp+(P.lost and 0 or 1),"A win is worth a point")
    P.fresh()
    walk(498,13,4)
    walk(499,8,12,"up")
    P.losing=nil
    assert(#P.log==seen+1,"Only one a day")
  end,after=nobody}
  return phases
end
