-- Use the checkpoint after Brycen in front of Icirrus Gym or the
-- later checkpoint in front of the Pokémon Center, before Route 8.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
assert(free() and f.zone==113)
local function aim(sx,sy,zone,x,z,h)
  Walk.tap(host,sx,sy)
  for _=1,840 do
    T()
    if not host.route then break end
  end
  assert(not host.route)
  F(34)
  status()
  assert(free() and f.zone==zone and f.x==x and f.z==z and f.height==h)
end
if f.x==171 then
  obj(7,false)
  F(80)
  assert(free() and f.zone==205 and f.x==175 and f.z==159)
  -- The only steps between the cliff and the lower path are in town.
  aim(184,90,205,179,156,48)
  aim(28,114,205,175,159,96)
  go(179,141)
  F(45)
  assert(has(c.BLACK_EVENT) and f.zone==205 and f.z==146,"missed story event")
  S("bianca")
  print("Dragonspiral cross-zone taps passed")
else
  assert(f.x==184 and f.z==197)
  go(186,197)
  P("X")
  F(62)
  tap(58,141)
  F(80)
  T(0,c.BLACK_DETAILS)
  assert(core:inspect():find("Would you like to save",1,true))
  tap(216,60)
  local writing=false
  for _=1,680 do
    T()
    if has(c.BLACK_WRITING) then writing=true elseif writing then break end
  end
  assert(writing and not has(c.BLACK_WRITING))
  F(76)
  T(0,c.BLACK_DETAILS)
  assert(core:inspect():find("saved the game",1,true))
  S("menu-save")
  M(540,"B",14,free)
  F(18)
  local function reload(x,dir)
    T(0,c.BLACK_LOAD)
    assert(f.save_status==3)
    F(380)
    assert(free() and f.x==x and f.z==197 and f.direction==dir)
  end
  go(184,197)
  reload(186,3)
  go(184,197)
  save() -- same request as F1
  go(186,197)
  reload(184,2)
  obj(8,false)
  F(90)
  assert(f.zone==345 and f.x==209 and f.z==191)
  aim(128,114,113,209,192,0)
  aim(128,51,345,209,188,0)
  aim(128,167,113,209,192,0)
  aim(128,136,113,209,196,48)
  aim(128,52,345,209,189,0)
  S("route8")
  print("Menu and F1 reloads, Route 8 bridge and boundary passed")
end
