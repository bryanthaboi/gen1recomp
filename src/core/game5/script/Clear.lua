local Scenes=require("src.core.game5.Scenes")
local Clear={}

local function returning(s)
  assert(s.member==866 and s.entry==2 and s.limit.returning,"unexpected clear instruction")
end

-- The state 10 common event writes a future location. Do not start a
-- bedroom visit (or its other entry events) during the ending sequence.
function Clear.home(s)
  local p=s.g.player
  assert(not p.postgame and not (p.flags and p.flags[0x960]) and not s.limit.returning,"already cleared")
  s.limit.returning=true
  s:common(866,2,158)
  s.limit.returning=nil
  assert(p.flags[0x960] and s.limit.home,"incomplete return event")
  require("src.core.game5.field.GateBoard").fame(p)
  require("src.core.game5.script.Postgame").firstClear(p)
end

local function play(g,part,resources)
  local ok,reason=g:playCredits(part,resources)
  assert(ok,reason or "Unable to play the ending.")
end

local function ending(s)
  local mode=s:word()
  if mode==1 then return require("src.core.game5.script.Postgame").ending(s) end
  local g=s.g
  assert(s.zone.id==278 and s.member==556 and s.at==0x15fc and mode==0
    and s.trainer==232 and s.result=="win" and not g.player.postgame,
    "ending requires the final trainer victory")
  local resources,err=require("src.core.game5.Credits").load(g.cart)
  assert(resources,err)
  play(g,"credits",resources)
  Scenes.timed(g,"creditWait",61/60)
  play(g,"demo",resources)
  Scenes.timed(g,"creditWait",61/60)
  Clear.home(s)
  require("src.core.game5.field.Roamers").revive(g)
  local lifecycle=require("src.core.game5.Lifecycle")
  for attempt=1,8 do
    local saved,reason=lifecycle.firstClear(g)
    if saved then s.limit.committed=true break end
    if attempt==8 or not g:ask("Saving failed. Retry saving?") then
      error("Game was not saved ("..tostring(reason)..").")
    end
  end
  -- The disk write is irreversible. Errors in the final display must
  -- leave both the live player and the saved location at home.
  Scenes.timed(g,"creditWait",61/60)
  play(g,"end",resources)
end

function Clear.install(C)
  C[0x156]=ending
  C[0xe4]=function(s)
    returning(s)
    if s.limit.clearMode==1 then
      assert(not s.limit.hadSecondClear and s:value()==2,"unsupported clear milestone")
      s.milestone=2
      return
    end
    assert(s:value()==1,"unsupported clear milestone")
    s.milestone=1
  end
  C[0xd9]=function(s)
    local point=s:value()
    -- D9 records a return point. Only the clear script follows it with
    -- the home location and checks that the milestone was earned.
    if s.member~=866 then
      if point>=1 and point<=17 then s.g.player.returnPoint=point end
      return
    end
    returning(s)
    if s.limit.clearMode==1 then
      assert((s.limit.hadSecondClear or s.milestone==2) and point==1,"unsupported return point")
    else
      assert(s.milestone==1 and point==1,"unsupported return point")
    end
    s.g.player.returnPoint=point
    s.returnPoint=point
  end
  C[0xdc]=function(s)
    returning(s)
    local zone,dir,x,height,y=s:value(),s:value(),s:value(),s:value(),s:value()
    assert(s.returnPoint==1 and zone==391 and dir==1 and x==5 and height==0 and y==6,
      "unsupported home location")
    local p=s.g.player
    p.map,p.x,p.y,p.dir="bedroom",x,y,"down"
    p.rail,p.upper,p.liftHeight=nil,nil,nil
    s.limit.home=true
  end
end

return Clear
