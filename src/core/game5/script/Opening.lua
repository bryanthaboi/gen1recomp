-- Shared boundary between the staged opening and cartridge field events.
-- Schema-1 saves only store the stage, so fill absent values at the same
-- boundaries. Never reset a variable advanced by a later cartridge event.
local Opening = {}
local starter = {[495]=0,[498]=1,[501]=2}

-- Member 310 entry 21 clears these two flags after the battle and sets
-- them again before leaving. Neither actor occupies the approach while
-- the pursuit is pending. Old saves can lack their initial hide flags.
function Opening.restore(p)
  if p.stage>=5 and p.map=="zone:155" and (p.vars[0x40aa] or 0)<4 then
    for _,flag in ipairs({0x227,0x27c}) do
      if p.flags[flag]==nil then p.flags[flag]=true end
    end
  end
  return p
end

function Opening.sync(p)
  p.vars,p.flags=p.vars or {},p.flags or {}
  local function init(id,value)
    if p.vars[id]==nil then p.vars[id]=value end
  end
  local function set(...)
    for i=1,select("#",...) do
      local id=select(i,...)
      if p.flags[id]==nil then p.flags[id]=true end
    end
  end
  if p.stage>=1 then -- bedroom, member 782
    init(0x4030,starter[p.starter])
    init(0x4081,2)
    set(0x961,0x1f4,0x1f5,0x2a8)
  end
  if p.stage>=2 then -- home, member 780
    init(0x4085,1)
    init(0x407f,1)
    set(0x217)
  end
  if p.stage>=3 then -- member 784
    init(0x4078,1)
    set(0x200)
  end
  if p.stage>=4 then -- lab, member 792
    init(0x4079,1)
    set(0x962,0x1f9,0x1fa,0x1fb)
    if p.townMap then set(0x2a7,0x201,0x202) end
    local progress=p.stage>=5 and 3 or p.townMap and 2 or 1
    if (p.vars[0x4080] or 0)<progress then p.vars[0x4080]=progress end
  end
  if p.stage>=5 then -- Route 1, member 634
    init(0x407c,1)
    set(0x1fc)
    if (p.vars[0x40aa] or 0)<4 then set(0x227,0x27c) end
    if not p.flags[0x21a] then set(0x21b) end
    if (p.vars[0x4082] or 0)<5 then set(0x212) end
    if (p.vars[0x4088] or 0)==0 then set(0x21c) end
  end
  return Opening.restore(p)
end
return Opening
