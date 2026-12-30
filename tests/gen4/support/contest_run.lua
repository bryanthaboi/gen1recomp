-- Plays the Bug-Catching Contest headlessly: field_run for the walking and the
-- talking, and here the battles, the screens after them and the shared clock.
require("tests.gen4.support.regions")
love=love or {graphics={},image={},filesystem={},timer={},audio={},sound={},math={random=math.random}}
-- The region is only opened here while its file says open=false. World makes
-- its own list of the open maps, so this comes before it.
local Maps=require("src.core.game4.Maps")
assert(Maps[487] or not package.loaded["src.core.game4.World"],"contest_run comes too late for World")
Maps[487]=Maps[487] or Maps.all[487]
local Run=require("tests.gen4.support.field_run")
local Phone=require("src.core.game4.field.Phone")
local Swap=require("src.core.game4.BugContestSwap")
local Dialogue=require("src.core.game4.Dialogue")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Contest={now=1798200000,weekday=3}
-- Whether the save, the field and the battles know about it.
Contest.wired=require("src.core.game4.Profile").fields.contest~=nil
local date=os.date
os.date=function(format,time)
  local now=date(format,time)
  if format=="*t" and not time then now.wday=Contest.weekday end
  return now
end
Phone.now=function() return Contest.now end

-- weekday as in os.date: 3 is Tuesday. change(p) edits the save first.
function Contest.new(cart,sprite,starter,change)
  local p=goldenrod(sprite,starter)
  p.clock=Contest.now
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,b,i)
    s.question=b.."/"..i
    s.said[#s.said+1]=s.question
    if os.getenv("TRACE") then print("",s.question,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id),
      ((s.game.dialogue:message(b,i,s.buffers or {}) or ""):gsub("[\r\n\f]","/"))) end
  end})
  r.no,r.said={},{}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  return r
end

-- Walks up to the officer of the gate at Route 35 and starts.
function Contest.enter(r)
  r:walk(76,366,336)
  r:walk(102,24,4,"up")
  return r
end

-- The panel loads its pictures when it is first shown. This is all that the
-- rules of the screen need from them.
local text
function Contest.blind(cart,swap)
  text=text or Dialogue.new(cart)
  swap.ui=swap.ui or {text=text}
  return swap
end

-- Goes on until the player can walk again. pick(battle) gives the key for each
-- choice in a battle, keep says whether to swap.
function Contest.settle(r,cart,pick,keep)
  local game,wait=r.game,0
  for _=1,20000 do
    local battle,menu=game.battle,game.menu
    if battle then
      if battle.phase=="choose" then pick(battle) else battle:keypressed("z") end
      if game.battle==battle then battle:update(0.1) end
    elseif menu and getmetatable(menu)==Swap then
      Contest.blind(cart,menu)
      if menu.phase=="ask" then menu:keypressed(keep and "z" or "x")
      elseif menu.phase=="wait" then menu:keypressed("z") end
      if game.menu==menu then menu:update(1/30) end
    elseif menu and menu.registering then menu.onClose()
    elseif game.motion then game:updateMotion(1/30)
    elseif r.ev.thread or r.ev.checkFrame or game.dialog or game.list or game.pc then r:drain()
    else
      wait=wait+1
      if wait>2 then return r end
      r.ev:update(1/30)
    end
  end
  error("The Contest did not go on: event "..tostring(r.ev.id))
end

-- A battle against one of the Park's Pokémon, as a step into the grass starts it.
function Contest.meet(r,cart,species,level,pick,keep)
  r.game:startBattle(species,level)
  return Contest.settle(r,cart,pick,keep)
end

-- BALL, and what becomes of it: caught or missed.
function Contest.throw(caught)
  return function(battle)
    battle.random=function(low,high)
      if not low then return caught and 0 or 0.999 end
      return caught and (high and low or 1) or high or low
    end
    if battle.menu=="field" then battle:_select() end
    battle.cursor=2
    battle:_select()
  end
end
function Contest.flee(battle)
  battle.random=function(low) return low and 1 or 0 end
  if battle.menu=="field" then battle:_select() end
  battle.cursor=3
  battle:_select()
end

return Contest
