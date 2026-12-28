-- Phases: towndress townhair townlottery townalbum townwake
-- Small things in and around Goldenrod City from a finished adventure: the
-- Haircut Brothers, the Lottery Corner, the Fashion Case with a Pokémon
-- dressed up for a picture, photos and the album, and Crasher Wake, who only
-- gives his masks to somebody with the case. Ends in a Center.
local CENTER,FAR,TOWER,TUNNEL,GATE=185,393,112,199,102
local HAIRCUT,DRAWN,WON,COSTUME,CASE=0xAA0,0xAA5,0xAA6,0x969,435
local DressUp=require("src.core.game4.DressUp")

return function(game,P)
  local p,walk=P.player,P.walk
  local S=require("tests.drivers.heartgold_route.side")(game,P)
  local count,flag,var,told,hush=S.count,S.flag,S.var,S.told,S.hush
  local phases={}
  local function rest() walk(CENTER,8,13,"up") end
  -- On to the next such day, where a step makes it a new one.
  local function day(wday,hour)
    P.later(((wday-os.date("*t").wday)%7)*86400)
    if hour then P.later((hour-os.date("*t").hour)*3600) end
    walk(CENTER,10,13)
  end
  local function photos() return p.photos and #p.photos or 0 end
  -- A key takes two frames to arrive.
  local function key(name) P.tap(name);for _=1,4 do P.tick() end end

  phases.townhair={needs=function() assert(p.badges==16 and #p.party>1,"A finished adventure") end,run=function()
    -- The older brother works on Tuesday, the younger one on Wednesday.
    for _,who in ipairs({{3,1,500,"117/10","117/11","117/12","117/13"},{4,2,300,"117/17","117/18","117/19","117/20"}}) do
      day(who[1])
      walk(TUNNEL,8,20)
      local cash,mon=p.money,p.party[2]
      local before=mon.friendship
      hush()
      S.member=2
      S.greet(who[2])
      told(unpack(who,4))
      assert(p.money==cash-who[3] and flag(HAIRCUT) and mon==p.party[2],"A haircut")
      assert((mon.friendship or 0)>(before or 0) or before==255,"It is happier")
      hush()
      S.greet(who[2])
      told(who[2]==1 and "117/16" or "117/23")
      assert(p.money==cash-who[3],"One a day")
      S.member=nil
    end
    rest()
  end}

  phases.townlottery={needs=function() assert(var(0x4136)==0) end,run=function()
    day(5)
    walk(TOWER,8,9)
    hush()
    S.greet(1)
    local bank=S.said[1]:match("^%d+")
    local function m(id) return bank.."/"..id end
    told(m(28),m(31),m(32))
    assert(flag(DRAWN),"A ticket")
    hush()
    S.greet(1)
    if flag(WON) then told(m(29)) else told(m(45),m(31),m(32),m(35)) end
    -- On to a day whose number ends like the Trainer's ID.
    local days
    for n=1,60 do
      local date=tonumber(os.date("%Y%m%d",os.time()+n*86400))
      local number=math.floor(((date%2^20+p.trainerId)*1103515245+12345)%2^32/65536)
      if not days and number%10==p.trainerId%10 then days=n end
    end
    P.later(assert(days,"A lucky day")*86400)
    walk(CENTER,10,13)
    walk(TOWER,8,9)
    local bag=0
    for _,n in pairs(p.inventory) do bag=bag+n end
    hush()
    S.greet(1)
    told(m(28),m(32),m(33),m(44))
    local now=0
    for _,n in pairs(p.inventory) do now=now+n end
    assert(flag(WON) and now==bag+1 and var(0x4136)==0,"A prize")
    hush()
    S.greet(1)
    told(m(29))
    print("HeartGold: the lottery was won after "..days.." days")
    rest()
  end}

  -- The camera takes its picture by itself.
  local function camera()
    if not game.pc then return false end
    P.tick()
    return true
  end

  phases.towndress={needs=function() assert(count(CASE)==0 and var(0x40F8)==0,"No Fashion Case yet") end,run=function()
    hush()
    -- Lyra waits behind the first door.
    walk(TUNNEL,20,7)
    told("116/8")
    assert(count(CASE)==1 and var(0x40F8)==1,"The Fashion Case")
    S.member=1
    local put,named,looked=false,nil,nil
    S.screen=function()
      local m=game.pc
      if not m then return false end
      if m.pages and m.mon and m.front then
        if m.prompt then key("z") return true end
        if m.cover[1]>0 or m.cover[2]>0 or m.swap or m.above or #m.flights>0 then key("z") return true end
        if not put then
          -- With the hand: one thing from the tray to the Pokémon.
          key("e")
          key("z")
          assert(m.carry and m.carry.item.kind=="accessory","Something in the hand")
          for _=1,40 do if m.hand.x>=188 then break end;key("right") end
          for _=1,40 do if m.hand.y>=70 and m.hand.y<=84 then break end;key(m.hand.y<70 and "down" or "up") end
          key("z")
          for _=1,10 do P.tick() end
          assert(not m.carry and #m.front+#m.back==2,"One thing on the stage")
          key("x")
          assert(not m.hand,"The hand is put away")
          put=true
        end
        key("z")
        return true
      elseif m.line and m.words then
        named=true
        if m.asking then key("z")
        elseif m.line.words[1] and m.at~=nil and m.line.words[1]~=65535 and m.at==0 and m.buttons then key("down")
        else key("z") end
        return true
      end
      looked=true
      key("z")
      return true
    end
    hush()
    S.greet(9)
    told("117/39","117/41","117/44","117/42","117/43","117/45","117/46","117/52")
    local picture=assert(DressUp.saved(p,0),"The picture")
    assert(picture.species==p.party[1].species and #picture.items==1 and named and picture.word~=65535,"With a thing on it and a name")
    looked=false
    walk(TUNNEL,2,50,"up")
    assert(looked,"It hangs on the wall")
    S.screen,S.member=camera,nil
    -- In the uniform of Team Rocket, which comes off again.
    local n=photos()
    hush()
    walk(TUNNEL,20,8)
    S.greet(10)
    told("117/29","117/30","117/31","117/32")
    assert(photos()==n+1 and not flag(COSTUME),"A photo in uniform: "..photos().." after "..n)
    S.screen=nil
    rest()
  end,after=function() assert(DressUp.saved(p,0) and photos()>0,"The pictures are kept") end}

  phases.townalbum={needs=function() assert(photos()>0,"A photo") end,run=function()
    -- Cameron stands in the gate of the Park on some days.
    local n=photos()
    local which
    for d=1,8 do
      day((os.date("*t").wday)%7+1)
      walk(GATE,10,11)
      if not flag(638) then which=d break end
    end
    assert(which,"Cameron is somewhere")
    S.screen=camera
    S.no={}
    hush()
    S.greet(6)
    S.screen=nil
    assert(photos()==n+1 and P.at(GATE,p.x,p.z),"Cameron took a photo")
    print("HeartGold: Cameron after "..which.." days")
    -- Both are in the album of the PC. One is looked at, one thrown away.
    walk(CENTER,11,14)
    local step=0
    S.screen=function()
      local m=game.pc
      if not m then return false end
      for _=1,30 do P.tick() end
      if step==0 then
        key("z")
        for _=1,20 do P.tick() end
        assert(m.list,"What to do with it")
        key("z")
        for _=1,60 do P.tick() end
        assert(m.set and m.set.photo==p.photos[1],"The first photo")
        key("right")
        for _=1,60 do P.tick() end
        assert(m.set and m.set.photo==p.photos[2],"The second photo")
        key("z")
        for _=1,60 do P.tick() end
        step=1
      elseif step==1 then
        key("z")
        for _=1,20 do P.tick() end
        key("down");key("z")
        for _=1,20 do P.tick() end
        assert(m.prompt,"Really?")
        key("up");key("z")
        for _=1,60 do P.tick() end
        step=2
      else key("x") end
      return true
    end
    S.rows={2,3,4,4}
    walk(CENTER,11,13,"up")
    S.screen,S.rows=nil,nil
    assert(photos()==n and step==2,"One photo is gone")
    rest()
  end,after=function() assert(photos()>0,"A photo is left") end}

  phases.townwake={needs=function() assert(count(CASE)==1,"The Fashion Case") end,run=function()
    walk(371,5,3)
    local function masks() local n=0 for id=92,94 do n=n+((p.accessories or {})[tostring(id)] or 0) end return n end
    local function here()
      for _,o in ipairs(game.world:objects(371)) do if o.id==5 then return true end end
      return false
    end
    assert(here(),"Crasher Wake")
    hush()
    S.greet(5)
    told("495/3","495/4","495/5","495/6","495/7","495/8")
    assert(masks()==3 and flag(0x313) and not here(),"Three masks, and he is gone")
    walk(FAR,8,13,"up")
    walk(371,17,5)
    assert(not here(),"He doesn't come back")
    walk(FAR,8,13,"up")
  end}

  for name,phase in pairs(phases) do
    phase.after=phase.after or function() assert(not game.menu and not game.pc,name.." is over") end
  end
  return phases
end
