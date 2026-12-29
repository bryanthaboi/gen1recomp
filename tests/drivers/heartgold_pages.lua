-- Pictures of attacks told in the order of the cartridge: one after every
-- message, HP bar, pictures and fall, in single and double battles, on one and
-- two screens. Run in an isolated heartgold-test-* identity;
-- HEARTGOLD_BATTLE_FRAMES is a folder.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_pages must run in a heartgold-test-* profile")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Rules=require("src.core.game4.battle.Rules")
  local folder=os.getenv("HEARTGOLD_BATTLE_FRAMES")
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
  local function run(b,watching)
    local said,clip,frame
    for i=1,20000 do
      if game.battle~=b or b.phase=="choose" and not b.resume and not b.anim then return end
      if watching then
        if b.printer and b.printer.done and b.printer~=said then said=b.printer picture() end
        local a=b.anim
        if a and a.kind=="move" and a.frame>=0 then
          -- The middle of the pictures, of a fall, and the end of the part.
          local sink=nil
          for _,bar in pairs(a.bars or {}) do if bar.faint then sink=bar.sink+4 end end
          local cues={(a.hit or 4)-2,sink or a.length-4}
          if a~=clip then clip,frame=a,0 end
          for _,at in ipairs(cues) do if frame<at and a.frame>=at then picture() end end
          frame=a.frame
        end
      end
      game:update(1/60)
      if i%6==0 then game:draw() end
      if i%30==0 and not b.anim then game:keypressed("z") game:keyreleased("z") end
    end
    error(scene.." did not end")
  end
  local function begin(double,moves,ally)
    local p=Profile.new(0,"Ethan")
    Profile.prepare(p)
    p.map,p.x,p.z,p.dir,p.starter=38,363,420,"up",155 -- Route 34
    p.party={{species=ally or 155,level=30,moves=moves,pid=0,ot="Ethan",otId=p.trainerId},
      {species=17,level=30,moves={150},pid=0,ot="Ethan",otId=p.trainerId}}
    Roster.prepare(game.cart,p)
    game.player=p
    game:place()
    game.fade,game.areaTimer=nil,0
    if game.events then game.events.thread=nil end
    if double then game:challenge("trainer",10,function() end) else game:startBattle(143,30) end
    local b=assert(game.battle,"no battle")
    run(b)
    b.random=function(n) return (n==100 or n==16) and 1 or n end
    for _,place in ipairs(b:places(2)) do
      place.mon.moves={Rules.move(game.cart,150,place.mon.pp)}
      place.mon.ability=0
    end
    return b
  end
  for _,dual in ipairs({false,true}) do
    game.options.dualScreen=dual
    game:applyOptions()
    local suffix=dual and "-two" or "-one"
    local function single(name,move,setup)
      scene,count=name..suffix,0
      local b=begin(false,{move,33})
      if setup then setup(b.ally,b.foe) end
      b:_act(b.ally.moves[1])
      run(b,true)
      print("pages: "..scene.." "..count)
      game.battle=nil
    end
    single("recoil",36,function(ally,foe) foe.hp=20 ally.hp=10 end)
    single("burn",52)
    if not dual then
      single("doll",33,function(_,foe) foe.volatile.substitute=3 end)
      single("berry",33,function(_,foe)
        foe.hp=math.floor(foe.maxHp/2)+3
        require("src.core.game4.battle.Holding").give(game.cart,nil,foe,158)
      end)
      single("explosion",153)
    end
    scene,count="quake"..suffix,0
    -- The first target flies, so the pictures come with the second.
    local b=begin(true,{89,33},155)
    b.allies[2].hp=5
    b:_act(b.ally.moves[1],b.foes[1])
    b:_act(b.ally.moves[1],b.foes[1])
    run(b,true)
    print("pages: "..scene.." "..count)
    game.battle=nil
  end
  print("heartgold_pages: passed")
end
