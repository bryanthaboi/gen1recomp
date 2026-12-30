-- Phases: mailletter mailbox
-- A letter from a finished adventure: paper from Celadon's department store,
-- written word by word, held, read and sent to the mailbox of the PC. From
-- there it is read, given to somebody and wiped off its paper.
local CENTER,STORE,PAPER=185,373,141
local Mail=require("src.core.game4.Mail")

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local S=require("tests.drivers.heartgold_route.side")(game,P)
  local count,await=S.count,S.await
  local phases={}
  local function key(name) tap(name);for _=1,4 do P.tick() end end
  local function letters() return #Mail.box(game.cart,p) end
  -- Someone with empty hands.
  local function free()
    for i,mon in ipairs(p.party) do if not mon.item and not mon.egg then return i end end
    error("Everybody holds something")
  end
  local function held(member,yes)
    local mon=p.party[member]
    return (mon.item==PAPER and mon.mail~=nil)==yes
  end
  -- The letter's screen: the first line, a word in it, and done. Leaving
  -- without a word asks first.
  local function write()
    local letter=await("the paper",function() return game.pc and game.pc.letter and game.pc end)
    for _=1,30 do P.tick() end
    key("up");key("z")
    await("a letter needs words",function() return letter.message end)
    await("the paper again",function() return not letter.message end,"z")
    key("down")
    assert(letter.position==0,"The first line")
    key("z")
    local chat=await("the words",function() return game.pc and game.pc.line and game.pc end)
    for _=1,20 do P.tick() end
    assert(chat.gaps>0,"A gap in the sentence")
    key("z")
    await("a word",function() return chat.line.words[1] end,"z")
    for _=1,60 do P.tick() end
    for _=1,3 do if chat.at==1 then break end;key("down") end
    assert(chat.at==1,"FINISH")
    key("z")
    await("is this right",function() return chat.prompt and #chat.message.text>0 end)
    key("z")
    await("the letter",function() return game.pc==letter end)
    for _=1,30 do P.tick() end
    key("up")
    P.shot("letter")
    assert(letter.position==3 and letter.letter.messages[1].words[1],"One line is written")
    key("z")
    await("the end of it",function() return game.pc~=letter end)
  end
  -- Opens the party on this member's letter: 1 reads it, 2 takes it.
  local function errand(member,row)
    local party=assert(P.openMenu(2).panel,"Party")
    P.card(party,member)
    key("z");key("down");key("down");key("z")
    await("the letter's menu",function() return party.buttons and party.mails or party.buttons end)
    for _=2,row do key("down") end
    key("z")
    return party
  end

  phases.mailletter={needs=function() assert(count(PAPER)==0 and letters()==0,"No mail yet") end,run=function()
    P.shopping,P.few=PAPER,2
    walk(CENTER,8,13,"up")
    walk(STORE,21,9,"down")
    P.shopping,P.few=nil,nil
    assert(count(PAPER)==2,"Two sheets")
    local member=free()
    local bag=P.openBag(PAPER)
    -- What it looks like, then who gets it.
    key("z");key("z")
    await("the paper",function() return game.pc end)
    await("the Bag",function() return not game.pc end,"z")
    key("z");key("down");key("z")
    assert(bag.party,"Choose a Pokémon")
    P.card(bag.party,member)
    key("z")
    write()
    await("the Bag",function() return held(member,true) and not (bag.party and bag.party.errand) end,"z")
    P.closeMenu()
    assert(count(PAPER)==1 and held(member,true),"A letter is held")
    errand(member,1)
    await("the letter",function() return game.pc and game.pc.letter end)
    await("the party",function() return not game.pc end,"z")
    P.closeMenu()
    walk(CENTER,8,13,"up")
  end,after=function()
    local n=0
    for i in ipairs(p.party) do if held(i,true) then n=n+1 end end
    assert(n==1 and letters()==0,"Somebody carries a letter")
  end}

  -- At the PC: the mailbox with the first letter in it, and what the menu
  -- beside the letter has in this row.
  local function mailbox(run)
    local done
    local function last(list) return #list.items end
    S.rows={2,1,last,last}
    S.screen=function()
      local box=game.pc
      if not box then return false end
      if not done then
        for _=1,20 do P.tick() end
        assert(box.at==0 and box.page==0,"The mailbox")
        run(box)
        await("the letters again",function() return not box.letter and not box.party and not box.message end,"z")
        for _=1,20 do P.tick() end
        done=true
      end
      key("x")
      return true
    end
    walk(CENTER,11,13,"up")
    S.rows,S.screen=nil,nil
    assert(done and not game.pc,"The mailbox")
  end
  local function choose(box,row)
    key("z")
    await("what to do with it",function() return box.list end)
    for _=2,row do key("down") end
    key("z")
  end
  phases.mailbox={needs=phases.mailletter.after,run=function()
    local member
    for i in ipairs(p.party) do if held(i,true) then member=i end end
    local words=p.party[member].mail.messages[1]
    -- The one who holds it can't go into a Box with it, or give up the letter
    -- without being asked where to.
    local party=errand(member,2)
    await("to the PC",function() return letters()==1 end,"z")
    await("the party",function() return not party.errand end,"z")
    P.closeMenu()
    assert(held(member,false) and not p.party[member].item and count(PAPER)==1,"The letter is in the PC")
    local function same(letter) return letter.messages[1].number==words.number and letter.messages[1].words[1]==words.words[1] end
    assert(same(Mail.at(game.cart,p,0)),"The same letter")
    mailbox(function(box)
      choose(box,1)
      await("the letter to read",function() return box.reading end)
      for _=1,30 do P.tick() end
      key("z")
      await("the letters",function() return not box.reading end)
      for _=1,30 do P.tick() end
      -- And to somebody again.
      choose(box,3)
      local menu=await("the party",function() return box.party end)
      for _=1,20 do P.tick() end
      P.card(menu,member)
      key("z")
      await("the letters",function() return letters()==0 and not box.party end,"z")
    end)
    assert(held(member,true) and same(p.party[member].mail),"It is held again")
    -- Off it goes, and this time it is wiped. The paper comes back.
    party=errand(member,2)
    await("to the PC",function() return letters()==1 end,"z")
    await("the party",function() return not party.errand end,"z")
    P.closeMenu()
    mailbox(function(box)
      choose(box,2)
      await("wiped",function() return letters()==0 end,"z")
      await("the paper is back",function() local m=box.message;return m and m.shown and m.shown>=#m.text end)
      key("z")
      await("another letter",function() return box.prompt end)
      key("x")
    end)
    assert(count(PAPER)==2 and letters()==0,"Two sheets again")
    walk(CENTER,8,13,"up")
  end,after=function() assert(count(PAPER)==2 and letters()==0,"All the paper is back") end}

  return phases
end
