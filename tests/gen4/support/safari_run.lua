-- Plays the Safari Zone headlessly: contest_run for the walking, the talking
-- and the shared clock, and here the battles without a Pokémon and the two
-- screens. The region is opened in memory.
require("tests.gen4.support.regions")
local Maps=require("src.core.game4.Maps")
for id,name in pairs(Maps.region) do
  if name=="safari" then
    assert(Maps[id] or not package.loaded["src.core.game4.World"],"safari_run comes too late for World")
    Maps[id]=Maps.all[id]
  end
end
local Contest=require("tests.gen4.support.contest_run")
local Safari={clock=Contest}

-- change(p) edits the save first. Baoba has called already.
function Safari.new(cart,sprite,change)
  local r=Contest.new(cart,sprite,155,function(p)
    p.vars[tostring(0x4057)]=1
    p.savings,p.money=0,20000
    if change then change(p) end
  end)
  return r
end

-- Goes on until the player can walk again. pick(battle) chooses in a battle,
-- screen(menu) works a screen of the Safari Zone.
function Safari.settle(r,pick,screen)
  local game,wait=r.game,0
  for _=1,30000 do
    local battle,menu=game.battle,game.menu
    if battle then
      if battle.phase=="choose" then pick(battle) else battle:keypressed("z") end
      if game.battle==battle then battle:update(0.1) end
    elseif menu and menu.safari then screen(menu)
    elseif menu and menu.registering then menu.onClose()
    elseif game.motion then game:updateMotion(1/30)
    elseif r.ev.thread or r.ev.checkFrame or game.dialog or game.list or game.pc then
      game.fade=nil
      if game.dialog then
        game.textTime=1e7
        local no=game.prompt and not game.pages[1] and r.refuse[r.ev.id]
        game:advance(no and "x" or "z")
      else r.ev:update(1/30) end
    else
      wait=wait+1
      if wait>2 then return r end
      r.ev:update(1/30)
    end
  end
  error("The Safari Zone did not go on: event "..tostring(r.ev.id))
end

function Safari.meet(r,species,level,pick)
  r.game:startBattle(species,level)
  return Safari.settle(r,pick)
end

-- What to choose: 1 a Ball, 2 bait, 3 Run, 4 mud. roll answers the battle's
-- random numbers, random(n) from 1 to n.
function Safari.pick(cursor,roll)
  return function(battle)
    if roll then battle.random=roll end
    if battle.menu=="field" then battle:_select() end
    battle.cursor=cursor
    battle:_select()
  end
end
function Safari.lowest(low,high) if not low then return 0 end return high and low or 1 end
function Safari.highest(low,high) if not low then return 0.999 end return high or low end

return Safari
