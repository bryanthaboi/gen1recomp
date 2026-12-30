-- Poké Transfer from a HeartGold adventure of this test profile into Black or
-- White. TRANSFER_FROM=soulsilver takes a SoulSilver one. The profile needs the
-- data of both games.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"),"black_transfer_lab must run in a test profile")
  local dir,failed=os.getenv("POKEPORT_SHOT_DIR"),false
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..what)
    failed=failed or not ok
  end
  local function wait(n) for _=1,n do coroutine.yield() end end
  local function shot(name)
    if not dir then return end
    local taken=false
    love.graphics.captureScreenshot(function(image)
      local f=assert(io.open(dir.."/"..name..".png","wb"))
      f:write(image:encode("png"):getString()) f:close()
      taken=true
    end)
    for _=1,2000 do if taken then break end wait(1) end
  end
  local function key(name) game:keypressed(name) wait(1) game:keyreleased(name) wait(40) end
  local SaveData=require("src.core.SaveData")
  local from=os.getenv("TRANSFER_FROM") or "heartgold"
  local hg=require("src.core.game4.Profile").new(97,"LYRA",from)
  hg.trainerId,hg.secretId=1234,4321
  hg.party={{species=155,level=5,moves={33},hp=1,pp={}}}
  hg.box={}
  for i,species in ipairs({19,161,152,155,158,179,175}) do
    hg.box[i]={species=species,pid=77660+i,level=15,moves={33},pp={},ball=4,hp=1,pcSlot=i,item=i==1 and 17 or nil,egg=i==7 or nil}
  end
  for _,old in ipairs(SaveData.listSlots(from)) do SaveData.deleteSlot(from,old.id) end
  local slot=assert(SaveData.createSlot(from))
  assert(SaveData.writeSlot(from,slot,hg))
  local p=require("src.core.game5.Profile").new(game.version)
  p.name,p.stage,p.starter,p.trainerId="Hilbert",65,495,3
  p.party,p.badges={game.battle:mon(497,90)},{true,true,true,true,true,true,true,true}
  game.player,game.continue=p,nil
  game:scene("field")
  wait(60)
  game:event(require("src.core.game5.Story").warp,{map="zone:381",x=10,y=8,dir="up"})
  wait(240)
  shot("00_lab")
  for _,a in ipairs(game.field:actors(p)) do
    if a.script==10290 then p.x,p.y=a.x,a.y+1 end
  end
  wait(20)
  key("z")
  wait(60)
  local n=0
  local function dump(tag) if n>=34 then return end n=n+1 shot(("%02d_%s"):format(n,tag)) end
  local Lab=require("src.core.game5.offline.TransferLab")
  local picked,done=0,false
  for _=1,120 do
    local s=game.mode=="services" and game.service
    if s and s.screen==Lab.Play then break end
    if s and not s.box and s.rows then
      if s.title:find("%d / 6") and s.rows[1]:find("Lv") then
        picked=picked+1
        s.index=picked
        if picked==1 or picked==6 then dump("choose") end
      elseif s.title:find("/ 6") then dump("boxes")
      else s.index=#s.rows dump("adventure") end
    elseif game.mode=="confirm" then dump("ask") end
    key("z")
  end
  local s=game.service
  check(s and s.screen==Lab.Play,"the catching game starts with "..picked.." chosen")
  local play=s.play
  for _=1,4000 do if play:active() then break end wait(1) end
  dump("play")
  for i=1,2 do
    local m=play.creatures[i]
    m.jump=nil
    local site=play.sites[m.site]
    m.x,m.y,m.base,m.sleep=site.x,site.y-16,site.y,5000
    for _=1,2000 do if play.cooldown==0 then break end wait(1) end
    local screen=Lab.Play
    screen.tap(game,128,70)
    local gx,gy=128-(m.x-128)/2,70+(201-m.y)/2.25
    screen.drag(game,gx,gy)
    if i==1 then dump("aim") end
    screen.lift(game)
    for _=1,2000 do if #play.balls==0 then break end wait(1) end
  end
  dump("caught")
  local caught=#play.caught
  check(caught>=2,"caught "..caught)
  play.left=1
  for _=1,400 do
    if not game.script then break end
    if game.mode=="dialogue" or game.mode=="confirm" then dump("end") end
    if game.mode=="confirm" then game.cursor=1 end
    key("z")
  end
  check(not game.script,"the event ends")
  check(p.boxes[1] and p.boxes[1][caught]~=nil,"they are in the Box")
  local left=require("src.core.SaveSerializer").decode(SaveData.readSlotSource(from,slot))
  check(#left.box==7-caught,"and no longer in "..from..", "..#left.box.." left")
  local Cart4=require("src.import.gen4.Cart")
  local cart=Cart4.cached(from)
  local world=require("src.core.game4.World").new(cart)
  local why=require("src.core.game4.Profile").refusal(world,left,from)
  check(why==nil,from.." continues it, "..tostring(why))
  check(require("src.core.game4.Inventory").count(left,17)==1,"with the held item in the Bag")
  local kept,_,recovered,err=require("src.core.game5.Persistence").read(game)
  check(kept and not recovered and kept.boxes[1] and kept.boxes[1][caught],"the written save has them too, "..tostring(err))
  love.event.quit(failed and 1 or 0)
  while true do coroutine.yield() end
end
