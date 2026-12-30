-- The Musical hosts its touch apps in anonymous game processes.
-- The native sub value identifies the overlay loaded by each app.
local M={}

-- Use the curtain sides and dress-up instructions from the top LCD.
-- Leave the entire carousel and changing room reachable, even when
-- loose Props land against an edge. A drag keeps this transform.
local fitting={base=2,
  {screen=1,y=150,h=36,action="none"},
  {screen=1,w=24,h=144,dy=36,dh=156,action="none"},
  {screen=1,x=232,w=24,h=144,dx=232,dy=36,dh=156,action="none"},
  {screen=2,dx=24,dy=36,dw=208,dh=156},
}

-- Keep the camera and both dancers' feet visible. The two bottom
-- corners show the real Appeal buttons, including dimmed states and
-- the audience revealed after a Prop has been used.
local stage={base=1,
  {screen=2,y=128,w=64,h=64,dy=160,dw=32,dh=32},
  {screen=2,x=192,y=128,w=64,h=64,dx=224,dy=160,dw=32,dh=32},
}

-- Photo selection uses the full-width two-line question and Yes/No
-- in the right column. Tap the picture to see it at full resolution.
local display={base=2,
  {screen=1,dw=192,dh=144,action="other"},
  {screen=2,x=192,y=48,w=64,h=144,dx=192},
  {screen=2,h=48,dy=144,action="none"},
}
local album={base=1,
  {screen=2,x=224,y=168,w=32,h=24,dx=224},
}

-- PC Records uses the touch LCD for both teams and the whole footer.
-- In detail mode the upper LCD supplies the member's name, trainer and
-- moves. Fit the rotating team beside that text, preserving its hit map.
local member={base=1,
  {screen=2,h=16,action="none"},
  {screen=1,y=40,h=152,dy=16,action="none"},
  {screen=2,y=8,h=160,dx=144,dy=40,dw=96,dh=60},
  {screen=2,y=168,h=24,dy=168},
}

-- A two-player Audio Only call puts both names and the speaker marker
-- below the two portraits. Keep them at native scale above the waveform.
-- Leave the entire touch panel live, including both level controls.
local callers={base=2,
  {screen=1,x=20,y=176,w=88,h=16,dx=40},
  {screen=1,x=148,y=176,w=88,h=16,dx=128},
  {screen=2,hidden=true},
}

function M.layout(game,f,view)
  if f.overlay==172 then
    -- Check both AUDIO labels and the talk pad. The light message
    -- box at the top takes precedence during a hang-up or error.
    local r,g,b=view:pixel(2,128,110)
    if r<90 and g>100 and b>210 and view:pixel(2,128,8)<100
        and view:pixel(1,28,81)>180 and view:pixel(1,156,81)>180 then
      return callers
    end
    return 2
  end
  if f.overlay==171 then
    -- Only the detail panel draws the white NAME label.
    local r,g,b=view:pixel(1,32,82)
    if r>200 and g>200 and b>200 then return member end
    return 2
  end
  -- The Lab puts messages and touch choices on the lower LCD. The
  -- standalone Relocator runs in the root process and uses the upper
  -- LCD instead. Keep the Download Play diagram available through F7.
  if f.overlay==107 then return 2 end
  if f.root==107 then return 1 end
  if f.overlay==112 then return album end
  if f.overlay~=-1 or f.root~=-1 then return end
  if f.sub==133 then return fitting end
  if f.sub~=112 then return end
  if f.bgm==0 and view:pixel(2,8,5)>215 and view:pixel(2,241,40)>215 then
    return display
  end
  return stage
end

return M
