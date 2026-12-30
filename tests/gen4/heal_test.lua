-- luajit tests/gen4/heal_test.lua
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/heal_test.lua
local T = require("tests.harness").suite("HeartGold healing machine")
local Heal = require("src.core.game4.field.Heal")

local log, playing = {}, true
local game = {world={},effect=function(_,id) log[#log+1]=id end,audio={
  fanfare=function(_,id) log[#log+1]="jingle"..id end,
  fanfarePlaying=function() return playing end}}
local tick = 1/30
local heal = Heal.new(game,3)
T.check(game.world.heal==heal and heal.balls==1,"the first ball is there at once")
for _=1,13 do heal:update(tick) end
T.eq(heal.balls,1,"a pause between balls")
heal:update(tick)
T.eq(heal.balls,2,"the second ball")
for _=1,14 do heal:update(tick) end
T.check(heal.balls==3 and not heal.flash,"nothing flashes until all are placed")
for _=1,14 do heal:update(tick) end
T.eq(table.concat(log," "),"1533 1533 1533 jingle1183","one sound for each ball, then the music")
T.check(heal.balls==3 and heal:frame(68)==0,"the clip starts with the music")
for _=1,100 do T.check(not heal:update(tick),"wait for the music") end
T.eq(heal:frame(68),67,"the clip plays once")
playing = false
T.check(heal:update(tick) and not game.world.heal,"the balls go away")
-- Without sound the pictures still take their time.
local silent, ticks = {world={},effect=function() end}, 0
heal = Heal.new(silent,9)
T.eq(heal.count,6,"room for six")
repeat ticks=ticks+1 until heal:update(tick) or ticks>999
T.eq(ticks,6*14+73,"length without sound")

local rom = os.getenv("HEARTGOLD_ROM")
if rom and rom ~= "" then
  local f = assert(io.open(rom,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local original = love
  local function noop() end
  local sent, drawn = {}, {}
  local function resource()
    return {setPixel=noop,setFilter=noop,setWrap=noop,release=noop,
      send=function(_,name,v) sent[name]=v end,
      setTexture=function(self,t) self.texture=t end,getTexture=function(self) return self.texture end,
      setVertices=noop}
  end
  love = {graphics=setmetatable({newImage=resource,newQuad=resource,newShader=resource,
      newMesh=function() local m=resource(); m.mesh=true; return m end,
      getColor=function() return 1,1,1,1 end,
      draw=function(v) if v.mesh then drawn[#drawn+1]={mesh=v,offset=sent.offset} end end},
      {__index=function(_,k)
        if k=="newCanvas" or k=="getSystemLimits" or k=="getSupported" or k=="getCanvasFormats" then return nil end
        return noop
      end}),
    image={newImageData=resource}}
  local Scene = require("src.core.game4.Scene")
  local w = require("src.core.game4.World").new(cart)
  w:setPlayer({map=69,sprite=0,flags={},vars={},trainers={},fieldVersion=2})
  local scene = Scene.new(cart,w)
  local g = {world=w,effect=noop}
  for _, map in ipairs({69,81,158,166,169,185}) do
    local area = scene:area(w:renderCell(map,8,13).area)
    local function look()
      drawn = {}
      scene:draw(map,8,13,{{x=8,z=13,dir="up",sprite=0,frame=0}},0)
      local at, seen = {}, {}
      for _, d in ipairs(drawn) do
        for _, part in ipairs(area.models[107] or {}) do
          -- Soft texels draw the same mesh again.
          local key=table.concat(d.offset,",")
          if part.mesh==d.mesh and not seen[key] then seen[key]=true; at[#at+1]=d.offset end
        end
      end
      return at
    end
    local function monitor() return area.models[37][1].mesh.texture end
    T.eq(#look(),0,map..": an empty machine")
    local rest = monitor()
    local run = Heal.new(g,6)
    T.eq(#look(),1,map..": one ball")
    run:update(6*14*tick)
    local at = look()
    T.eq(#at,6,map..": six balls")
    T.check(at[2][1]-at[1][1]==9 and at[1][2]==at[6][2] and at[5][3]-at[1][3]==9,map..": three rows of two")
    local plain, pictures, screens = area.models[107][1].mesh.texture, {}, {}
    for _=1,20 do
      run:update(tick)
      look()
      pictures[area.models[107][1].mesh.texture], screens[monitor()] = true, true
    end
    local function count(t) local n=0; for _ in pairs(t) do n=n+1 end return n end
    T.check(count(pictures)==4 and pictures[plain],map..": the balls flash")
    T.eq(count(screens),3,map..": the monitor lights up")
    -- Leaving in the middle must not leave the monitor lit.
    w.heal = nil
    T.check(#look()==0 and monitor()==rest,map..": back to rest")
  end
  love = original
end
T.finish()
