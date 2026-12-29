-- Phases: cornercase cornerlevels cornerprizes cornerceladon
-- The Game Corners from a finished adventure: no table without the Coin Case,
-- then Voltorb Flip won, given up and lost with real presses, up the levels,
-- and what the Coins buy in Goldenrod and Celadon City. Ends in Celadon's
-- Center.
local GOLDENROD,CELADON,PRIZES,CENTER,FAR=536,537,382,185,393
local CASE,VOLTORB,MEMO=444,4,25
local SUBSTITUTE,SCARF,ABRA,MIME=417,251,63,122

return function(game,P)
  local p,walk=P.player,P.walk
  local S=require("tests.drivers.heartgold_route.side")(game,P)
  local count,told,hush=S.count,S.told,S.hush
  local phases={}
  local function coins() return p.coins or 0 end
  local function rest() walk(CENTER,8,13,"up") end
  -- A key takes two frames to arrive.
  local function key(name) P.tap(name);for _=1,4 do P.tick() end end
  -- Over the cards to one of them, or off the right edge to MEMO.
  local function aim(m,id)
    for _=1,20 do
      if m.at==id then return end
      local row=math.floor(m.at/5)
      if id==MEMO then key(row<3 and "right" or "up")
      elseif row~=math.floor(id/5) then key(row<math.floor(id/5) and "down" or "up")
      else key(m.at<id and "right" or "left") end
    end
    error("Card "..id.." from "..m.at)
  end
  -- A mark with the buttons, taken from the Memo window and put away again.
  local function pencil(m)
    aim(m,MEMO)
    key("z")
    for _=1,200 do if m.doing=="memoPad" and m.padFocus then break end;P.tick() end
    for _=1,40 do P.tick() end
    key("z")
    assert(m.board.memo[0][0],"A mark on the first card")
    key("z")
    assert(not m.board.memo[0][0],"And off again")
    key("x")
    for _=1,40 do P.tick() end
    key("x")
    for _=1,400 do if m.doing=="wait" and not m.memoOpen then return end;P.tick() end
    error("The Memo window stays open")
  end
  -- Plays rounds in turn: "win", "quit" or "lose". With enough() the wins go on
  -- until it says so. Each round has to pay what it should.
  local function table_(rounds,enough)
    local at,before,due=0,nil,nil
    S.screen=function()
      local m=game.menu
      if not (m and m.board and m.words) then return false end
      local b=m.board
      if m.menu then
        if due then
          assert(coins()==math.min(50000,before+due),("Round %d gave %d for %d"):format(at,coins()-before,due))
          due=nil
        end
        at=at+1
        if not rounds[at] and enough and not enough() then rounds[at]="win" end
        if rounds[at] then
          before=coins()
          key("z")
        else key("down");key("down");key("z") end
        for _=1,20 do P.tick() end
      elseif m.ask then
        due=b.payout
        key("z")
        for _=1,20 do P.tick() end
      elseif m.doing=="wait" and m.cursor and not m.memoOpen then
        local want
        if at==1 and not m.marked then m.marked=true;pencil(m) end
        if rounds[at]=="quit" and b.turned>=2 then key("x");for _=1,10 do P.tick() end;return true end
        for id=0,24 do
          local card=b.cards[id]
          if not b.flipped[id] and (rounds[at]=="lose" and card==VOLTORB or rounds[at]~="lose" and card>1 and card~=VOLTORB) then want=want or id end
        end
        aim(m,assert(want,"A card to turn"))
        if rounds[at]=="lose" then due=0 elseif rounds[at]=="win" then due=b.maxPayout end
        key("z")
        -- The card turns after the cursor has come to rest.
        for _=1,40 do if m.doing~="wait" then break end;P.tick() end
      -- The cards are being laid out, and the first press would turn one over.
      elseif m.doing=="show" or m.doing=="wait" then P.tick()
      else key("z") end
      return true
    end
    walk(p.map,7,8,"up")
    S.screen=nil
    assert(not game.menu and not game.fieldPanel,"Away from the table")
    print(("HeartGold: %d rounds, %d Coins"):format(at-1,coins()))
  end
  -- Buys at a counter by rows of its lists.
  local function buy(map,x,z,dir,rows)
    hush()
    S.rows=rows
    walk(map,x,z,dir)
    S.rows=nil
  end

  phases.cornercase={needs=function()
    assert(p.badges==16 and count(CASE)==0,"A finished adventure without a Coin Case")
  end,run=function()
    hush()
    walk(GOLDENROD,7,8,"up")
    told("603/38","603/39")
    S.no={["603/28"]=true}
    walk(GOLDENROD,7,4,"down")
    told("603/28","603/33")
    assert(count(CASE)==0,"Not today")
    S.no={}
    walk(GOLDENROD,7,4,"down")
    told("603/37","603/31","603/32")
    assert(count(CASE)==1,"The Coin Case")
    buy(GOLDENROD,13,6,"up",{1,1})
    told("603/0","603/3","603/2")
    assert(count(SUBSTITUTE)==0 and coins()==0,"Nothing for nothing")
    hush()
    table_({"win","quit","lose"})
    told("603/40")
    assert(coins()>0,"Some Coins")
    walk(GOLDENROD,7,4,"down")
    told("603/36")
    rest()
  end,after=function() assert(count(CASE)==1 and coins()>0,"Coins in the case") end}

  phases.cornerlevels={needs=function() assert(count(CASE)==1,"The Coin Case") end,run=function()
    walk(GOLDENROD,7,10)
    table_({},function() return coins()>=6600 end)
    rest()
  end,after=function() assert(coins()>=6600,"Enough for the prizes") end}

  phases.cornerprizes={needs=function() assert(#p.party==6 and coins()>=6600,"A full party and Coins") end,run=function()
    local had,tm,scarf=coins(),count(SUBSTITUTE),count(SCARF)
    buy(GOLDENROD,13,6,"up",{1,1})
    told("603/3","603/4","603/10")
    assert(coins()==had-2000 and count(SUBSTITUTE)==tm+1,"TM90")
    buy(GOLDENROD,13,6,"up",{2,1})
    assert(coins()==had-3000 and count(SCARF)==scarf+1,"A Silk Scarf")
    buy(GOLDENROD,11,6,"up",{1})
    told("603/6")
    assert(coins()==had-3000 and #p.party==6,"No room")
    P.stow,P.storage=6,1
    walk(CENTER,11,13,"up")
    buy(GOLDENROD,11,6,"up",{1})
    told("603/7","603/8")
    local mon=p.party[6]
    assert(coins()==had-3200 and mon and mon.species==ABRA and mon.level==15,"An Abra")
    rest()
  end,after=function() assert(p.party[6].species==ABRA,"With the Abra") end}

  phases.cornerceladon={needs=function() assert(count(CASE)==1 and coins()>=3333,"Coins left") end,run=function()
    local had=coins()
    hush()
    walk(CELADON,7,4,"down")
    told("511/6")
    table_({"win","quit"})
    told("511/12")
    walk(CELADON,7,4,"down")
    told("511/8")
    P.stow,P.storage=6,1
    walk(FAR,11,13,"up")
    local n,most=#p.party,coins()
    assert(most>had,"More Coins")
    buy(PRIZES,6,3,"up",{1})
    told("509/16","509/17")
    assert(coins()==most-3333 and #p.party==n+1 and p.party[n+1].species==MIME,"A Mr. Mime")
    walk(FAR,8,13,"up")
  end,after=function() assert(coins()<50000,"In the case") end}
  return phases
end
