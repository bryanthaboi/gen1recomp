-- Continue the earned third-badge run using the same keyboard and clock.
return function(g,input)
  local walk,check,save=input.walk,input.check,input.save
  local function step(dir)
    local p=g.player
    local x,y,rail=p.x,p.y,p.rail
    input.press(dir)
    local from=g.motion and g.motion.from
    assert(from and from.x==x and from.y==y and from.rail==rail,"missing plaza step origin")
    input.wait()
    assert(p.x~=x or p.y~=y or p.rail~=rail,"stalled in plaza")
  end
  assert(g.player.map=="zone:31" and g.player.badges[3] and g.player.vars[0x40af]==5)
  walk(9,16)
  check("North plaza")
  assert(g.player.map=="zone:30" and g.player.rail==1 and g.player.x==4 and g.player.y==1)
  save()
  assert(g.player.rail==1)

  -- Stay on the path through the transition tile. Step off and back to
  -- confirm both coordinate systems survive a save at the same crossing.
  for _=1,64 do
    if not g.player.rail then break end
    step("up")
  end
  check("Plaza grid")
  assert(g.player.rail==nil and g.player.x==3 and g.player.y==18)
  save()
  assert(g.player.rail==nil)
  step("down")
  assert(g.player.rail==nil and g.player.x==3 and g.player.y==19)
  step("down")
  assert(g.player.rail==0 and g.player.x==0 and g.player.y==1)
  save()
  assert(g.player.rail==0)
  for _=1,4 do
    if not g.player.rail then break end
    step("up")
  end
  assert(g.player.rail==nil)
  walk(3,8)
  walk(16,8)
  walk(16,1)
  check("Plaza exit")
  save()
end
