-- Pictures of a battle with weather and bad poison: the icon beside both HP
-- bars, the sandstorm at the end of a turn and a turn of Focus Punch. Run in
-- an isolated heartgold-test-* identity; HEARTGOLD_BATTLE_FRAMES is a folder.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_conditions must run in a heartgold-test-* profile")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Rules=require("src.core.game4.battle.Rules")
  local folder=os.getenv("HEARTGOLD_BATTLE_FRAMES")
  game.strict,game.title=true,nil

  local function picture(name)
    game:draw()
    local data=game.canvas:newImageData()
    if folder and folder~="" then
      local f=assert(io.open(folder.."/"..name..".png","wb"))
      f:write(data:encode("png"):getString())
      f:close()
    end
    data:release()
  end

  local p=Profile.new(0,"Ethan")
  Profile.prepare(p)
  p.map,p.x,p.z,p.dir,p.starter=38,363,420,"up",155 -- Route 34
  p.party={{species=155,level=30,moves={201,264,164,33},pid=0,ot="Ethan",otId=p.trainerId}}
  Roster.prepare(game.cart,p)
  p.party[1].status="toxic"
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end

  game:startBattle(143,30)
  local b=assert(game.battle,"no battle")
  local shown,taken={},{}
  local function run(limit,want)
    for i=1,limit do
      if b.phase=="choose" and not b.resume and not b.anim and want==nil then return end
      game:update(1/60)
      if i%4==0 then game:draw() end
      local text=(b.message or ""):gsub("%s+"," ")
      if text~="" and not shown[text] and b.printer and b.printer.done then
        shown[text]=true
        print("conditions: "..text)
        for key,name in pairs({["sandstorm rages"]="sand",["is buffeted"]="buffet",["hurt by poison"]="poison",
            ["tightening"]="focus",["badly poisoned"]="toxic",["substitute"]="substitute"}) do
          if text:find(key,1,true) and not taken[name] then taken[name]=true picture(name) end
        end
      end
      if i%20==0 then game:keypressed("z") game:keyreleased("z") end
    end
  end
  run(6000)
  b.foe.moves,b.foe.pp={},{}
  b.foe.moves[1]=Rules.move(game.cart,92,b.foe.pp)
  b.foe.ability,b.ally.ability=0,0
  picture("command")
  b:_act(b.ally.moves[1]) run(6000)
  b.foe.status="toxic" b.foe.volatile.toxic=0
  b:_act(b.ally.moves[2]) run(6000)
  picture("icons")
  if b.ally.hp>0 then b:_act(b.ally.moves[3]) run(6000) picture("after") end
  for _,name in ipairs({"sand","poison","focus"}) do assert(taken[name],name.." was never shown") end
  print("heartgold_conditions: passed")
end
