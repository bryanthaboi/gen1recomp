-- Two field copies with the C-Gear obtained and turned off.
local link={}
function link.both(fn)
  for i=1,2 do fn(i);swap() end
end
function link.press(n,k)
  for _=1,n do link.both(function() P(k or "A",4,8) end) end
end
function link.touch(x,y,delay)
  link.both(function() tap(x,y) end)
  F(delay)
end
function link.start()
  assert(peer and os.getenv("BLACK_CONTINUE")=="1")
  F(365)
  assert(free() and bit.band(peer.frame.flags,c.BLACK_FREE)~=0)
  link.touch(224,166,135)
  link.touch(197,58,344)
  link.press(3)
  link.touch(129,45,847)
end
function link.activity(x,y)
  link.touch(62,64,140)
  link.touch(x,y,182)
  link.both(function(i)
    if os.getenv("BLACK_TRACE_TRANSITIONS")=="1" then S("ir-offer-"..i) else T() end
    if i==2 then F(tonumber(os.getenv("BLACK_IR_DELAY")) or 0) end
    tap(194,76)
  end)
end
function link.depart()
  for _=1,120 do
    if free() and bit.band(peer.frame.flags,c.BLACK_FREE)~=0 then break end
    F(24)
  end
  F(30)
  radio()
  link.both(function(i)
    S("field-"..i)
    assert(free() and f.zone>0 and not has(c.BLACK_BATTLE),"still in activity")
    assert(f.radio_dropped==0,"dropped local packets")
    save()
  end)
end
return link
