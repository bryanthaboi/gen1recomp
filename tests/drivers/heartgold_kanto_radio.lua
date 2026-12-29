-- Pictures of Kanto's radio on one and two screens, and of Snorlax on Routes
-- 11 and 12 before, while and after it wakes. Run in an isolated
-- heartgold-test-* identity; HEARTGOLD_RADIO_FRAMES is a folder.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_kanto_radio must run in a heartgold-test-* profile")
  local Gear=require("src.core.game4.Gear")
  local Strip=require("tests.gen4.support.gear")
  local Maps=require("src.core.game4.Maps")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local folder=os.getenv("HEARTGOLD_RADIO_FRAMES")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="fuchsia" or Maps.region[id]=="vermilion" then Maps[id]=row end end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  game.world=require("src.core.game4.World").new(game.cart)
  game.scene=require("src.core.game4.Scene").new(game.cart,game.world)
  game.strict,game.title=true,nil
  game.world.random=function() return 100 end
  local function picture(name)
    game:draw()
    if not folder or folder=="" then return end
    local data=game.canvas:newImageData()
    if game.dualScreen then
      local both,lower=love.image.newImageData(512,768),game.bottom:newImageData()
      both:paste(data,0,0,0,0,512,384)
      both:paste(lower,0,384,0,0,512,384)
      data:release() lower:release()
      data=both
    end
    local f=assert(io.open(("%s/%s-%s.png"):format(folder,name,game.dualScreen and "two" or "one"),"wb"))
    f:write(data:encode("png"):getString())
    f:close()
    data:release()
  end
  local function place(map,x,z,dir)
    local p=Profile.new(0,"Ethan")
    Profile.prepare(p)
    p.map,p.x,p.z,p.dir,p.starter=map,x,z,dir,155
    p.gear,p.mapCard,p.radioCard,p.nationalDex,p.badges=true,true,true,true,16
    for _,id in ipairs({"280","287"}) do p.flags[id]=true end
    p.flags["609"],p.flags["795"]=false,false
    p.party={{species=155,level=60,moves={33},pid=0,ot="Ethan",otId=p.trainerId}}
    Roster.prepare(game.cart,p)
    game.player=p
    game.world:setPlayer(p)
    game:place()
    -- The first place of a new game hides those who come later.
    p.flags["609"],p.flags["795"]=false,false
    game.world:resetObjects(map)
    game:place()
    game.fade,game.areaTimer=nil,0
    if game.events then game.events.thread=nil end
    return p
  end
  local function open()
    game.menu=Gear.new(game.cart,game.player,function() game.menu=nil end)
    local gear=game.menu
    gear.game,gear.audio=game,game.audio
    Strip.to(gear,"radio")
    return gear,gear.radio
  end
  for _,dual in ipairs({false,true}) do
    game.options.dualScreen=dual
    game:applyOptions()
    local p=place(19,1354,305,"up")
    for _=1,20 do game:step(1/30) end
    picture("route11")
    local gear,radio=open()
    for _,s in ipairs({{"music",112,76},{"talk",152,76},{"static",158,86},{"flute",128,48},{"between",128,92}}) do
      radio.x,radio.y=s[2],s[3]
      radio:pointer(s[2],s[3])
      radio.drag=nil
      for _=1,140 do gear:update(1/60) end
      picture(s[1])
    end
    radio.x,radio.y=128,48
    radio:pointer(128,48)
    radio.drag=nil
    gear:keypressed("x") gear:keypressed("x")
    game.menu=nil
    assert(game.audio.radio==1102,"The flute plays on")
    game:talk()
    -- The message closes by itself once the cry is over.
    for _=1,600 do
      if game.dialog then break end
      game:step(1/30)
    end
    assert(game.dialog,"Snorlax opens its eyes")
    game.textTime=1e7
    picture("awake")
    game.events.thread,game.dialog,game.pages=nil,nil,{}
    p=place(20,1410,306,"right")
    for _=1,20 do game:step(1/30) end
    picture("route12")
    for id=15,18 do game.world:object(20,id).hidden=true end
    picture("route12-after")
  end
  print("HeartGold: Kanto's radio, pictures done")
  love.event.quit(0)
end
