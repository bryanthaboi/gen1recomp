-- The hands of the HeartGold route driver: it plays with key presses only
-- and reads the game to decide which key comes next. Encounter and battle
-- rolls are controlled so that a run can be repeated. Nothing else is.
local Choices=require("src.core.game4.field.Choices")
local SaveData=require("src.core.SaveData")
local Checkpoints=require("tests.drivers.heartgold_route.checkpoints")
local Hatch=require("src.core.game4.field.Hatch")
local TradeFilm=require("src.core.game4.field.TradeFilm")
local Blackout=require("src.core.game4.field.Blackout")
local ForgetMove=require("src.core.game4.ForgetMove")
local Inventory=require("src.core.game4.Inventory")
local Medicine=require("src.core.game4.battle.Medicine")
local Roster=require("src.core.game4.battle.Roster")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local Time=require("tests.drivers.heartgold_route.time")
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local keys={"up","down","left","right"}

return function(game,opts)
  local P={potions=0,log={},saving=opts.phase=="gym"}
  Fighter.game=game
  local p
  function P.tick() coroutine.yield() end
  -- The Bag, the party, the Pokégear and saving take no keys while they write a
  -- message, blink or change over.
  local answered
  local function writing(words)
    local message=words and words.message
    return message and message.shown and message.shown<#message.text
  end
  local function busy()
    if game.pressing then return true end
    local menu=game.menu
    if not menu then return end
    local saving,panel=menu.saving,type(menu.panel)=="table" and menu.panel or menu
    if saving then return not saving.prompt or saving.prompt==answered end
    if panel.party then return end
    return panel.flash or panel.change or panel.slide or panel.pocket and writing(panel.words)
  end
  function P.tap(key)
    answered=game.menu and game.menu.saving and game.menu.saving.prompt
    game:keypressed(key)
    game:keyreleased(key)
    P.tick()
    for _=1,900 do if not busy() then break end;P.tick() end
  end
  -- The key that leads to a row of a list. With two screens a long one is
  -- buttons in two columns.
  function P.toRow(list,row)
    if Choices.list(game) and #list.items>4 and list.cursor%2~=row%2 then return row%2==0 and "right" or "left" end
    return list.cursor<row and "down" or "up"
  end
  -- The Boxes fade in first and move something after every key.
  function P.box(...)
    for _,key in ipairs({false,...}) do
      if key then P.tap(key) end
      for _=1,90 do if game.pc then P.tick() end end
    end
  end
  local tap,tick=P.tap,P.tick
  function P.shot(name,precise)
    if not opts.captures then return end
    -- Render this frame before fast-forward can skip a camera or light cue.
    local speed=game.driverSpeed
    if P.observe or precise then game.driverSpeed=1 end
    game.capturePath=opts.captures.."/"..(opts.phase or "").."_"..name..".png"
    for _=1,240 do if not game.capturePath then break end;tick() end
    game.driverSpeed=speed
    assert(not game.capturePath,"Missing capture "..name)
  end
  local shot=P.shot

  function P.naming()
    shot("name_"..game.namingScreen.kind)
    if game.namingScreen.kind=="player" then
      local sequence=opts.lyra and ("down right z down right right right z up right right right z "
        .."up left left left left left left left z")
        or ("right right right right z down right right right right right z up left left z "
        .."left left left left left left left z down right right right z")
      for key in sequence:gmatch("%S+") do tap(key) end
    end
    tap("escape")
    tap("z")
  end

  -- Rolls: no wild Pokémon unless a phase asks for one, and an average
  -- result for everything decided inside a battle.
  function P.quiet(...)
    -- Only suppress encounter checks. Roamer locations and IVs use this
    -- same generator with smaller ranges.
    if select("#",...)==1 and ...==100 then return 100 end
    return math.random(...)
  end
  local turns={}
  local function roll(n)
    if n==65536 then return 1 end
    -- Small chances take turns, or confusion and paralysis would always win
    -- and ice would never melt.
    if n>=2 and n<=5 then turns[n]=(turns[n] or 1)%n+1 return turns[n] end
    return math.max(1,math.floor(n*0.4))
  end

  function P.start(player)
    p=player
    P.player=p
    game.world.random=P.quiet
  end

  -- Battles -------------------------------------------------------------
  -- Moves a cursor of the battle's lower screen to one of its buttons, along
  -- the way its own arrow keys take.
  local function aim(panel,want)
    -- Some keys go back to where the cursor came from, so that counts too.
    local queue,seen,next_={{at=panel.cursor,last=panel.last}},{},1
    local found
    while queue[next_] and not found do
      local state=queue[next_]
      next_=next_+1
      if state.at==want then found=state break end
      for _,dir in ipairs(keys) do
        local shadow=setmetatable({cursor=state.at,last=state.last or false,sheets=1},{__index=panel})
        shadow:_move(delta[dir][1],delta[dir][2])
        local last=shadow.last or nil
        local id=shadow.cursor..":"..tostring(last)
        if not seen[id] then
          seen[id]=true
          queue[#queue+1]={at=shadow.cursor,last=last,dir=dir,from=state}
        end
      end
    end
    assert(found,"No way to button "..want.." on the "..panel.page.." page")
    local path={}
    while found.dir do table.insert(path,1,found.dir);found=found.from end
    for _,dir in ipairs(path) do tap(dir) end
    assert(panel.cursor==want,"Button "..want.." on the "..panel.page.." page")
  end
  -- The list of the party has those that are out first.
  local function aimMember(panel,member) aim(panel,assert(panel:place(member),"Member "..member)) end
  local function pickMove(b,best)
    if b.cursor%2==0 then tap("left") end
    if b.cursor>2 and best<=2 then tap("up") end
    if b.cursor<=2 and best>2 then tap("down") end
    if best%2==0 then tap("right") end
    assert(b.cursor==best,"Wrong move")
    tap("z")
  end
  -- Bag, pocket, sheet, item, then the party member it is for.
  local function useItem(b,id,member)
    local count=Inventory.count(p,id)
    tap("left");tap("z")
    local panel=b.panel
    assert(panel and panel.page=="bag","Battle bag")
    local pocket
    for i=1,4 do if not pocket and Medicine.listed(game.cart,id,i) then pocket=i end end
    aim(panel,assert(pocket,"Item "..id.." is not for battles"))
    tap("z")
    local want
    for i,item in ipairs(panel.items) do if item==id then want=i end end
    assert(want,"Item "..id.." is not in the battle bag")
    -- Past the edge of the list comes the next page.
    while panel.sheet~=math.ceil(want/6) do tap("right") end
    aim(panel,(want-1)%6+1)
    tap("z");tap("z")
    assert(panel.page=="party" and panel.medicine==id,"Choose who gets item "..id)
    aimMember(panel,member)
    tap("z")
    -- The item waits for its turn, behind that of a faster trainer or partner.
    assert(b.phase~="choose" or b.double or Inventory.count(p,id)==count-1,"Item "..id.." was not used")
    P.potions=P.potions+1
  end
  -- Sends in a party member of the player's own accord.
  local function change(b,member)
    tap("right");tap("z")
    local panel=b.panel
    assert(panel and panel.page=="party" and not panel.forced,"Battle party")
    aimMember(panel,member)
    tap("z")
    assert(panel.page=="shift","The menu of member "..member)
    tap("z")
    assert(not b.panel,"The switch was refused")
    P.switches=(P.switches or 0)+1
  end
  -- The place of the weakest move in a list, never that of an HM or one that a
  -- leg wants to keep (P.keep, by number). A move of the Pokémon's own type
  -- counts for more.
  local function weakest(moves,kind)
    local worst,least
    for i,m in ipairs(moves) do
      local power=m.power*(m.type==kind and 1.5 or 1)
      if not Inventory.locked(m.id) and not (P.keep and P.keep[m.id]) and (not least or power<least) then worst,least=i,power end
    end
    return worst,least
  end
  -- Gives up the weakest of the four moves, or the new one if that is no better.
  local function learn(panel)
    local mon=panel.mon
    local worst,least=weakest(mon.moves,mon.primary)
    local new=panel.newMove
    if not worst or new.power*(new.type==mon.primary and 1.5 or 1)<=least then worst=5 end
    if worst==5 then tap("down");tap("down")
    else
      if worst%2==0 then tap("right") end
      if worst>2 then tap("down") end
    end
    assert(panel.cursor==worst,"Move to give up")
    print("learning",panel.newMove.id,worst<5 and "in place of "..mon.moves[worst].id or "refused")
    tap("z")
  end
  local touched
  local function touch(b)
    local x,y,scale=require("src.core.game4.Preferences").viewport(true)
    game:touchpressed(1,x+256*scale,y+150*scale)
    assert(b.menu=="field","upper display accepted a command")
    game:touchpressed(1,x+256*scale,y+(384+150)*scale)
    assert(b.menu=="moves","Fight should open from the initial prompt in one tap")
    tap("f6")
    assert(not game.dualScreen and b.menu=="moves")
    tap("f6")
    assert(game.dualScreen and b.menu=="moves")
    tap("x")
    touched=true
    print(game.label..": Fight touch and live layout switch passed")
  end
  -- What was tried in this battle, by foe.
  local state
  local function incoming(b)
    if b.double or not b.trainer then return b.foe end
    return b.foe.hp>0 and b.foe or b.trainer.party[b.enemyIndex+1] or b.foe
  end
  local function note(b,what)
    if os.getenv("HEARTGOLD_ORDERS")=="1" then
      local function side(m)
        local v=m.volatile or m
        return ("%s L%d %d/%d%s%s"):format(m.name,m.level,m.hp,m.maxHp,m.status and " "..m.status or "",
          (v.confused or 0)>0 and " confused" or "")
      end
      print(("  %s against %s: %s, stuck %d"):format(side(b.ally),side(b.foe),what,state.idle and state.idle.turns or 0))
    end
  end
  -- The offer to change before the next foe comes costs nothing.
  local function shift(b)
    local foe=incoming(b)
    local best=Fighter.bench(b,foe,true)[1]
    if best and best.rate>1 and Fighter.rate(b.ally,foe,Fighter.weather(b))<=1 then return best.index end
  end
  local function battle(b)
    if P.luck then P.lean(b) end
    b.random=P.dice or P.luck and P.lucky or roll
    if b.phase~="choose" or b.tutorialMode then return tap("z") end
    if not state or state.battle~=b then state={battle=b,swaps={},revived={}} end
    -- Before the first command: both sides are out and the transition is over.
    if P.pictured~=b then
      P.pictured=b
      shot((b.trainer and "trainer_"..b.trainer.id or "wild_"..b.foe.name):lower())
    end
    if b.options then
      if b.options.first==940 then shot("nickname");return tap("x") end
      if b.options.first==1215 then
        if b.trainer.id==20 then shot("shift") end
        local member=shift(b)
        if not member then return tap("x") end
        note(b,"shift to member "..member)
        tap("z")
        aimMember(b.panel,member)
        tap("z");tap("z")
        P.switches=(P.switches or 0)+1
        return
      end
      -- Learn it, or give up on it, and send out the next Pokémon.
      local first=b.options.first
      assert(first==1181 or first==1186 or first==1217,"Unknown battle prompt "..first)
      return tap("z")
    end
    if b.panel then
      -- What medicine did for one that isn't on the field is told right there.
      if b.panel.rise then return tick() end
      if b.panel.notice then return tap("z") end
      if b.panel.page=="learn" then return learn(b.panel) end
      assert(b.panel.forced or b.panel.page=="forget",b.panel.page)
      if b.panel.forced then
        -- The key for the last message may have opened somebody's menu.
        if b.panel.page~="party" then return tap("x") end
        local best=Fighter.replacement(b,incoming(b))
        if best then note(b,"send out member "..best.index);aimMember(b.panel,best.index) end
        tap("z")
      end
      return tap("z")
    end
    if b.menu=="target" then
      -- The first opponent is on the right.
      local foe=b:livingFoes()[state.target or 1]
      if (b.pendingMove.target or 0)==0 and foe then
        local place=2*foe.slot
        if b.cursor%2==1 then tap("up") end
        if b.cursor~=place then tap(place==4 and "left" or "right") end
      end
      return tap("z")
    end
    local volatile=b.ally.volatile or b.ally
    if b.menu=="field" and (b.ally.rolling or volatile.rolling) then return tap("z") end
    if b.menu=="field" and game.dualScreen and not touched and not b.double then touch(b)
    elseif b.menu=="field" then tap("z") end
    -- Anybody, or only one kind, by its number. P.ball names the Ball.
    if P.catching and not b.trainer and (P.catching==true or P.catching==b.foe.species) then
      tap("left");tap("z")
      shot("battle_bag")
      tap("right");tap("z")
      for i,item in ipairs(b.panel.items) do
        if item==P.ball then
          for _=2,math.ceil(i/6) do aim(b.panel,8);tap("z") end
          aim(b.panel,(i-1)%6+1)
        end
      end
      tap("z");tap("z")
      P.catching=false
      return
    end
    -- Turns in a row in which the active Pokémon meant to attack and did not.
    local idle=state.idle
    if not idle or idle.ally~=b.ally then idle={ally=b.ally,turns=0};state.idle=idle end
    local spent=0
    for _,n in pairs(b.ally.pp) do spent=spent+n end
    if spent~=idle.pp or not b.ally.status then idle.turns=0
    elseif idle.fought then idle.turns=idle.turns+1 end
    idle.pp=spent
    local order,plan=Fighter.order(b,state)
    idle.fought=order.kind=="fight"
    -- One drink early in the first phase, so that every run uses the battle
    -- bag. Nothing is drunk in the field before that.
    if order.kind=="fight" and P.saving and b.ally.hp<b.ally.maxHp then
      local id=Fighter.sip(p,b.ally.maxHp-b.ally.hp)
      if id then order={kind="item",id=id,member=b.active} end
    end
    note(b,("%s %s (needs %s, gets %s, takes %.0f)"):format(order.kind,
      tostring(order.kind=="fight" and b.moves[order.move].id or order.id and order.id.." for "..order.member or order.member),
      tostring(plan.need),tostring(plan.got),plan.theirs))
    if order.kind=="item" then
      if order.revives then state.revived[order.member]=true end
      useItem(b,order.id,order.member)
      if not order.revives and not order.cures then P.healed,P.saving=true,nil end
    elseif order.kind=="switch" then
      state.swaps[order.foe]=(state.swaps[order.foe] or 0)+1
      change(b,order.member)
    else
      state.target=order.target
      tap("up");tap("z")
      -- Encore can send Fight straight to a target or the next turn.
      if b.menu=="moves" then pickMove(b,order.move) end
    end
  end
  local function announce(b)
    if not b.trainer then P.wildMap=p.map end
    print(("battle %s%s L%d %d/%d hp, medicine %d"):format(b.trainer and "trainer "..(b.trainer.frontier or b.trainer.id) or b.foe.name,
      b.double and " (double)" or "",b.ally.level,b.ally.hp,b.ally.maxHp,Fighter.supply(p)))
    P.log[#P.log+1]=b.trainer and (b.trainer.frontier or b.trainer.id) or "wild"
    if b.double then P.doubles=(P.doubles or 0)+1 end
  end

  P.battle,P.announce,P.roll=battle,announce,roll

  -- Screens and scripts -------------------------------------------------
  -- Buys what P.basket asks for, or three of one thing.
  local function buy()
    local m=game.menu
    local function press(key)
      tap(key)
      for _=1,20 do tick() end
      for _=1,1200 do
        if m.closed or m.prompt or not m.blink and not m.lit and (m.page=="list" and not m.words
          or m.words and (m.words.waiting or m.words.done)) then break end
        tick()
      end
    end
    local function seek(item)
      local i=1
      while m.items[i]~=item do i=i+1;assert(m.items[i],"The Mart does not sell item "..item) end
      local size=m:size()
      local at=(i-1)%size+1
      while m.first~=i-at do press(m.first<i-at and "right" or "left") end
      while math.ceil(m.cursor/2)~=math.ceil(at/2) do press("down") end
      if m.cursor~=at then press(at%2==0 and "right" or "left") end
      assert(m:chosen()==i,"The Mart's cursor")
    end
    if type(P.shopping)=="function" then P.shopping=P.shopping(m.items) end
    local basket=P.basket and Fighter.basket(game.cart,p,m.items,P.basket)
      or {{P.shopping or 17,math.min(P.few or 3,math.floor(p.money/Inventory.price(game.cart,P.shopping or 17)))}}
    shot("mart")
    for _,want in ipairs(basket) do
      local item,n=want[1],want[2]
      local cash,count,price=p.money,Inventory.count(p,item),Inventory.price(game.cart,item)
      assert(n>0,"No money left for item "..item)
      seek(item)
      press("z")
      while m.quantity+10<=n do press("right") end
      while m.quantity<n do press("up") end
      press("z");press("z")
      for _=1,4 do if m.page~="list" then press("z") end end
      assert(p.money==cash-n*price and Inventory.count(p,item)==count+n,"Mart purchase")
      if P.basket then print("bought",n,"of item "..item) end
    end
    press("x")
    P.bought=true
  end
  -- One Apricorn of the first color there is, or none, in the Apricorn Box.
  local function kurt(box)
    -- A key takes two frames to arrive.
    local function press(key) tap(key);for _=1,4 do tick() end end
    if box.prompt then
      if box.prompt.no then return press("up") end
      P.apricorns=(P.apricorns or 0)+1
    elseif not box.panel then
      if opts.kurt=="cancel" then return tap("x") end
      shot("apricorn_box")
      for color=0,6 do
        if ((p.apricorns or {})[tostring(color)] or 0)>0 then
          local area,row=box.area or 0,box.row or 0
          if area>color%2 then return press("left") elseif area<color%2 then return press("right")
          elseif row<math.floor(color/2) then return press("down") elseif row>math.floor(color/2) then return press("up") end
          break
        end
      end
    end
    press("z")
  end
  local function screen(ev)
    -- Ho-Oh's flight runs by itself.
    if game.pc.film then return tick() end
    if getmetatable(game.pc)==Blackout then return tap("z") end
    if P.room and P.room(game.pc) then return end
    -- Nothing hurries a trade.
    if getmetatable(game.pc)==TradeFilm then return P.tick() end
    if game.pc.mode=="kurt" then return kurt(game.pc) end
    if getmetatable(game.pc)==Hatch then
      if not P.hatching then P.hatching=true;print(game.label..": the Egg is hatching at step "..(P.steps or 0)) end
      P.hatched=true
      if game.pc.choice then shot("hatch") end
      return tap("z")
    end
    if P.stow then
      -- One of the party goes into the Box.
      local n,i=#p.party,P.stow-1
      for _=1,math.floor(i/2) do P.box("down") end
      if i%2==1 then P.box("right") end
      P.box("z","z","z")
      assert(#p.party==n-1,"PC deposit")
      P.stow,P.storage=nil,3
      return P.box("x","x")
    end
    if P.storage==1 then
      P.box();shot("pc");P.box("right","z","z","z")
      assert(#p.box==1 and #p.party==1,"PC deposit")
    elseif P.storage==2 then
      P.box("z","z")
      assert(#p.box==0 and #p.party==2,"PC withdrawal")
    else error("Unexpected PC screen in event "..tostring(ev.id)) end
    P.storage=P.storage+1
    P.box("x","x")
  end
  -- Leaves the field ready for the next step, whatever was going on.
  local card
  function P.settle()
    local ev=game.events
    local last
    -- Chikorita can spend over 6,000 steps on Elder Li alone with
    -- animations enabled. Allow time for the whole three-member team.
    -- The count starts again with every choice made in a battle.
    local waited,choices=0,0
    while waited<18000 and choices<600 do
      waited=waited+1
      if P.observe then P.observe() end
      if game.title then return end -- the game starts over
      if ev.thread then P.scene=true end
      if game.namingScreen then P.naming()
      -- A leg that knows a screen of its own answers it, and says so.
      elseif P.handle and P.handle() then
      elseif game.list then
        if P.storage==1 then shot("pc_menu");tap("z")
        elseif P.storage==2 then tap(P.toRow(game.list,2));tap("z")
        else
          local key=P.choose and P.choose(game.list) or game.list.must and "z" or "x"
          if game.list.items[1].text==game.dialogue:message(191,321) then
            P.served=not P.served
            key=P.served and "z" or "x"
          end
          tap(key)
        end
      elseif game.pc then
        screen(ev)
        -- The Frontier's rooms hold a whole set of battles.
        if P.stirred then waited,P.stirred=0,nil end
      elseif game.choice then
        local view=game.starterView
        if view.state=="ready" and not view.path then
          tap(game.choice==({[152]=1,[155]=2,[158]=3})[opts.starter] and "z" or opts.starter==155 and "left" or "right")
        else tick() end
      elseif game.dialog then
        if P.watch and not game:isPrinting() then P.watch(game.dialog) end
        if ev.id==2 and p.map==135 and game.dialog:find("Zephyr") and game:isPrinting() then
          tap("z");shot("badge")
        end
        -- P.refuse: every question, or the one with these words.
        local refused=P.refuse and (P.refuse==true or game.dialog:gsub("%s+"," "):find(P.refuse,1,true))
        local decline=game.prompt and (not ev.thread or (p.map==61 and ev.id==13) or refused)
        tap(decline and "x" or "z")
      elseif game.battle and game.battle.evolution then
        -- Nobody is held back. The scene asks about moves as a battle does.
        local scene=game.battle
        if scene.swing and P.evolving~=scene then P.evolving=scene;shot("evolution") end
        if scene.panel and not scene.closing and scene.panel.page=="learn" then learn(scene.panel)
        elseif scene.panel and not scene.closing or scene.menu or scene.arrow then tap("z") else tick() end
      elseif game.battle then
        local b=game.battle
        if last~=b then last=b;announce(b) end
        if b.phase=="choose" and waited>1 and not (b.panel and b.panel.rise) then waited,choices=0,choices+1 end
        battle(b)
      elseif game.menu and game.menu.wall then
        shot("wall_map");tap("x")
      elseif game.menu and game.menu.registering then
        shot("dex_entry");tap("z")
      elseif game.menu and game.menu.onTarget then
        if P.shown then card(game.menu,P.shown);tap("z")
        else
          assert(p.map==162,"Unexpected party prompt")
          tap("down");tap("right");tap("z")
        end
      elseif game.fieldPanel and getmetatable(game.menu)==ForgetMove then
        -- A tutor's move takes the place of the last one that isn't an HM's.
        local m,want=game.menu
        for i,move in ipairs(m.mon.moves) do if not Inventory.locked(move.id) then want=i end end
        tap((m.confirm or m.slot==want) and "z" or m.slot<want and "down" or "up")
        for _=1,3 do tick() end
      elseif game.fieldPanel and game.menu then buy()
      elseif ev.thread or ev.checkFrame or game.motion or game.fade or game.scene:lifting() then tick()
      else
        -- Pathfinding retries after scripted repositioning. A blackout is
        -- not a cutscene displacement and must not silently retry a battle.
        if last and last.result=="lost" and not P.losing then error("Battle lost on the route") end
        P.lost=last and last.result=="lost"
        P.hatching=nil
        return
      end
    end
    local b=game.battle
    b=b and not b.evolution and b
    error(("Stuck on map %d, event %s, dialog %s%s"):format(p.map,tostring(ev.id),tostring(game.dialog),
      b and (", battle %s/%s, panel %s, prompt %s, %s %d hp, %s %d hp"):format(tostring(b.phase),tostring(b.menu),
        tostring(b.panel and b.panel.page),tostring(b.options and b.options.first),b.ally.name,b.ally.hp,b.foe.name,b.foe.hp) or ""))
  end
  local settle=P.settle

  -- Picks up the phone when it rings and hears the caller out, with yes to
  -- every question. P.called lists who called and what they said.
  P.called={}
  function P.hearOut()
    local ring=game.phone and game.phone.ring
    if not ring then return end
    local gear=assert(P.openMenu(4).panel,"Pokégear")
    assert(gear.lines and gear.caller==ring.contact,"The caller is on the phone")
    local call={contact=ring.contact,trigger=ring.trigger,text=table.concat(gear.lines," ")}
    P.called[#P.called+1]=call
    print(game.label..": "..ring.contact.." calls: "..call.text:gsub("%s+"," "):sub(1,90))
    for _=1,200 do
      if not gear.lines then break end
      if gear.asking==nil then call.text=table.concat(gear.lines," ") end
      tap("z")
      for _=1,4 do tick() end
    end
    assert(not gear.lines,"The call ended")
    P.closeMenu()
  end
  -- Leaves the game alone for some minutes of play. The clock runs along.
  function P.idle(minutes)
    for _=1,minutes do
      Time.pass(60)
      for _=1,60 do
        for _=1,60 do tick() end
        P.hearOut()
      end
    end
    settle()
  end
  P.later=Time.pass

  -- Walking, see walker.lua.
  require("tests.drivers.heartgold_route.walker")(game,P)
  local function where() return ("%d/%d/%d"):format(p.map,p.x,p.z) end

  -- Icons 1-4 are the left column, 5-8 the right. The cursor starts on the
  -- one used last.
  function P.openMenu(icon)
    tap("escape")
    if not game.menu and game.events.thread then P.settle();tap("escape") end
    assert(game.menu,"Field menu")
    if (game.menu.cursor<5)~=(icon<5) then tap(icon<5 and "left" or "right") end
    for _=1,4 do if game.menu.cursor==icon then break end;tap("down") end
    assert(game.menu.cursor==icon,"Menu icon "..icon)
    tap("z")
    return game.menu
  end
  local openMenu=P.openMenu

  -- Saves ---------------------------------------------------------------
  -- Every checkpoint goes to a slot of its own, through the field menu.
  function P.save()
    local before=Checkpoints.read(love.filesystem)
    local path=SaveData.saveFilename(game.version)
    local slot
    if P.slot then
      assert(before.active==P.slot and before.active==SaveData.activeSlot(game.version),"Selected save changed")
    elseif game.hasSave then
      assert(before.active==P.loaded and before.active==SaveData.activeSlot(game.version),"Selected save changed")
      slot=assert(SaveData.createSlot(game.version))
      path="saves/"..game.version.."/"..slot..".lua"
    end
    for _,suffix in ipairs(P.slot and {".tmp"} or {"",".bak",".tmp"}) do
      assert(not love.filesystem.getInfo(path..suffix),"Refusing to overwrite "..path..suffix)
    end
    if slot then assert(SaveData.setActiveSlot(game.version,slot)==slot) end
    assert(SaveData.saveFilename(game.version)==path,"Wrong save target")
    openMenu(6)
    assert(game.menu.saving)
    shot("save")
    tap("z")
    if game.menu and game.menu.saving.overwrite then tap("z") end
    local saved=assert(SaveData.load(game.version))
    assert(game.hasSave and not game.menu,"The game did not finish saving")
    Checkpoints.verify(opts.initial,Checkpoints.read(love.filesystem),opts.phase)
    assert(saved.map==p.map and saved.x==p.x and saved.z==p.z,("Saved %s %s %s at %s"):format(saved.map,saved.x,saved.z,where()))
  end
  -- A slot of its own for a phase that saves on the way, at a desk or before
  -- it is switched off. P.save writes to the same one then.
  function P.fresh()
    if P.slot then return end
    local before=Checkpoints.read(love.filesystem)
    assert(before.active==P.loaded and before.active==SaveData.activeSlot(game.version),"Selected save changed")
    P.slot=assert(SaveData.createSlot(game.version))
    -- What was saved last is what Continue would find.
    local source=before.slots[P.loaded]
    assert(love.filesystem.write("saves/"..game.version.."/"..P.slot..".lua",source))
    assert(SaveData.setActiveSlot(game.version,P.slot)==P.slot)
    P.loaded=P.slot
  end
  -- What Continue must bring back: everything in the save. The clock runs
  -- on, and the options and the actors on the map are kept elsewhere.
  local function differences(a,b,at,out)
    if type(a)~=type(b) then out[#out+1]=at..": "..tostring(a).." became "..tostring(b);return end
    if type(a)~="table" then
      if a~=b then out[#out+1]=at..": "..tostring(a).." became "..tostring(b) end
      return
    end
    local seen={}
    for k,v in pairs(a) do seen[k]=true;differences(v,b[k],at.."."..tostring(k),out) end
    for k,v in pairs(b) do if not seen[k] then differences(nil,v,at.."."..tostring(k),out) end end
  end
  -- Only the original undated Route 33 profile needs extra fields. A
  -- manifest-backed Goldenrod resume is as strict as a fresh run.
  local function route33(saved,player,today)
    local function add(t,key,value,path)
      assert(t[key]==nil and value~=nil,"Unexpected legacy field "..path)
      t[key]=value
      print(game.label..": Continue added "..path..": nil became "..tostring(value))
    end
    for key,value in pairs({day=today,badgeSet={["0"]=true},calls={},daycare={mons={}},eggSteps=0}) do
      add(saved,key,value,"save."..key)
    end
    for id,n in pairs({["0"]=4,["1"]=0,["2"]=0,["3"]=3}) do
      add(saved.actors[id],"movement",n,"actors."..id..".movement")
    end
    for i,mon in ipairs(saved.party) do
      local m=player.party[i]
      if not mon.pid then
        assert(m.pid>=0 and m.pid<2^32 and m.pid%1==0)
        add(mon,"pid",m.pid,"save.party."..i..".pid")
      end
      assert(m.gender==0 or m.gender==1)
      add(mon,"gender",m.gender,"save.party."..i..".gender")
    end
    local egg=saved.party[3]
    assert(egg.egg and egg.species==175)
    add(egg.moves,3,326,"save.party.3.moves.3")
    add(egg.pp,"326",30,"save.party.3.pp.326")
    for key,value in pairs({gift="togepi",eggLocation=2013,eggCycles=10}) do
      add(egg,key,value,"save.party.3."..key)
    end
  end
  function P.restored(player,world)
    if not game.hasSave then return {} end
    local initial=opts.initial
    P.loaded=assert(SaveData.activeSlot(game.version))
    assert(P.loaded==(initial.flat and "slot1" or initial.active),"Continue selected a different slot")
    local source=assert(SaveData.readSlotSource(game.version,P.loaded))
    assert(source==(initial.flat or initial.slots[P.loaded]),"Continue read a different save")
    print(game.label..": Continue selected "..P.loaded)
    return P.same(source,player,world)
  end
  -- How the adventure that goes on differs from what was saved.
  function P.same(source,player,world)
    local saved=assert(SaveData.decode(source))
    -- Events:enter advances the local calendar even on Continue. Predict the
    -- reset on the decoded copy only. Same-day flags must match exactly.
    local today=os.date("%Y%m%d")
    if saved.day==nil and saved.map==37 and os.getenv("HEARTGOLD_OLDER_SAVE")=="1" then
      route33(saved,player,today)
    elseif saved.day and saved.day~=today then
      for id=0xAA0,0xB5F do saved.flags[tostring(id)]=nil end
      print(game.label..": field date changed from "..saved.day.." to "..today)
      saved.day=today
    end
    -- src/field_roamer.c:123
    if saved.roamers then
      local Roamer=require("src.core.game4.field.Roamer")
      local maps=Roamer.ROUTES
      for index,spec in pairs(Roamer.SPECS) do
        local id=tostring(index)
        local old=saved.roamers[id]
        if old and old.active then
          local new=assert(player.roamers[id],"Missing roamer "..id)
          assert(old.map and maps[old.loc]==old.map,"Invalid saved roamer "..id)
          assert(new.map and maps[new.loc]==new.map and new.map~=old.map
            and new.loc>=spec.first and new.loc<=spec.last
            and new.map~=saved.roamers.history[2],"Wrong destination for roamer "..id)
          old.loc,old.map=new.loc,new.map
        end
      end
    end
    local now={}
    for k,v in pairs(player) do now[k]=v end
    local actors=world:snapshot(player.map)
    for _,t in ipairs({saved,now}) do t.playtime,t.options=nil,nil end
    local out={}
    differences(saved.actors,actors,"actors",out)
    saved.actors,now.actors=nil,nil
    differences(saved,now,"save",out)
    return out
  end

  -- Switches off without saving. The DS starts at its title again.
  function P.off() game:restart() end
  -- From the title back into the adventure. expected names what may differ
  -- from the save, by the beginning of its path.
  function P.continue(expected)
    assert(game.title,"The title should be there")
    local source=assert(SaveData.readSlotSource(game.version,SaveData.activeSlot(game.version)))
    for _=1,1500 do
      if not game.title then break end
      tap("z")
    end
    local out=P.same(source,assert(game.player,"Nothing to continue"),game.world)
    P.start(game.player)
    for i=#out,1,-1 do
      for _,path in ipairs(expected or {}) do
        if out[i] and out[i]:sub(1,#path)==path then print("  changed on Continue: "..table.remove(out,i)) end
      end
    end
    assert(#out==0,"Continue changed the save:\n  "..table.concat(out,"\n  "))
    settle()
  end

  -- The bag, for items used in the field --------------------------------
  local function bagTo(bag,id)
    local want
    for i,item in ipairs(bag.items) do if item==id then want=i end end
    assert(want,"Item "..id.." is not in the bag")
    -- Two items to a row, and four or six to a page.
    local size=game.dualScreen and 6 or 4
    for _=1,80 do
      local at=bag.selection-1
      local page,to=math.floor(at/size),math.floor((want-1)/size)
      if bag.at then tap("down")
      elseif at==want-1 then break
      elseif page~=to then tap(page<to and "right" or "left")
      elseif at%2~=(want-1)%2 then tap(at%2==0 and "right" or "left")
      else tap(at<want-1 and "down" or "up") end
    end
    assert(not bag.at and bag.items[bag.selection]==id,"No way to item "..id)
    return bag
  end
  P.bagTo=bagTo
  local function openBag(id)
    local bag=assert(openMenu(3).panel,"Bag")
    for _=1,8 do if bag.pocket==Inventory.pocket(id) then break end;tap("e") end
    return bagTo(bag,id)
  end
  -- USE, and yes to teaching a machine's move. Then the one it is for.
  local function useBag(id,member)
    local bag=openBag(id)
    tap("z")
    assert(bag.actions[1]==0,"No use for item "..id)
    for _=1,6 do if bag.party then break end;tap("z") end
    local party=assert(bag.party,"Choose a Pokémon")
    P.card(party,member)
    tap("z")
    return bag,party
  end
  -- Reads and answers what the party screen says, until the Bag is back.
  -- Answers are by the place of a move that has to go.
  local function errand(bag,slot)
    local asked
    for _=1,3000 do
      local job=bag.party and bag.party.errand
      if not job then return end
      if job.cover then
        local cover=job.cover
        if cover.black>0 or not cover.thread then tick()
        elseif cover.confirm then tap("z");for _=1,20 do tick() end
        elseif cover.slot~=slot then tap(cover.slot<slot and "down" or "up")
        else tap("z");for _=1,20 do tick() end end
      elseif job.prompt then
        if job.prompt~=asked then asked=job.prompt;tap("z") else tick() end
      elseif job.stats or job.message and not writing(job) then tap("z")
      else tick() end
    end
    error("The party screen does not finish")
  end
  local function closeMenu()
    for _=1,90 do if not game.menu then return end;tap("x") end
    error("The menu did not close")
  end
  P.openBag,P.closeMenu=openBag,closeMenu
  -- Along the Pokégear's strip and into one of its cards.
  function P.gearCard(gear,card)
    if gear.tuning then P.tap("x") end
    for _=1,5 do if gear.picked==card then break end;P.tap("right") end
    assert(gear.picked==card,"No button for "..card)
    P.tap("z")
    for _=1,60 do if not gear.change then break end;P.tick() end
  end
  -- Two cards to a row.
  function card(party,member)
    if party.cursor%2~=member%2 then tap(member%2==0 and "right" or "left") end
    for _=1,3 do
      if party.cursor==member then break end
      tap(party.cursor<member and "down" or "up")
    end
    assert(party.cursor==member,"Party card "..member)
  end
  P.card=card
  -- Switches a party member with the lead.
  function P.lead(member)
    if member==1 then return end
    local mon=p.party[member]
    local party=assert(openMenu(2).panel,"Party")
    card(party,member)
    tap("z");tap("down");tap("z")
    assert(party.switching==member,"Switch")
    card(party,1)
    tap("z")
    shot("party_lead")
    closeMenu()
    assert(p.party[1]==mon,"The lead did not change")
  end
  -- Flies to a town, given by the map one lands on, with the map that Fly opens.
  function P.fly(town)
    P.equip(421)
    local member=assert(P.knower(19),"Nobody knows Fly")
    local party=assert(P.openMenu(2).panel,"Party")
    card(party,member)
    tap("z");tap("left")
    for _=1,4 do
      local at=party.buttons[party.choice]
      if at and at.field and at.field.move==19 then break end
      tap("down")
    end
    tap("z")
    local map=game.menu
    local function ready() for _=1,120 do if map.fade or map.move then tick() end end end
    ready()
    local goal
    for _,row in ipairs(assert(map.towns,"The Fly map did not open")) do if row.map==town then goal=row end end
    assert(goal,"No town "..town.." on the map")
    for _=1,60 do
      local key=map.x<goal.x and "right" or map.x>goal.x and "left" or map.y<goal.y+2 and "down" or map.y>goal.y+2 and "up"
      if not key then break end
      tap(key);ready()
    end
    assert(map:destination()==goal,"No flight to map "..town)
    tap("z");tap("z")
    for _=1,60 do tick() end
    P.settle()
    assert(p.map==town,"Landed on map "..p.map)
  end
  -- Teaches a machine to one party member. If all four places are taken it
  -- forgets the given move, or the weakest if it doesn't know that one.
  function P.teach(id,member,forget)
    local record,count=p.party[member],Inventory.count(p,id)
    local move=Inventory.move(id)
    local slot
    if #record.moves==4 then
      for i,known in ipairs(record.moves) do if known==forget then slot=i end end
      if not slot then
        local mon=Roster.mon(game.cart,record)
        slot=assert(weakest(mon.moves,mon.primary),"No move to forget")
        print("forgetting",mon.moves[slot].id,"for",move)
      end
    end
    local bag=useBag(id,member)
    shot("teach")
    errand(bag,slot)
    closeMenu()
    local knows
    for _,known in ipairs(record.moves) do if known==move then knows=true end end
    assert(knows,"Move "..move.." was not learned")
    assert(Inventory.count(p,id)==(Inventory.hidden(id) and count or count-1),"Machine count")
  end
  -- Has somebody learn the move of an HM for use in the field, unless one
  -- does already: whoever can and has a place free, else the last who can.
  function P.equip(id)
    local member=P.knower(Inventory.move(id))
    if member then return member end
    for i,record in ipairs(p.party) do
      if Inventory.canTeach(game.cart,id,record) and (not member or #p.party[member].moves==4) then member=i end
    end
    P.teach(id,assert(member,"Nobody can learn the move of item "..id))
    return member
  end
  -- Uses an ordinary item on a party member outside battle.
  function P.treat(id,member)
    local count=Inventory.count(p,id)
    errand(useBag(id,member))
    closeMenu()
    assert(Inventory.count(p,id)==count-1,"Item "..id.." was not used")
  end
  -- Gives a party member an item to hold.
  function P.hold(id,member)
    local bag=openBag(id)
    tap("z")
    for _=1,6 do if bag.actions[bag.choice]==3 then break end;tap("down") end
    assert(bag.actions[bag.choice]==3,"Item "..id.." can't be held")
    tap("z")
    assert(bag.party,"Choose a Pokémon")
    card(bag.party,member)
    tap("z")
    errand(bag)
    closeMenu()
    assert(p.party[member].item==id,"Item "..id.." is not held")
  end
  -- Between battles: cure the lead and bring it back above two thirds of its
  -- HP. The last strong drinks are left for battles.
  function P.tend()
    local mon=p.party and p.party[1]
    if P.saving or not mon or mon.egg then return end
    local cure=mon.hp>0 and mon.status and Fighter.cure(p,mon.status)
    if cure and cure~=23 then P.treat(cure,1) end
    for _=1,4 do
      if mon.hp<=0 or mon.hp*3>=mon.maxHp*2 then return end
      local id=Fighter.sip(p,mon.maxHp-mon.hp)
      if not id or id~=17 and id~=43 and Inventory.count(p,id)<=2 then return end
      local before=mon.hp
      P.treat(id,1)
      assert(mon.hp>before,"Medicine did not help")
      P.potions=P.potions+1
    end
  end
  -- Buys medicine for what lies ahead. want is described at Fighter.basket.
  function P.stock(map,x,z,dir,want)
    P.basket,P.bought=want,nil
    P.walk(map,x,z,dir)
    P.basket=nil
    assert(P.bought,"The Mart did not open")
  end
  -- Walks to and fro on one spot until the lead reaches a level. slot is
  -- the roll that picks the wild Pokémon. Rests after every 18 victories, or
  -- when the lead is weak.
  function P.train(level,map,x,z,slot,rest)
    local mon=p.party[1]
    -- Double-Edge recoil can force several nurse visits per level. Limit
    -- trips without a level gain so long climbs still complete on both carts.
    local stalled=0
    while mon.level<level and stalled<40 do
      local before=mon.level
      P.walk(map,x,z)
      local rolls,wins=0,p.wins
      game.world.random=function()
        rolls=rolls+1
        return rolls%3==0 and slot or 1
      end
      for _=1,144 do
        if mon.level>=level or p.wins-wins>=18 or mon.hp*3<mon.maxHp then break end
        P.press(p.z==z and "down" or "up")
      end
      game.world.random=P.quiet
      rest()
      stalled=mon.level>before and 0 or stalled+1
    end
    assert(mon.level>=level,"Training ended at level "..mon.level)
  end
  P.differences=differences
  return P
end
