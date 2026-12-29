-- Pictures of the battle beside Lance: the trainers, both sides coming out,
-- the first command, a replacement and the end. Use a fresh, imported test
-- identity. HG_PARTNER_FOLLOW=1 has the player's first Pokémon walk along,
-- HG_PARTNER_ALONE=1 shows only the opening without Lance.
--   HG_PARTNER_OUT=/out hg-driver tests/drivers/heartgold_partner.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_PARTNER_OUT"),"set HG_PARTNER_OUT")
  local alone=os.getenv("HG_PARTNER_ALONE")=="1"
  local follow=os.getenv("HG_PARTNER_FOLLOW")=="1"
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  game.strict,game.title=true,nil
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=33,665,404,"up"
  p.starter=155
  p.party={{species=157,level=60,moves={33,52},isStarter=true},{species=16,level=20,moves={33,16}}}
  Roster.prepare(game.cart,p)
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  game.followerVisible=function() return follow end
  local shot=0
  local function picture(name)
    game:draw()
    local image=game.canvas:newImageData()
    shot=shot+1
    local f=assert(io.open(("%s/%02d-%s.png"):format(out,shot,name),"wb"))
    f:write(image:encode("png"):getString())
    f:close()
    image:release()
  end
  local result
  game:challenge("trainer",479,function(how) result=how end,alone and 499 or {trainer=499,partner=675,beside=true})
  local b=game.battle
  b.backdrop=9
  local seen,last={},nil
  local function look()
    local a=b.anim
    if a and a.kind=="send" and a.frame>=0 then
      local mark=(b:isAlly(a.mon) and "ally" or "foe")..(a.parts and "" or "-later")
      local tick=math.floor(a.frame/6)
      if not seen[mark..tick] then seen[mark..tick]=true picture(mark..("-%02d"):format(tick*6)) end
    elseif a and a.kind=="entrance" and a.frame>75 then
      local tick=math.floor(a.frame/12)
      if not seen["in"..tick] then seen["in"..tick]=true picture("in-"..tick*12) end
    elseif not a and b.printer and b.printer.done and b.message~=last then
      last=b.message
      picture("text")
    end
  end
  for _=1,30000 do
    if result then break end
    if b.phase=="choose" then
      if not seen.menu then
        seen.menu=true
        picture("field")
        b.menu="command" picture("command")
        b.menu,b.pendingMove="target",b.moves[1] picture("target")
        b.menu="field"
      end
      if alone then result="won" break end
      for _,foe in ipairs(b.foes) do foe.hp=math.min(foe.hp,1) end
      b:_act(b.moves[1],b:livingFoes()[1].mon)
    end
    game:step(1/60)
    look()
  end
  assert(result=="won","the battle ended "..tostring(result))
  print("PARTNER",shot)
  game.followerVisible=function() return false end
  love.event.quit(0)
end
