-- How the route player gets through the Battle Frontier's own screens: the
-- menus of its rooms, choosing a team, the Factory's rentals, the Hall's
-- board, the Castle's shops, the Arcade's wheel and the scratch cards. Keys
-- only, like the pilot, which hands a screen over with P.room(game.pc).
local Select=require("src.core.game4.frontier.Select")
local Board=require("src.core.game4.frontier.Board")
local Card=require("src.core.game4.frontier.ScratchCard")
local Rental=require("src.core.game4.frontier.FactoryRental")
local HallBoard=require("src.core.game4.frontier.HallBoard")
local Wheel=require("src.core.game4.frontier.ArcadeBoard")
local PC=require("src.core.game4.field.PC")
local Castle={[require("src.core.game4.frontier.CastleParty")]="self",[require("src.core.game4.frontier.CastleFoes")]="foe"}

return function(game,P)
  local tap,tick,idle,turns=P.tap,P.tick,0,0
  -- These screens run at 30 frames a second, so a key needs two ticks.
  local function press(key) tap(key);tick() end

  -- What P.pick(lines,app) says to a menu: a row from 0, words that stand in
  -- a row, or -1 for B. The first row, or YES, without it.
  local function menu(app)
    local m=app.menu
    local list=m.items or m.text
    if m.result or not (m.shown or m.text) or (m.delay or 0)>0 or not app:faded() then return tick() end
    local lines={}
    for i,item in ipairs(list) do lines[i]=type(item)=="table" and item.text or item end
    local want=P.pick and P.pick(lines,app) or 0
    if type(want)=="string" then
      for i,text in ipairs(lines) do if text:find(want,1,true) then want=i-1 break end end
      assert(type(want)=="number","No row "..want.." in "..table.concat(lines,"|"))
    end
    print("  room menu "..table.concat(lines,"|").." -> "..tostring(want<0 and "B" or lines[want+1]))
    if want<0 then return press("x") end
    for _=1,40 do
      if m.cursor==want then break end
      press(m.cursor<want and "down" or "up")
    end
    assert(m.cursor==want,"Menu row "..want)
    press("z")
  end

  -- ------- the five places

  local function rental(s)
    if not s.ready then return tick() end
    if s.plan==nil then
      if s.trade then s.plan=P.swap or false else s.plan=P.rent end
      if type(s.plan)=="function" then s.plan=s.plan(s) end
      if not s.trade then s.plan=s.plan or {0,1,2} end
    end
    local at=s.at
    local function toward(goal) return press(at==goal and "z" or "right") end
    if s.ask then return press("z") end
    if s.kind=="rent" then return toward(s.menu and 7 or s.plan[#s.picked+1]) end
    if not s.plan then return press(not s.menu and at==3 and "z" or "x") end
    if s.kind=="give" then return toward(s.menu and 5 or s.plan[1]) end
    toward(s.menu and 6 or s.plan[2])
  end
  -- The type of the lowest rank, or what P.type says.
  local function hall(s)
    if s.prompt or s.words then return press("z") end
    if not s.ready then return tick() end
    local to=s.met and 19 or P.type and P.type(s)
    if not to then for i=0,16 do if s.ranks[i]<10 and (not to or s.ranks[i]<s.ranks[to]) then to=i end end end
    local at=s.cursor
    if at==to then return press("z") end
    if at==17 or at==18 then return press("up") end
    if at%4~=to%4 then return press(at>=16 and "up" or at%4<to%4 and "right" or "left") end
    press(at<to and "down" or "up")
  end
  -- P.shop holds keys for each of the two screens. Then it goes out.
  local function castle(s,which)
    local plan=P.shop and P.shop[which]
    s.plan=s.plan or {unpack(plan or {})}
    if s.time<30 or s.time%8~=0 then return tick() end
    local key=table.remove(s.plan,1)
    if key then return press(key) end
    press(s.at==3 and s.prompt and "z" or "x")
  end
  local function wheel(s)
    if s.running and not s.stopped and (not P.stop or P.stop(s)) then return press("z") end
    tick()
  end
  local function child(app)
    local s=app.child
    local kind=getmetatable(s)
    if kind==Rental then return rental(s) elseif kind==HallBoard then return hall(s)
    elseif kind==Wheel then return wheel(s) elseif Castle[kind] then return castle(s,Castle[kind]) end
    tick()
  end

  -- ------- the screens at the desks

  -- Enters P.team, the places in the party from 1, or whoever may.
  local function select(s)
    if s.notice or s.details then return tap("x") end
    local team=P.team or {1,2,3}
    if #s.order==s.count then
      for _=1,4 do if s.cursor==7 then break end;tap("down") end
      P.shot("team")
      tap("z")
      assert(game.pc~=s or s.notice==nil,"The team was refused: "..tostring(s.notice))
      return
    end
    local want=assert(team[#s.order+1],"Too few for the team")
    local ways=(want-s.cursor)%2~=0 and {want%2==0 and "right" or "left"} or {want<s.cursor and "up" or "down"}
    if s.cursor==want then
      tap("z")
      assert(s.buttons and s.buttons[1][5]==137,"Party member "..want.." may not enter")
      return tap("z")
    end
    tap(ways[1])
  end
  local function card(s)
    if s.state=="choose" then return press("z") end
    if s.state=="scratch" and not s.coin and s.count<3 then
      local want=(P.fields or {1,2,3})[s.count+1]
      for _=1,12 do
        if s.keyed and s.cursor==want then break end
        press(not s.keyed and "right" or (s.cursor-1)%3<(want-1)%3 and "right" or (s.cursor-1)%3>(want-1)%3 and "left"
          or s.cursor<want and "down" or "up")
      end
      return press("z")
    end
    tick()
  end

  -- ------- the Boxes

  -- Chooses the rows of the field's lists that hold one of these words, the
  -- first of them if it can, and goes out of any other list. With P.once each
  -- is chosen a single time.
  function P.rows(...)
    local wanted={...}
    P.choose=function(list)
      if P.listed~=list then
        P.listed=list
        local lines={}
        for i,item in ipairs(list.items) do lines[i]=item.text end
        print("  list "..table.concat(lines,"|"))
      end
      for n,words in ipairs(wanted) do
        for i,item in ipairs(list.items) do
          if item.text:find(words,1,true) then
            if list.cursor==i then
              if P.once then table.remove(wanted,n) end
              return "z"
            end
            return P.toRow(list,i)
          end
        end
      end
      return list.must and "z" or "x"
    end
  end
  -- Looks at a record board. The Hall's asks for a letter and a species first.
  local function board(s)
    if s.fading or s.flash or s.leaving then tick() return end
    if P.boards and s.state~="records" and s~=P.board then
      if s.state=="letters" then
        local wanted
        for letter=0,25 do if #s.groups[letter]>0 then wanted=letter break end end
        if not wanted then
          print("  nobody on the board of the Hall in mode "..s.mode)
          P.board=s
          return tap("x")
        end
        -- The board looks at the keys every other frame.
        if s.letter~=wanted then
          local column,want=s.letter%7,wanted%7
          tap(column<want and "right" or column>want and "left" or s.letter<wanted and "down" or "up")
          for _=1,4 do tick() end
          return
        end
      end
      return tap("z")
    end
    if s~=P.board then
      P.board=s
      if P.boards then P.boards[#P.boards+1]={s.place,s.mode,s.species} end
      P.shot("records")
    end
    tap("x")
  end
  -- Leads the hand of the Boxes to a place, along the ways of the cartridge.
  local ways={"up","down","left","right"}
  local function point(pc,to)
    for _=1,60 do
      if pc.at==to then return end
      local layout=pc.places.layouts[pc.layout]
      local first,queue={[pc.at]=0},{pc.at}
      for _,at in ipairs(queue) do
        for i=1,4 do
          local next=layout.ways[at] and layout.ways[at][i]
          if next and layout.ways[next] and not first[next] then
            first[next]=at==pc.at and i or first[at]
            queue[#queue+1]=next
          end
        end
      end
      P.box(ways[assert(first[to],"No way to place "..to.." of the Boxes")])
    end
    error("The hand does not reach place "..to)
  end
  -- Places on the tray: the open Box from 0, the party from 30, a row of six
  -- Boxes from 37, the rows before and after, and the button that changes Boxes.
  local PARTY,ROW,AFTER,CHANGE,TRAY=30,37,44,45,34
  local function openBox(pc,box)
    local store=pc.store
    if store.active==box then return end
    for _=1,3 do
      if math.floor(store.trayBox/6)==math.floor(box/6) then break end
      point(pc,AFTER);P.box("z")
    end
    point(pc,ROW+box%6);P.box("z")
    point(pc,CHANGE);P.box("z")
    assert(store.active==box,"Box "..box+1)
  end
  local function carry(pc,from,to)
    point(pc,from);P.box("z")
    assert(pc.carry,"Nobody in hand from place "..from)
    point(pc,to);P.box("z")
    assert(not pc.carry,"Still in hand over place "..to)
  end
  -- Puts a member of the party on somebody in the Boxes, and gives back what
  -- the Boxes say to it.
  function P.trade(pc,member,slot)
    P.box()
    point(pc,TRAY);P.box("z")
    openBox(pc,math.floor(slot/30))
    point(pc,PARTY+member-1);P.box("z")
    assert(pc.carry,"Nobody in hand")
    point(pc,slot%30);P.box("z")
    return pc.words.low or ""
  end
  -- Whoever isn't in the team goes into the Boxes and the team comes out. The
  -- number tells who is who, because Continue reads new records.
  local function arrange(pc)
    local p,team,store=P.player,P.party,pc.store
    P.box()
    point(pc,TRAY);P.box("z")
    local wanted={}
    local function who(mon) return mon.species.."/"..mon.pid end
    for _,mon in ipairs(team) do wanted[who(mon)]=true end
    for _,mon in ipairs(team) do
      local out,slot=nil,nil
      for i,one in ipairs(p.party) do if not wanted[who(one)] then out=i end end
      for at,one in pairs(store.slots) do if who(one)==who(mon) then slot=at-1 end end
      if slot then
        openBox(pc,math.floor(slot/30))
        carry(pc,slot%30,PARTY+(#p.party==6 and assert(out,"Room in the party")-1 or #p.party))
      end
    end
    for i=#p.party,1,-1 do
      if not wanted[who(p.party[i])] then
        local free
        for at=29,0,-1 do if not store:inBox(store.active,at) then free=at end end
        carry(pc,PARTY+i-1,assert(free,"Room in the Box"))
      end
    end
    assert(#p.party==#team,"The party that was wanted")
    P.shot("boxes")
    P.party=nil
    P.choose=nil
    for _=1,6 do if game.pc~=pc then break end;P.box("x") end
  end

  -- Dice for the long streaks, which nobody wins with a team fresh from the
  -- wild: the player's moves hit hard and those of the others poorly. The
  -- battle's own rules decide everything else.
  local mover
  local function lucky(n)
    local good=mover==(P.luck~="bad")
    -- 10 out of 100 would also hold on with a Focus Band.
    if n==100 then return good and 11 or 100 end
    if n==16 then return good and 1 or 2 end
    return P.roll(n)
  end
  function P.lean(battle)
    if P.leaned==battle then return end
    P.leaned=battle
    local attack=battle._attack
    battle._attack=function(self,user,...) mover=self:isAlly(user) return attack(self,user,...) end
  end

  P.lucky=lucky

  -- True if the screen was one of the Frontier's and got its keys.
  function P.room(s)
    if s.system then
      local battle=game.battle
      if battle then
        if P.bout~=battle then P.bout,P.bouts,turns=battle,(P.bouts or 0)+1,0;P.announce(battle);P.lean(battle) end
        P.dice=P.luck and lucky or nil
        -- The power goes in the middle of that battle.
        if P.power==P.bouts and battle.phase=="choose" then P.power=nil;P.off() return true end
        if battle.phase=="choose" then
          turns=turns+1
          assert(turns<2000,"A battle without an end")
          P.stirred=true
        end
        P.battle(battle)
      elseif s.child then child(s)
      elseif s.menu then menu(s)
      elseif s.text and not s.text.done then
        if P.reading~=s.text then P.reading=s.text;P.heard(s.text.text) end
        tap("z")
      else
        -- Some words stay until a button is pressed, without an arrow.
        idle=s.text and s.text==P.reading and idle+1 or 0
        if idle>=40 then idle=0;tap("z") else tick() end
      end
      return true
    end
    local kind=getmetatable(s)
    if s.film or s.pictures and s.n then tick() return true end -- Arceus' film
    if kind==PC and P.party then arrange(s) return true end
    if kind==Select then select(s) elseif kind==Card then card(s)
    elseif kind==Board then board(s)
    else return false end
    return true
  end
  P.lines={}
  function P.heard(text)
    text=text:gsub("%s+"," ")
    P.lines[#P.lines+1]=text
    if os.getenv("HEARTGOLD_ORDERS")=="1" then print("  \""..text.."\"") end
  end
  -- What is said in the field is heard too.
  function P.watch(dialog)
    if P.overheard~=dialog then P.overheard=dialog;P.heard(dialog) end
  end
  function P.told(words,from)
    for i=from or 1,#P.lines do if P.lines[i]:find(words,1,true) then return i end end
  end
end
