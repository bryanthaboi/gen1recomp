-- Real receiver, synthetic HG box, single-screen input. Use a disposable
-- copy standing directly in front of Professor Park after his introduction.
return function(game)
  local source=assert(os.getenv("POKEPORT_DRIVER"))
  local ui=assert(loadfile((source:gsub("[^/]+$","black_host.lua"))))()(game)
  local f,press,touch,wait=ui.frame,ui.press,ui.touch,ui.wait
  local view=require("src.core.game4.Preferences")
  local single=require("src.core.game5.offline.Slingshot").single
  local function at(x,y)
    local l,t,s=view.viewport(false)
    return l+2*s*(x+.25),t+2*s*(y+.25)
  end
  local function recruit()
    assert(f.zone==381 and game:quickSaveAllowed())
    print("Talk to Professor Park",f.x,f.z,f.direction)
    if f.x==10 and f.z>8 and f.z<=11 then
      for i=1,3 do
        if f.z==8 then break end
        press("up",22)
      end
    end
    if f.direction~=0 then press("up",24) end
    for i=1,130 do
      if f.donor_status==1 then break end
      if f.overlay==107 then wait(25) else press("z",21) end
    end
    wait(45)
    print("Lab",f.frame,f.overlay,f.donor_status,f.donor_space,f.x,f.z,f.direction)
    assert(f.overlay==107 and f.donor_mode==1 and f.donor_status==1)
    assert(game:singleIndex()==2,"Lab messages hidden")
    return tonumber(f.donor_space)
  end
  ui.title()
  if game.dualScreen then press("f6") end
  ui.continueSingle()
  local before=recruit()
  assert(before>=6)
  press("x",198)
  assert(f.donor_status==0 and game:singleIndex()==2,"cancel prompt")
  touch(220,82,false,190)
  assert(f.donor_status==1,"No did not return to recruitment")
  local hg={schema=1,engine="game4",version="heartgold",name="LYRA",sprite=97,
            trainerId=1234,party={{species=155}},box={}}
  for i,species in ipairs({19,161,152,155,158,179}) do
    hg.box[i]={species=species,pid=77660+i,level=15,moves={33},ball=4}
  end
  local bytes=require("src.core.SaveSerializer").encode(hg)
  love.filedropped({
    getSize=function() return #bytes end,getFilename=function() return "fixture.lua" end,
    open=function(_,mode) assert(mode=="r") return true end,
    read=function(_,n) assert(n==#bytes) return bytes end,close=function() end,
  })
  wait(8)
  local d=assert(game.donor,game.hint)
  assert(d.lab and #d.rows==6,d.message)
  for i=1,5 do touch(100,12+i*24) end
  touch(151,180)
  touch(100,36)
  touch(40,180)
  assert(#d.selected==6 and d.phase=="confirm" and not d.yes,d.message)
  touch(60,156)
  assert(d.phase=="play")
  local p=d.play
  wait(164)
  assert(p:active())
  -- Aim at jumps using their initial velocity and gravity. Only mouse
  -- events control the slingshot. No writes to the simulation or save.
  local function target(m)
    local j=m.jump
    if not j or j.t>7 then return end
    local dst=p.sites[m.site]
    local x,y,frames=m.x,m.y,20
    for _=1,3 do
      local t=(j.t+frames)/j.length
      x=j.x+(dst.x-j.x)*t
      y=j.y+(dst.y-j.y)*t-4*j.height*t*(1-t)
      frames=14+math.floor((184-y)/16)
    end
    return x,y
  end
  local function shoot(x,y)
    local px,py=at(128,single.bowY)
    game:mousepressed(px,py,1,false)
    local tx,ty=at(math.floor(128+(128-x)*single.bowScale/2+.5),
                   math.floor(single.bowY+(201-y)*single.bowScale/2.25+.5))
    game:mousemoved(tx,ty)
    if p.shots==0 then ui.snap("lab-aim") end
    game:mousereleased(tx,ty,1)
  end
  while p:active() do
    if p.cooldown==0 and #p.balls==0 then
      for _,m in ipairs(p.creatures) do
        if not m.caught then
          local x,y=target(m)
          if x then shoot(x,y) break end
        end
      end
    end
    wait(1)
  end
  wait(86)
  print("Caught",#p.caught,p.shots,p.score)
  assert(#p.caught==6 and d.phase=="confirm" and not d.yes)
  ui.snap("lab-results")
  touch(63,154)
  assert(not game.donor and not game.donorFrames)
  local saved,last=0,-1
  for i=1,5400 do
    if f.donor_status~=last then
      last=tonumber(f.donor_status)
      print("Receiver",i,last,f.donor_saved,f.overlay,game.hint)
    end
    assert(f.donor_status>=0,"receiver rejected batch")
    saved=math.max(saved,tonumber(f.donor_saved))
    if game:quickSaveAllowed() then break end
    if i%43==0 then press("x",0) else wait(1) end
  end
  assert(saved==6 and f.zone==381 and game:quickSaveAllowed(),"Lab did not return to the field")
  -- Keep the isolated destination for diagnosing reloads separately.
  if os.getenv("BLACK_QA_ROOT")=="/out" then
    local file=assert(io.open("/out/lab.sav","wb"))
    local bytes=assert(love.filesystem.read("saves/black/full/saves/pokeblack.sav"))
    assert(#bytes==524288)
    file:write(bytes)
    file:close()
  end
  press("f2",405)
  assert(recruit()==before-saved,"PC occupancy after reload")
  print("Lab single-screen catch, six transfers, save, return and reload passed")
end
