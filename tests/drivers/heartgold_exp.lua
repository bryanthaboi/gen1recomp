-- Observe the upper LCD through a knockout, including the fainted message
-- before the EXP animation starts. The saved EXP can change before the HUD.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local Profile=require("src.core.game4.Profile")
  game.strict,game.title,game.speedOverride=true,nil,nil

  local function barWidth(battle)
    game:draw()
    -- The first row of the 96-pixel gauge starts at (152,135) at DS scale.
    local row=game.canvas:newImageData(1,1,152*2,135*2,96*2,1)
    local ink=battle.ui.hp[11]
    local width=0
    for x=0,95 do
      local r,g,b=row:getPixel(x*2,0)
      if math.abs(r-ink[1])<.01 and math.abs(g-ink[2])<.01 and math.abs(b-ink[3])<.01 then
        width=width+1
      end
    end
    row:release()
    return width
  end

  local function run(speed,levelUp)
    local p=Profile.new(0,"ETHAN")
    p.map,p.x,p.z,p.dir=33,665,404,"left"
    local initial=levelUp and 169 or 140
    p.starter,p.level,p.experience,p.delivered,p.eggReturned=155,5,initial,true,true
    game.player=p
    game.options.speedBattle,game.options.dualScreen=speed,speed==3
    game:applyOptions()
    game:place()
    p.settings[1]=2
    game:startBattle(16,3)
    local battle=game.battle
    assert(game:logicSpeed()==speed)
    battle.random=function(n) return math.ceil(n/2) end
    battle.foe.hp=1

    -- Cyndaquil reaches levels 5, 6 and 7 at 135, 179 and 236 EXP.
    -- A level 3 Pidgey awards 23 EXP, including 13 overflow on a level-up.
    local start=math.floor(96*(initial-135)/44)
    local goal=levelUp and math.floor(96*13/57) or math.floor(96*28/44)
    local last,changes,sawFaint,wrapped=start,0,false,false
    for frame=1,3000 do
      game:update(1/60)
      if not game.battle then break end
      if battle.phase=="choose" then
        battle:keypressed("z") -- field, Fight, Tackle
      elseif battle.foe.hp==0 then
        local width=barWidth(battle)
        if battle.levelWindow and not battle.anim and (not battle.printer or battle.printer.done) then
          battle:keypressed("z")
        end
        if battle.message:find("fainted",1,true) then
          sawFaint=true
          assert(width==start,("EXP jumped from %d to %d during faint at %dx"):format(start,width,speed))
        end
        if width<last then
          assert(levelUp and not wrapped and last==96 and width<=2,
            ("EXP went from %d to %d at %dx frame %d"):format(last,width,speed,frame))
          wrapped=true
        end
        assert(width<=((levelUp and not wrapped) and 96 or goal),"EXP overshot the reward")
        if width>last then changes=changes+1 end
        last=width
      end
    end
    assert(p.wins==1 and p.experience==initial+23,"expected one knockout and one EXP award")
    assert(wrapped==levelUp and p.level==(levelUp and 6 or 5),"unexpected level transition")
    assert(sawFaint and changes>2 and last==goal,"missing EXP animation or incorrect final width")
    print(("HeartGold EXP %dx: %d%s to %d pixels in %d visible steps")
      :format(speed,start,wrapped and " to 96, reset" or "",last,changes))
    return changes
  end
  local normal,fast=run(1,false),run(3,false)
  assert(normal>fast,"3x should complete the same EXP animation in fewer frames")
  run(1,true)
  run(3,true)
end
