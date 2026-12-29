-- Real GPU palette checks. Use an isolated, imported US HeartGold profile.
-- Lock the clock instead of requiring a particular local time for the test.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  game.title=nil
  game:newGame(0,"Ethan")
  local scene,g=game.scene,love.graphics
  game.player.map=60
  game:place()
  local at,hour=scene.lighting.at
  function scene.lighting:at(kind) return at(self,kind,hour*3600) end
  local function render(h,t)
    hour=h
    g.push("all")
    g.origin()
    g.setCanvas({game.canvas,depth=true})
    g.clear(0,0,0,1,0,1)
    g.setColor(1,1,1,1)
    scene:draw(60,691,392,{{sprite=0,x=691,z=392,dir="down"}},t)
    g.pop()
    local image=game.canvas:newImageData()
    local counts={}
    for y=0,383 do
      for x=0,511 do
        local r,green,b=image:getPixel(x,y)
        local key=math.floor(r*255+0.5)*65536+math.floor(green*255+0.5)*256+math.floor(b*255+0.5)
        counts[key]=(counts[key] or 0)+1
      end
    end
    local pixels=image:getString()
    image:release()
    return counts,pixels
  end
  local function color(counts,rgb,min)
    assert((counts[rgb] or 0)>=min,("Missing field color #%06x"):format(rgb))
  end
  local noon,first=render(12,2)
  -- Both slopes use the same roof texture. The light hitting the two
  -- surface normals produces different shades of teal and blue.
  -- Compare the five high bits of each channel against the US cartridge
  -- at noon. Road, grass, canopy, then the two roof materials.
  color(noon,0xe8d090,20000)
  color(noon,0x70d8a8,15000)
  color(noon,0x78a028,6000)
  color(noon,0x68c8b0,1500)
  color(noon,0x70d0a8,1500)
  color(noon,0x58b8d0,1500)
  color(noon,0x50a8b0,1500)
  if scene.edges then
    if scene.targets[1]:getFormat()=="rgba16f" then color(noon,0x489070,3000) end
  end
  local _,nextPose=render(12,3)
  assert(first~=nextPose,"turbine blades did not move")
  local dusk=render(17,2)
  local night=render(21,2)
  color(dusk,0xd0a858,20000)
  color(night,0x888080,20000)
  assert(not night[0xe8d090],"daylight left on night terrain")
  local _,again=render(12,2)
  assert(first==again,"time changes left stale materials in a cached map")
  -- Single pixels of the US cartridge at noon, in five bits: a shape that takes
  -- the color of its material, colors on vertices, light on a sign, the marked
  -- border of the picture and the height of a room.
  local function pixels(map,x,z,list)
    hour=12
    game.player.map,game.player.x,game.player.z=map,x,z
    game:place()
    g.push("all") g.origin()
    g.setCanvas({game.canvas,depth=true})
    g.clear(0,0,0,1,0,1)
    scene:draw(map,x,z,{},2)
    g.pop()
    local image=game.canvas:newImageData()
    for _,p in ipairs(list) do
      local r,green,b=image:getPixel(p[1]*2,p[2]*2)
      local got=("%d %d %d"):format(math.floor(r*255/8+0.02),math.floor(green*255/8+0.02),math.floor(b*255/8+0.02))
      assert(got==p[3],("map %d at %d,%d: %s, not %s"):format(map,p[1],p[2],got,p[3]))
    end
    image:release()
  end
  if scene.edges then
    pixels(110,15,25,{{100,40,"17 12 9"},{100,47,"18 13 10"},{100,50,"18 13 10"}})
    pixels(135,15,26,{{23,75,"10 10 11"}})
    pixels(68,4,9,{{108,50,"12 16 25"},{110,50,"12 16 25"}})
    pixels(63,6,8,{{135,80,"17 20 23"},{150,68,"15 18 22"},{150,69,"9 11 12"},{150,70,"27 23 12"}})
    pixels(37,467,464,{{102,80,"17 21 17"}})
  end
  print("HeartGold lighting: single pixels, terrain, roof normals, outlines, turbine, dusk and night passed")
end
