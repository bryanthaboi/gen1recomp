-- Phases: allgifts sinjoh sinjohlate pichu gracidea moregifts celebi meteorite latios
-- The Mystery Gifts that lead somewhere in Johto and Kanto, from the title's
-- menu: Arceus to the Sinjoh Ruins, the Pichu at the shrine, Shaymin's flower
-- and Deoxys' stones. The deliveryman is asked with a full party first, and
-- the DS is switched off between the steps.
local MysteryGift=require("src.core.game4.MysteryGift")
local MART,FOREST,ALPH,STAGE,SINJOH,CABIN=227,117,113,522,521,523
local OLIVINE,VIOLET=77,73
local ARCEUS,PICHU,DEOXYS,SHAYMIN,CELEBI=493,172,386,492,251
local ENIGMA=536
local GRACIDEA=466
-- What Continue may do otherwise than a save from the menu.
local FRESH={"actors","save.hidden","save.vars.1638","save.vars.1639"}

return function(game,P)
  if not P.room then require("tests.drivers.heartgold_route.rooms")(game,P) end
  local tap,tick,walk=P.tap,P.tick,P.walk
  local function var(id) return P.player.vars[tostring(id)] or 0 end
  local function wait(what,why)
    for _=1,20000 do if what() then return end tick() end
    error("Nothing came of it: "..why)
  end
  -- The Mystery Gift menu looks at the keys once every other frame.
  local function press(...) for _,key in ipairs({...}) do tap(key);for _=1,6 do tick() end end end
  local function menu()
    wait(function()
      local title=game.title
      if title.mode=="menu" then return true end
      if not title.exitAt then tap("z") end
    end,"the main menu")
  end
  local function gift(species)
    for _,row in ipairs(MysteryGift.list) do if (row.species or row.item)==species then return row end end
    error("No gift with species "..species)
  end
  -- From the main menu to the DS that starts over with it. Answers with nil
  -- or the words that refused it.
  local function receive(row)
    menu()
    require("src.online.GiftFeed").fetch=function() return {status="ok",gifts=MysteryGift.list} end
    local before=game.title
    tap("down");tap("down");tap("z")
    local app=assert(game.pc,"The Mystery Gift menu")
    for _=1,40 do tick() end
    press("z")
    for _=2,({friend=1,wireless=2,wfc=3})[row.route] do press("down") end
    press("z","z")
    wait(function() return app.list and app.list.moved end,"the gifts of this way")
    while app.list.items[app.list.at][2].id~=row.id do press("down") end
    press("z","z")
    local kept
    wait(function()
      if game.title~=before then return true end
      kept=app.message or kept
      press("z")
      return app.list and not app.list.moved and not app.title
    end,"the start")
    if game.title==before then
      press("x");press("x")
      wait(function() return not game.pc end,"the title")
      return kept or "refused"
    end
    menu()
    assert(game.title.save.mysteryGift.received[tostring(row.id)],"Gift "..row.id.." is in the save")
  end
  -- Throws away every Wonder Card, whose presents were fetched.
  local function trash()
    menu()
    tap("down");tap("down");tap("z")
    local app=assert(game.pc,"The Mystery Gift menu")
    for _=1,40 do tick() end
    press("down","z")
    wait(function() return app.card end,"the cards")
    for _=1,30 do tick() end
    press("z")
    for _=1,MysteryGift.cards do
      press("down","z")
      for _=1,10 do tick() end
      press("up","z")
      for _=1,40 do tick() end
      if not app.card then break end
    end
    wait(function() return app.list and not app.card end,"the menu after the cards")
    assert(not MysteryGift.hasCard(app.player),"All cards are gone")
    for _=1,40 do tick() end
    press("x")
    wait(function() return not game.pc end,"the title")
  end
  local function mine(species)
    for i,mon in ipairs(P.player.party) do if mon.species==species then return i,mon end end
  end
  -- Switches off and goes on, with what the title was asked for in between.
  local function between(what)
    P.save()
    P.off()
    if what then what() end
    P.continue({"save.mysteryGift",unpack(FRESH)})
    P.fresh()
  end
  -- Leaves only these in the party, the first of them in the lead.
  local function party(map,x,z,...)
    P.party={...}
    P.rows("BILL","MOVE POK")
    walk(map,x,z,"up")
    P.choose=nil
    assert(not P.party,"The Boxes did not open")
    for i,mon in ipairs(P.player.party) do if mon.pid==(select(1,...)).pid and i>1 then P.lead(i) end end
  end
  P.between,P.gift,P.receive=between,gift,receive

  local function waiting() local n=0 for _ in pairs(P.player.mysteryGift.gifts) do n=n+1 end return n end
  local function flyer()
    for _,from in ipairs({P.player.party,P.player.box}) do
      for _,mon in ipairs(from) do for _,id in ipairs(mon.moves) do if id==19 then return mon end end end
    end
  end
  local function strongest(but)
    local best
    for _,from in ipairs({P.player.party,P.player.box}) do
      for _,mon in ipairs(from) do
        if mon~=but and not mon.egg and not mon.fateful and (not best or mon.level>best.level) then best=mon end
      end
    end
    return best
  end

  local function lead(species)
    local i=assert(mine(species),"Species "..species.." in the party")
    if i>1 then P.lead(i) end
  end
  local function nobody() end

  local phases={}
  -- Three cards are all that fit, and the deliveryman keeps what the party has
  -- no room for, also while the DS is off.
  phases.allgifts={needs=function()
    assert(P.player.dex and P.player.badges==16 and #P.player.party==6,"After Red, with a full party")
  end,run=function()
    P.fresh()
    local why
    between(function()
      receive(gift(ARCEUS));receive(gift(PICHU));receive(gift(SHAYMIN))
      why=receive(gift(DEOXYS))
      print("  the fourth: "..tostring(type(why)=="table" and why.text or why))
    end)
    assert(why and waiting()==3 and not P.player.mysteryGift.received[tostring(gift(DEOXYS).id)],"The fourth has to wait")
    local seen=#P.lines
    walk(MART,2,9,"up")
    print("  full party: "..table.concat(P.lines," / ",seen+1))
    assert(waiting()==3 and #P.player.party==6,"No room, and nothing is lost")
    between()
    assert(waiting()==3,"They still wait")
    party(226,11,13,flyer(),strongest(flyer()))
    walk(MART,2,9,"up")
    P.talk("up");P.talk("up")
    assert(waiting()==0,"All three were fetched")
    for _,species in ipairs({ARCEUS,PICHU,SHAYMIN}) do
      local _,mon=mine(species)
      assert(mon and mon.fateful and P.player.caught[tostring(species)],"Species "..species.." came")
    end
    between()
  end,after=function()
    assert(#P.player.party==5 and mine(ARCEUS) and mine(PICHU) and mine(SHAYMIN),"Three gifts in the party")
  end}
  -- With nobody but Arceus from the Ruins of Alph to the Sinjoh Ruins, and home
  -- with the one that was made there. The DS is off in between.
  local MYSTRI=0x40FB
  phases.sinjoh={needs=phases.allgifts.after,run=function()
    P.fresh()
    walk(OLIVINE,272,258)
    P.fly(VIOLET)
    local before=#P.player.party+#P.player.box
    local _,arceus=mine(ARCEUS)
    party(158,11,13,arceus)
    walk(ALPH,441,287)
    assert(var(MYSTRI)==1,"The ruins wait for an Arceus")
    P.step("up")
    P.settle()
    assert(P.player.map==STAGE and var(MYSTRI)==4,"On the stage")
    P.shot("stage")
    between()
    -- Off the stage, through the snow to the cabin, and back with Cynthia.
    walk(STAGE,16,30)
    P.step("down");P.settle()
    assert(P.player.map==SINJOH and var(MYSTRI)==5,"In the snow")
    walk(SINJOH,13,27,"down")
    assert(var(MYSTRI)==6,"The hiker goes in first")
    walk(SINJOH,20,26);P.step("up");P.settle()
    walk(CABIN,8,7,"up")
    assert(P.player.map==CABIN and var(MYSTRI)==7,"Cynthia")
    between()
    walk(CABIN,4,7);P.step("down");P.settle()
    walk(SINJOH,13,8);P.step("up");P.settle()
    walk(STAGE,16,20,"up")
    assert(var(MYSTRI)==8,"Cynthia tells about the three")
    between()
    P.shot("three")
    local kind=({[152]=483,[155]=484,[158]=487})[P.player.starter]
    local tile=({[483]={12,15},[484]={20,15},[487]={16,8}})[kind]
    walk(STAGE,tile[1],tile[2]+1)
    P.step("up");P.settle()
    local mon=P.player.party[2]
    assert(mon and mon.species==kind and mon.level==1 and var(MYSTRI)==10,"The new one")
    assert(#P.player.party==2 and #P.player.party+#P.player.box==before+1,"Nobody was lost")
    P.shot("made")
    between()
    print("  made "..kind.." on map "..P.player.map.." "..P.player.x.." "..P.player.z)
  end,after=nobody}
  -- With others in the party Cynthia sends the player away. The old man in the
  -- cabin has a way home, and the ruins open once more.
  phases.sinjohlate={needs=phases.allgifts.after,run=function()
    P.fresh()
    walk(OLIVINE,272,258)
    P.fly(VIOLET)
    lead(ARCEUS)
    walk(ALPH,441,287);P.step("up");P.settle()
    walk(STAGE,16,30);P.step("down");P.settle()
    walk(SINJOH,13,27,"down")
    walk(SINJOH,20,26);P.step("up");P.settle()
    walk(CABIN,8,7,"up")
    walk(CABIN,4,7);P.step("down");P.settle()
    walk(SINJOH,13,8);P.step("up");P.settle()
    walk(STAGE,16,20,"up")
    assert(var(MYSTRI)==7,"Only Arceus may step onto the stage")
    between()
    walk(STAGE,16,30);P.step("down");P.settle()
    walk(SINJOH,20,26);P.step("up");P.settle()
    walk(CABIN,2,4,"up")
    assert(P.at(60,695,397) and var(MYSTRI)==1,"Home in New Bark Town")
    between()
    local _,arceus=mine(ARCEUS)
    P.fly(VIOLET)
    party(158,11,13,arceus)
    walk(ALPH,441,287);P.step("up");P.settle()
    assert(P.player.map==STAGE and var(MYSTRI)==4,"The ruins open again")
    between()
  end,after=nobody}
  -- The Pichu of the gift leads to the shrine in Ilex Forest, where another one
  -- with a tuft on its ear waits: first without a place for it.
  local SPIKY=0x412B
  local AZALEA=74
  phases.pichu={needs=phases.allgifts.after,run=function()
    P.fresh()
    walk(OLIVINE,272,258)
    P.fly(AZALEA)
    local list={}
    for _,mon in ipairs(P.player.box) do if #list+#P.player.party<6 then list[#list+1]=mon end end
    local all={unpack(P.player.party)}
    for _,mon in ipairs(list) do all[#all+1]=mon end
    party(166,11,13,unpack(all))
    assert(#P.player.party==6,"A full party")
    lead(PICHU)
    walk(FOREST,16,56,"up")
    assert(var(SPIKY)==1 and #P.player.party==6,"No room, so they wait")
    between()
    party(166,11,13,unpack(all,1,5))
    lead(PICHU)
    walk(FOREST,15,57,"down")
    P.meet(FOREST,14)
    local mon=P.player.party[6]
    if not mon then P.meet(FOREST,15);mon=P.player.party[6] end
    assert(mon and mon.species==PICHU and mon.form==1 and var(SPIKY)==2,"It comes along")
    between()
  end,after=function()
    assert(var(SPIKY)==2 and P.player.map==FOREST,"The Pichu is with the player")
  end}
  -- Shaymin leads into the flower shop.
  phases.gracidea={needs=phases.allgifts.after,run=function()
    P.fresh()
    walk(OLIVINE,272,258)
    P.fly(76)
    lead(SHAYMIN)
    walk(184,5,7)
    assert((P.player.inventory[tostring(GRACIDEA)] or 0)==1,"The Gracidea")
    between()
    -- It only works in the daylight.
    local i,mon=mine(SHAYMIN)
    local bag=P.openBag(GRACIDEA)
    tap("z");tap("z")
    assert(bag.party,"Choose a Pokémon")
    P.card(bag.party,i)
    tap("z")
    for _=1,200 do tick() end
    for _=1,6 do if not game.menu then break end;tap("x") end
    P.closeMenu()
    local hour=tonumber(os.date("%H"))
    print("  form "..tostring(mon.form or 0).." at "..hour)
    assert((mon.form or 0)==(hour>=4 and hour<20 and 1 or 0),"The form by day and by night")
    between()
  end,after=nobody}
  -- The cards go, and three more gifts come.
  phases.moregifts={needs=phases.allgifts.after,run=function()
    P.fresh()
    between(function()
      trash()
      for _,what in ipairs({DEOXYS,CELEBI,ENIGMA}) do assert(not receive(gift(what)),"Gift "..what) end
    end)
    assert(waiting()==3,"Three presents")
    local _,starter=nil,strongest(flyer())
    party(226,11,13,starter,flyer())
    walk(MART,2,9,"up")
    P.talk("up");P.talk("up")
    assert(waiting()==0 and mine(DEOXYS) and mine(CELEBI),"Fetched")
    assert((P.player.inventory[tostring(ENIGMA)] or 0)==1,"With the stone")
    between()
  end,after=function() assert(mine(CELEBI) and mine(DEOXYS),"Celebi and Deoxys") end}
  -- Back in time with Celebi: a defeat by Giovanni first, then a victory.
  phases.celebi={needs=phases.moregifts.after,run=function()
    P.fresh()
    walk(OLIVINE,272,258)
    P.fly(AZALEA)
    local team={unpack(P.player.party)}
    local _,celebi=mine(CELEBI)
    party(166,11,13,celebi)
    P.losing,P.luck=true,"bad"
    walk(FOREST,16,56,"up")
    P.luck,P.losing=nil,nil
    assert(P.player.map==FOREST and P.log[#P.log]==700 and var(0x40FE)==0,"Giovanni won, and it is over")
    between()
    party(166,11,13,unpack(team))
    walk(166,8,13,"up")
    lead(CELEBI)
    P.luck=true
    walk(FOREST,16,56,"up")
    P.luck=nil
    assert(P.player.map==FOREST and var(0x40FE)==5,"Giovanni was beaten")
    between()
    assert(mine(CELEBI) and #P.player.party==#team,"Everybody came home")
  end,after=function() assert(var(0x40FE)==5,"Back from the past") end}
  local function pewter()
    if P.player.map==51 then return end
    walk(OLIVINE,272,258)
    P.fly(58);P.fly(51)
  end
  -- Deoxys and the four stones on Route 3.
  phases.meteorite={needs=phases.moregifts.after,run=function()
    P.fresh()
    pewter()
    for n=1,2 do
      if n==2 then lead(DEOXYS) end
      for _,stone in ipairs({{1102,115,1},{1100,122,3},{1094,121,2},{1093,115,0}}) do
        local best
        for _,side in ipairs({{0,1,"up"},{0,-1,"down"},{1,0,"left"},{-1,0,"right"}}) do
          local x,z=stone[1]+side[1],stone[2]+side[2]
          local path=P.path(11,x,z)
          if path and (not best or #path<best[4]) then best={x,z,side[3],#path} end
        end
        assert(best,"A way to the stone")
        walk(11,best[1],best[2],best[3])
        local _,mon=mine(DEOXYS)
        assert((mon.form or 0)==stone[3],"Form "..stone[3])
      end
      lead(DEOXYS)
    end
    between()
  end,after=function() assert(mine(DEOXYS),"Deoxys") end}
  -- Steven in the museum, and Latios or Latias outside.
  phases.latios={needs=phases.moregifts.after,run=function()
    P.fresh()
    pewter()
    P.trigger(471,25,7)
    assert(var(0x4083)==2,"Steven goes ahead")
    between()
    walk(51,1041,83)
    assert(var(0x4083)==3,"Steven outside")
    between()
    local seen=#P.log
    P.meet(51,9)
    assert(#P.log==seen+1 and P.pictured.foe.species==(game.version=="soulsilver" and 380 or 381)
      and P.pictured.foe.level==40,"Enigma Stone encounter at level 40")
    print("  met "..P.pictured.foe.species.." at level "..P.pictured.foe.level)
    between()
  end,after=function() assert(var(0x4083)>=4,"It was met") end}
  return phases
end
