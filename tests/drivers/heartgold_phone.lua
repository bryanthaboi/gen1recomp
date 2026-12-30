-- Pictures of calls on the Pokégear, on one and two screens: a trainer, Oak
-- and a Gym Leader with their questions, and a place without reception. Run in
-- an isolated heartgold-test-* identity; HEARTGOLD_PHONE_FRAMES is a folder.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_phone must run in a heartgold-test-* profile")
  local Gear=require("src.core.game4.Gear")
  local Strip=require("tests.gen4.support.gear")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local folder=os.getenv("HEARTGOLD_PHONE_FRAMES")
  game.strict,game.title=true,nil
  local scene,count
  local function picture()
    count=count+1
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
    local f=assert(io.open(("%s/%s-%02d.png"):format(folder,scene,count),"wb"))
    f:write(data:encode("png"):getString())
    f:close()
    data:release()
  end
  local function place(map,x,z)
    local p=Profile.new(0,"Ethan")
    Profile.prepare(p)
    p.map,p.x,p.z,p.dir,p.starter=map,x,z,"up",155
    p.gear,p.mapCard,p.nationalDex,p.badges=true,true,true,16
    for id=0,74 do p.contacts[tostring(id)]=true end
    for id=1,120 do p.caught[tostring(id)],p.seen[tostring(id)]=true,true end
    p.party={{species=155,level=30,moves={33},pid=0,ot="Ethan",otId=p.trainerId}}
    Roster.prepare(game.cart,p)
    game.player=p
    game:place()
    game.fade,game.areaTimer=nil,0
    if game.events then game.events.thread=nil end
  end
  -- A picture of every page and question, answering with the first choice.
  local function call(name,id,change)
    scene,count=name..(game.dualScreen and "-two" or "-one"),0
    game.menu=Gear.new(game.cart,game.player,function() game.menu=nil end)
    local gear=game.menu
    Strip.to(gear,"phone")
    -- No sound: the call would wait for the ringing, which nobody plays here.
    gear.game,gear.audio=game,{effect=function() end}
    for i,contact in ipairs(gear.contacts) do if contact==id then gear.cursor,gear.first=i,math.max(1,i-5) end end
    if change then change(game.player) end
    gear:keypressed("z")
    gear:keypressed("z")
    gear:update(0.05)
    picture()
    for _=1,60 do
      for _=1,40 do if gear.lines then gear:update(0.1) end end
      if not gear.lines then break end
      picture()
      gear:keypressed("z")
    end
    assert(not gear.lines,name.." did not hang up")
    game.menu=nil
    print("phone: "..scene.." "..count)
  end
  for _,dual in ipairs({false,true}) do
    game.options.dualScreen=dual
    game:applyOptions()
    place(38,363,420)
    call("joey",10)
    call("oak",2)
    call("janine",26,function(p) p.badges=16 end)
    game.player.map=343 -- the Safari Zone, for the header alone
    call("nowhere",10)
    game.player.map=38
  end
  print("heartgold_phone: passed")
end
