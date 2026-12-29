-- Set HEARTGOLD_ROM or SOULSILVER_ROM before running.
-- The route helper is reusable by LÖVE drivers via
-- local route = require("tests.gen4.world_test")
local World = require("src.core.game4.World")
local directions = { "up", "down", "left", "right" }

local function key(map, x, z, liftUp)
  local floor = map == 135 and (liftUp or z <= 18) and "/upper" or ""
  return map .. "/" .. x .. "/" .. z .. floor
end

-- Only legal inputs are edges, including directional ledge jumps and warps.
-- A tile under a bridge and the bridge itself are two places, told apart by
-- the height. Violet Gym has none, only its moving floor.
-- found ends the search early at the first place it accepts, within says which
-- maps it may go to.
local function walk(world, start, hasStarter, found, within)
  local function node(s) return key(s.map, s.x, s.z, s.liftUp) .. "@" .. math.floor((s.y or 0) + 0.5) end
  local first = { map = start.map, x = start.x, z = start.z, liftUp = start.liftUp,
    y = start.map ~= 135 and world:height(start.map, start.x, start.z, start.y) or nil }
  local queue = { first }
  local seen = { [node(first)] = first }
  local places = { [key(first.map, first.x, first.z, first.liftUp)] = { first } }
  local reached = { [start.map] = true }
  local cursor = 1
  while cursor <= #queue do
    local s = queue[cursor]
    if found and found(s) then break end
    cursor = cursor + 1
    for _, dir in ipairs(directions) do
      local nextStep = world:step(s.map, s.x, s.z, dir, hasStarter, s.liftUp, {y = s.y})
      if nextStep and not seen[node(nextStep)] and (not within or within(nextStep.map)) then
        reached[nextStep.map] = true
        queue[#queue + 1] = nextStep
        seen[node(nextStep)] = nextStep
        nextStep.prev, nextStep.input = s, dir
        local id = key(nextStep.map, nextStep.x, nextStep.z, nextStep.liftUp)
        places[id] = places[id] or {}
        table.insert(places[id], nextStep)
      end
    end
  end
  return places, reached, queue
end

-- target.y picks a floor. Without it, the closest one will do.
local function route(world, start, target, hasStarter)
  local id = key(target.map, target.x, target.z, target.liftUp)
  -- The search goes outwards, so the first match is the closest one.
  local places = walk(world, start, hasStarter, function(s)
    return key(s.map, s.x, s.z, s.liftUp) == id and (not target.y or math.abs(s.y - target.y) < 1)
  end)
  local node
  for _, place in ipairs(places[id] or {}) do
    if not node and (not target.y or math.abs(place.y - target.y) < 1) then node = place end
  end
  assert(node, "Destination unreachable: " .. id .. (target.y and "@" .. target.y or ""))
  local inputs = {}
  while node.prev do
    table.insert(inputs, 1, node.input)
    node = node.prev
  end
  return inputs
end
if ... == "tests.gen4.world_test" then return route end
local Johto = require("tests.gen4.support.johto")
local S = require("tests.harness").suite(Johto.label .. " field")
local Maps = require("src.core.game4.Maps")
local Regions = require("tests.gen4.support.regions")
local first = Regions.first

-- Two playable cells, a neighboring route and an empty scenery slot.
local fake = World.new({member = function(_, path, id)
  if path == "a/0/4/1" then
    return string.char(4, 1, 1, 1, 1, 88, 33, 0, 60, 0, 0, 0, 0, 0,
      3, 5, 7, 0, 1, 0, 2, 0, 3, 0, 255, 255)
  elseif path == "a/0/6/5" then
    return string.char(0, 8) .. string.rep("\0", 16) .. string.char(3, 0)
      .. "abc" .. string.rep(string.char(id, 4), 1024)
  elseif path == "a/0/3/2" then
    return string.rep("\0", 12)
  end
  error("unexpected archive")
end})
S.eq(fake:cell(60, 31, 0).map, 33, "west cell")
S.eq(fake:cell(33, 32, 0).altitude, 5, "east altitude")
S.eq(fake:tile(60, 63, 31), 0x0402, "permission offset includes sound data")
S.eq(fake:renderCell(60, 64, 0).altitude, 7, "neighbor uses matrix altitude")
S.eq(fake:tile(60, 64, 0), nil, "cached scenery has no playable tile")
S.eq(fake:renderCell(60, 96, 0), nil, "missing land model")
S.eq(fake:renderCell(60, 128, 0), nil, "past right edge")
S.eq(fake:cell(60, -1, 0), nil, "past left edge")
S.eq(fake:canStand(60, 32, 0), true, "valid outdoor save")
S.eq(fake:canStand(33, 32, 0), false, "save must match the outdoor map")
S.eq(fake:canStand(60, 64, 0), false, "cannot resume in scenery")
S.eq(fake:canStand(60, 32.5, 0), false, "cannot resume between tiles")
S.eq(select(2, fake:step(60, 32, 0, "left", false)), "starter", "west gate")

-- Rain is a function of the tick and camera, without any random calls.
local Weather = require("src.core.game4.field.Weather")
local function rain(tick, sx, sy)
  local list = {}
  Weather.rain(tick, sx or 0, sy or 0, function(x, y, dx, dy, size, landed)
    list[#list+1] = {x=x, y=y, dx=dx, dy=dy, size=size, landed=landed}
  end)
  return list
end
do
  local roll = math.random
  math.random = function() error("weather used the gameplay random numbers") end
  local ok, first = pcall(rain, 1000)
  math.random = roll
  S.check(ok, "rain draws without random numbers")
  S.same(first, rain(1000), "the same tick always gives the same rain")
  local air, ground = 0, 0
  for _, d in ipairs(first) do
    if d.landed then ground = ground + 1 else air = air + 1 end
    S.check(d.dy > 0 and d.dx < 0, "drops fall to the lower left")
  end
  S.check(air >= 20 and air <= 64 and ground > 0, "drops and splashes on screen")
  -- Match up a moving camera away from the wrapping edges.
  local moved, same = rain(1000, 3, 2), 0
  S.eq(#moved, #first, "walking does not add or drop rain")
  for i, d in ipairs(first) do
    if math.abs(moved[i].x - d.x + 3) < 1e-6 and math.abs(moved[i].y - d.y + 2) < 1e-6 then same = same + 1 end
  end
  S.check(same > #first * 0.9, "rain stays with the ground as the camera moves")
end
local field = {angle=0xDD62, inv=1/666.922119, near=150, fov=0x5C1}
S.check(Weather.haze(field,0) > Weather.haze(field,40) and Weather.haze(field,0) < 0.2, "light haze in the distance")
S.eq(Weather.haze(field,96), 0, "no haze around the player")

local cart = Johto.open()
if cart then
  local encounters = cart.version == "soulsilver" and "a/1/3/6" or "a/0/3/7"
  local w = World.new(cart, function() return 1 end)
  local bedroom = {map=64, x=6, z=6}
  local mom = {map=63, x=5, z=7}
  local elm = {map=61, x=6, z=6}
  local grass = {map=33, x=665, z=404}
  local guide = {map=67, x=566, z=397}
  local nurse = {map=69, x=8, z=13}
  local function drive(start, target, hasStarter)
    local s = start
    for _, d in ipairs(route(w, start, target, hasStarter)) do
      s = assert(w:step(s.map, s.x, s.z, d, hasStarter, s.liftUp))
    end
    S.eq(key(s.map, s.x, s.z, s.liftUp), key(target.map, target.x, target.z, target.liftUp), "input route")
  end
  drive(bedroom, mom, false)
  drive(mom, elm, false)
  drive(elm, grass, true)
  drive(grass, guide, true)
  drive(guide, nurse, true)
  drive(nurse, bedroom, true)
  local _, before = walk(w, bedroom, false)
  S.check(not before[33], "cannot leave town without a starter")
  local state = {flags={}, taken={}}
  w:setPlayer(state)
  local mr = {map=143, x=9, z=8}
  local apricorn = {map=127, x=5, z=6}
  local elder = {map=156, x=12, z=10}
  local lobby = {map=135, x=15, z=21}
  local falkner = {map=135, x=15, z=5, liftUp=true}
  local violetNurse = {map=158, x=8, z=13}
  local function at(map,id)
    for _,obj in ipairs(w:objects(map)) do if obj.id==id then return obj end end
  end
  S.check(at(34,8) and not at(34,4), "staged battle before egg delivery")
  local joey = w:object(34,4)
  S.eq(joey.trainer,8,"trainer ID from standard script")
  S.eq(joey.range,4,"line of sight")
  state.flags["409"] = false
  S.eq(at(34,4),joey,"cleared flag overrides story default")
  joey.hidden = true
  S.eq(at(34,4),nil,"hide actor for a cutscene")
  joey.movement, joey.x = 17, joey.x+1
  local shot, moved = w:snapshot(34), joey.x
  w:resetObjects(34)
  w:restore(34,shot)
  local again = w:object(34,4)
  S.check(again~=joey and again.x==moved and again.movement==17 and again.hidden,"Continue keeps how an actor stood")
  shot["4"].x, shot["4"].z = 23, 16
  w:restore(34,shot)
  S.check(again.x==23 and again.z==16,"Continue keeps an actor parked off the map")
  local bad = true
  for _, x in ipairs({-1,1.5,65536,0/0,"23",math.huge}) do
    shot["4"].x = x
    w:restore(34,shot)
    if again.x~=23 then bad = false end
  end
  shot["4"] = {x=5,z=5,dir="sideways"}
  w:restore(34,shot)
  S.check(bad and again.x==23,"damaged actor records are ignored")
  w:resetObjects(34)
  S.check(at(34,4)~=joey and at(34,4).script==3007,"restore original event")
  state.flags["409"] = nil
  S.eq(at(34,9).item,18,"item ball")
  state.taken["34:9"]=true
  S.check(w:canStand(34,554,342),"picked up item no longer blocks movement")
  drive(guide, apricorn, true)
  drive(apricorn, mr, true)
  local _, blocked = walk(w, mr, true)
  S.check(not blocked[35], "route blocked by the staged battle")
  state.dex = true
  drive(mr, elm, true)
  state.eggReturned = true
  S.check(not at(34,8) and at(34,4),"trainer ready after egg delivery")
  drive(elm, violetNurse, true)
  drive(violetNurse, lobby, true)
  S.eq(w:step(135,15,21,"up",true),nil,"guide blocks lift before Sprout Tower")
  drive(lobby, elder, true)
  state.towerCleared = true
  S.check(not at(135,4) and at(135,3),"guide moves aside")
  local lift = w:step(135,15,21,"up",true,false)
  S.check(lift.lift and lift.liftUp,"center tile raises platform")
  S.eq(w:step(135,15,19,"up",true,false),nil,"lower level cannot walk onto balcony")
  S.eq(w:step(135,15,19,"up",true,true).z,18,"upper level leads to balcony")
  S.eq(w:step(135,15,21,"down",true,true),nil,"upper level cannot walk into lobby")
  S.eq(w:step(135,15,19,"down",true,true).liftUp,false,"ride back down")
  S.eq(w:canStand(135,15,5,false),false,"save height must match balcony")
  S.eq(w:object(135,1).trainer,50,"gym trainer")
  S.eq(w:object(135,2).trainer,29,"second gym trainer")
  drive(elder, falkner, true)
  drive(falkner, bedroom, true)
  local sudowoodo = tostring(w:object(40,4).flag)
  state.flags[sudowoodo] = false -- standing
  -- Regions opened later bring other ways round, so these stay on the first maps.
  local _, beforeCut = walk(w, bedroom, true, nil, first)
  S.check(beforeCut[117] and not beforeCut[171] and not beforeCut[38] and not beforeCut[76],
    "the trees in Ilex Forest and on Route 36 block the way north")
  S.check(beforeCut[40], "Route 36 up to Sudowoodo from Violet")
  state.flags[sudowoodo] = true
  local _, shortcut = walk(w, bedroom, true, nil, first)
  S.check(shortcut[96] and shortcut[76] and shortcut[38], "Route 36 leads to Goldenrod once Sudowoodo is gone")
  state.flags[sudowoodo] = false
  state.flags["16"] = true -- Cut
  local _, cut = walk(w, bedroom, true, nil, first)
  S.check(cut[76] and cut[39] and not cut[41] and not cut[78], "Sudowoodo still blocks the way to Ecruteak")
  state.flags[sudowoodo] = true
  local _, after, positions = walk(w, bedroom, true, nil, first)
  for id, name in pairs(World.names) do
    if first(id) then S.check(after[id], "can reach " .. name) end
  end
  for _, p in ipairs(positions) do
    assert(w:canStand(p.map, p.x, p.z, p.liftUp), "cannot resume at " .. key(p.map, p.x, p.z))
  end
  -- Route 32 to Route 33 through Union Cave. walk() starts from the
  -- bedroom above, so these also prove the way back.
  local azalea = {map=37, x=448, z=470}
  local center = {map=169, x=8, z=13}
  drive(violetNurse, center, true)
  drive(center, azalea, true)
  drive(azalea, center, true)
  drive(center, bedroom, true)
  S.eq(w:step(73,471,287,"down",true).map,36,"Violet leads to Route 32")
  S.eq(w:step(36,471,288,"up",true).map,73,"Route 32 leads back to Violet")
  -- Outside tile, direction in, landing, direction out, tile outside.
  for _, link in ipairs({
    {36,462,431,"up", 99,27,43, "down","north cave mouth"},
    {37,467,462,"up", 99,27,93, "down","south cave mouth"},
    {36,468,419,"up", 169,8,19, "down","Route 32 Center"},
    {36,455,293,"left", 98,10,7, "right","Route 32 gate"},
    {169,13,17,"right", 170,13,10, "right","Center escalator"},
  }) do
    local map,x,z,dir,inside,ix,iz,out,name=unpack(link)
    local enter=w:step(map,x,z,dir,true)
    S.eq(key(enter.map,enter.x,enter.z),key(inside,ix,iz),"enter "..name)
    S.check(enter.warp and w:canStand(inside,ix,iz),"can stop inside "..name)
    local leave=w:step(inside,ix,iz,out,true)
    S.eq(key(leave.map,leave.x,leave.z),key(map,x,z),"leave "..name)
    S.check(leave.warp,"warp out of "..name)
  end
  -- Azalea to Goldenrod.
  for _, link in ipairs({
    {37,448,470,"left", 74,447,470, "right","Azalea Town"},
    {74,393,462,"left", 100,10,7, "right","Ilex Forest gate, east side"},
    {100,1,7,"left", 117,14,80, "right","Ilex Forest"},
    {74,405,472,"up", 136,7,11, "down","Azalea Gym"},
    {74,410,461,"up", 166,8,19, "down","Azalea Center"},
    {166,13,17,"right", 168,13,10, "right","Azalea Center escalator"},
    {74,419,469,"up", 163,4,9, "down","charcoal kiln"},
    {74,419,458,"up", 165,4,11, "down","Azalea Mart"},
    {74,399,455,"up", 164,4,9, "down","Kurt's house"},
    {136,7,4,"up", 180,9,37, "down","gym floor"},
    {114,11,7,"up", 177,42,27, "down","Slowpoke Well B1F"},
    {171,5,3,"up", 38,372,449, "down","Route 34"},
    {38,368,411,"up", 331,3,12, "down","Day Care"},
    {38,370,384,"up", 76,370,383, "down","Goldenrod City"},
    {76,352,369,"up", 185,8,19, "down","Goldenrod Center"},
    {185,13,17,"right", 219,13,10, "right","Goldenrod Center escalator"},
    {76,342,350,"up", 112,2,14, "down","Radio Tower"},
    {76,366,335,"up", 137,6,25, "down","Goldenrod Gym"},
    {76,370,375,"up", 182,6,11, "down","Bike Shop"},
    {76,371,333,"up", 184,5,9, "down","Flower Shop"},
    {76,358,326,"up", 101,5,12, "down","Route 35 gate"},
    {39,358,316,"down", 101,5,3, "up","Route 35 gate from the north"},
    {39,362,267,"up", 102,25,11, "down","National Park gate"},
    {102,25,3,"up", 96,40,86, "down","National Park, south"},
    {96,74,39,"right", 104,1,7, "left","National Park, east"},
    {40,375,237,"left", 104,10,7, "right","Route 36 from the park"},
    {40,446,246,"right", 149,1,7, "left","Violet's Route 36 gate"},
    {40,390,224,"up", 41,390,223, "down","Route 37"},
    {78,376,150,"up", 7,15,26, "down","Burned Tower"},
    {78,375,174,"up", 85,4,8, "down","Ecruteak house, west"},
    {78,392,154,"up", 83,9,11, "down","Barrier Station"},
    {78,386,184,"up", 84,4,8, "down","Ecruteak house, south"},
    {78,397,174,"up", 86,7,17, "down","Dance Theater"},
    {78,397,184,"up", 81,8,19, "down","Ecruteak Center"},
    {81,13,17,"right", 131,13,10, "right","Ecruteak Center escalator"},
    {78,406,174,"up", 79,4,11, "down","Ecruteak Mart"},
    {78,376,184,"up", 80,16,53, "down","Ecruteak Gym"},
  }) do
    local map,x,z,dir,inside,ix,iz,out,name=unpack(link)
    local enter=w:step(map,x,z,dir,true)
    S.eq(enter and key(enter.map,enter.x,enter.z),key(inside,ix,iz),"enter "..name)
    S.check(w:canStand(inside,ix,iz),"can stop inside "..name)
    local leave=w:step(inside,ix,iz,out,true)
    S.eq(leave and key(leave.map,leave.x,leave.z),key(map,x,z),"leave "..name)
  end
  local down=w:step(74,433,455,"up",true)
  S.eq(down.map..down.dir..down.stairs,"114down62","ladder into Slowpoke Well")
  S.check(w:canStand(114,down.x,down.z),"can stop at the foot of the ladder")
  S.eq(w:step(114,17,5,"up",true).map,74,"climb out of Slowpoke Well")
  local below=w:step(7,22,15,"down",true)
  S.eq(key(below.map,below.x,below.z),"217/23/17","down the Burned Tower's stairs")
  local foot=w:step(217,23,17,"up",true)
  S.check(not foot.warp and key(foot.map,foot.x,foot.z)=="217/23/16","onto the lowest stair")
  local above=w:step(217,23,16,"up",true)
  S.eq(key(above.map,above.x,above.z),"7/22/15","back up the Burned Tower's stairs")
  -- Two records on ordinary forest floor only mark where the gate lets out.
  local forest=w:step(171,5,12,"down",true)
  S.eq(key(forest.map,forest.x,forest.z)..forest.dir,"117/12/18down","arrive in Ilex Forest from the north")
  for x=12,13 do
    S.check(w:canStand(117,x,18),"arrival tiles support standing and saving")
    S.eq(w:step(117,x,18,"up",true).map,171,"back into the gate")
  end
  S.eq(w:step(117,12,18,"right",true).warp,false,"arrival tiles are not warps")
  for _,x in ipairs({372,373}) do
    S.eq(w:step(38,x,449,"down",true).map,171,"south from Route 34 at "..x)
  end
  -- Every warp on the first maps leads somewhere safe or is closed.
  for map in pairs(World.names) do
    w:allObjects(map)
    for i, warp in ipairs(first(map) and w.events[map].warps or {}) do
      local dest, reason=w:warp(map,warp.x,warp.z)
      if World.names[warp.map] then
        S.check(dest and dest.map==warp.map and w:canStand(dest.map,dest.x,dest.z),
          "warp "..map.."#"..(i-1).." to "..warp.map)
      else S.check(not dest and reason=="boundary","closed warp "..map.."#"..(i-1)) end
    end
  end
  S.eq(w:exitDirection(99,27,43),nil,"cave mouths have no exit arrow")
  S.eq(w:step(99,27,42,"down",true).warp,false,"a tap onto a cave mouth stops there")
  for _, edge in ipairs({
    {98,1,7,"left","Ruins of Alph"}, {99,4,25,"left","Union Cave B1F"},
    {102,4,3,"up","Pokéathlon Dome"}, {40,430,252,"down","Route 36's south gate"}, {112,23,5,"right","Radio Tower 2F"},
    {76,365,369,"up","Department Store"},
    {76,348,350,"up","Magnet Train"},
    {76,351,361,"up","Game Corner"},
    {76,347,335,"up","Underground, north"},
    {76,347,375,"up","Underground, south"}, {76,341,367,"up","Bill's house"},
    {76,373,363,"up","friendship house"}, {76,376,336,"up","northeast house"},
    {76,352,335,"up","Name Rater"}, {76,316,349,"up","Global Terminal"},
    {78,359,166,"left","Route 38 gate"}, {78,414,175,"right","Route 42 gate"},
    {83,15,3,"right","Bell Tower path"}, {81,7,3,"up","Union Room"},
    {134,5,3,"up","Route 46"},
  }) do
    local map,x,z,dir,name=unpack(edge)
    S.check(w:canStand(map,x,z),"can stop before "..name)
    local dest,reason=w:step(map,x,z,dir,true)
    local there=Regions.beyond(w,map,x,z,dir)
    S.check(Maps.all[there] and not first(there),name.." is map "..tostring(there))
    if Maps[there] then S.eq(dest and dest.map,there,name.." is open")
    else S.check(dest==nil and reason=="boundary",name.." is closed") end
  end
  for id, row in pairs(Maps.all) do
    S.eq(World.names[id],Maps[id] and row.name,"open or closed "..id)
    if not Maps[id] then
      S.eq(#w:allObjects(id),0,"no actors on closed map "..id)
      S.eq(w:weather(id),0,"no weather on closed map "..id)
    end
  end
  S.eq(w:step(36,464,374,"left",true).x,463,"pier supports walking")
  S.eq(w:step(36,467,374,"right",true),nil,"no walking off the pier")
  S.eq(w:step(36,462,434,"up",true),nil,"ledge blocks the way up")
  S.eq(w:camera(99),0,"cave uses the field camera")
  local balls={[36]={[12]=79,[13]=3,[16]=336,[17]=253},[99]={[5]=57,[6]=3,[7]=17,[8]=21},
    [177]={[8]=26},[117]={[6]=28,[7]=57,[8]=18,[9]=38},[38]={[8]=92,[14]=390},[33]={[8]=17}}
  for map,set in pairs(balls) do
    for id,item in pairs(set) do S.eq(w:object(map,id).item,item,"item ball "..map..":"..id) end
  end
  S.eq(w:object(37,0).trainer,61,"Route 33 trainer")
  local twin,other=w:object(180,3),w:object(180,2)
  S.check(twin.trainer==10 and not twin.partner and other.trainer==10 and other.partner,
    "the gym twins share one trainer")
  S.check(not w:object(37,0).partner,"single trainers have no partner")
  S.eq(w:object(180,0).item,nil,"trainers are not item balls")
  S.eq(at(74,9),nil,"the rival waits out of sight")
  w:object(74,9).x=395
  S.check(at(74,9),"the rival appears once a script moves them")
  w:resetObjects(74)
  S.eq(w:camera(180),5,"Azalea Gym camera")
  S.eq(w:camera(135),1,"Violet Gym camera")
  S.eq(w:camera(117),0,"forest uses the field camera")
  S.eq(w:camera(137),2,"Goldenrod Gym camera")
  S.eq(w:camera(86),15,"Dance Theater camera")
  S.eq(w:camera(136),4,"rooms use the flat camera")
  -- A tile of grass on each new route, and very tall grass where there is any.
  local wild, tall = {}, {}
  for z=0,543 do for x=300,500 do
    for _,map in ipairs({39,40,96}) do
      local cell=(map~=96 or x<396 and z<96) and w:cell(map,map==96 and x-300 or x,z)
      if cell and cell.map==map then
        local tx=map==96 and x-300 or x
        local kind=w:tile(map,tx,z)%256
        if kind==2 and not wild[map] then wild[map]={tx,z} end
        if kind==3 then tall[map]=tall[map] or {n=0,x=tx,z=z};tall[map].n=tall[map].n+1 end
      end
    end
  end end
  S.eq(tall[96].n,387,"very tall grass in the National Park")
  S.eq(tall[40].n,114,"very tall grass on Route 36")
  S.eq(w:encounter(96,tall[96].x,tall[96].z,12),w:encounter(96,wild[96] and wild[96][1] or tall[96].x,wild[96] and wild[96][2] or tall[96].z,12),
    "very tall grass has the park's Pokémon")
  for _, spot in ipairs({{36,474,293,8},{99,10,48,14},{37,460,473,17},{177,33,3,18},{117,16,70,20},{39,0,0,22},{96,0,0,23},{40,0,0,25}}) do
    local map,x,z,bank=unpack(spot)
    if x==0 then x,z=wild[map][1],wild[map][2] end
    local data=cart:member(encounters,bank)
    local species,level=w:encounter(map,x,z,12)
    S.eq(species,data:byte(45)+256*data:byte(46),"day species on map "..map)
    S.eq(level,data:byte(9),"wild level on map "..map)
  end
  -- map_headers.h areaIcon and mapsec, with the names in message bank 279.
  local Hud=require("src.core.game4.Hud")
  local dialogue=require("src.core.game4.Dialogue").new(cart)
  local banners={[60]={126,2},[67]={127,1},[73]={128,1},[33]={177,3},[34]={178,3},
    [35]={179,3},[36]={180,3},[37]={181,3},[99]={210,4},[74]={129,2},[114]={211,4},
    [117]={214,5},[38]={182,3},[76]={131,1},[39]={183,3},[40]={184,3},[96]={207,7},
    [41]={185,3},[78]={133,1},[7]={206,4},[217]={206,4}}
  for map, banner in pairs(banners) do
    -- Both floors of the Burned Tower share one name.
    S.eq(World.names[map]:lower():gsub(" b?1f$",""),dialogue:message(279,banner[1]):lower(),"arrival name on map "..map)
    S.eq(Hud.bannerId(map),(banner[2]-1)*2,"arrival banner on map "..map)
  end
  for map in pairs(World.names) do if first(map) then
    if w:camera(map)==4 or map==80 or map==86 or map==135 or map==137 or map==180 then
      S.eq(Hud.bannerId(map),nil,"no banner inside map "..map)
    else S.check(Hud.bannerId(map),"banner on map "..map) end
    S.eq(w:weather(map),map==37 and 1 or 0,"weather on map "..map)
  end end
  local area=require("src.core.game4.Scene").area({areas={},cart=cart},87)
  S.eq(next(area.props.textures),nil,"cave has no building textures")
  S.check(next(area.terrain.textures),"cave has terrain textures")
  S.eq(w:canStand(64, 0, 0), false, "wall")
  S.eq(w:canStand(60, 701, 400), false, "water")
  S.eq(w:canStand(61, 6, 5), false, "occupied tile")
  S.check(w:canStand(64,3,4) and w:canStand(63,3,3),"stairs support standing and saving")
  for _,door in ipairs({{695,396,63,3,10},{684,393,61,4,14}}) do
    local x,z,map,mx,mz=unpack(door)
    local mat=w:step(60,x,z+1,"up")
    S.check(mat.map==map and mat.x==mx and mat.z==mz and mat.dir=="up","arrive on interior mat")
    local back=w:step(map,mx,mz,"up")
    S.check(back and back.z==mz-1 and not back.warp,"step away from mat")
    local tap=w:step(map,mx,mz-1,"down")
    S.check(tap and not tap.warp and tap.z==mz and w:exitDirection(map,mx,mz)=="down","tap down stops on arrow")
    local out=w:step(map,mx,mz,"down")
    S.check(out.warp and out.map==60 and out.x==x and out.z==z+1,"second tap goes outdoors")
  end
  for _,pair in ipairs({{64,4,63,3},{63,3,64,4},{384,4,66,3},{66,3,384,4}}) do
    local map,z,other,landing=unpack(pair)
    local on=w:step(map,3,z+1,"up")
    S.check(on and not on.warp and on.x==3 and on.z==z,"walk onto west stair from below")
    S.check(not w:step(map,4,z,"left").warp,"step onto stair from the side")
    S.check(not w:step(map,3,z,"down").warp,"walk away without changing floors")
    local exit=w:step(map,3,z,"left")
    S.check(exit.stairs==95 and exit.map==other and exit.x==3 and exit.z==landing and exit.dir=="right",
      "west input on stair emerges facing east on the paired landing")
  end
  S.eq(w:step(110,10,15,"up",true).z,13,"climb up the tower, step north")
  S.eq(w:step(110,10,14,"down",true).z,13,"climb from behind")
  S.eq(w:step(155,11,13,"down",true).z,16,"climb down and step south")
  S.eq(w:step(69,13,17,"right",true).stairs,106,"Center escalator")
  S.eq(w:canStand(134, 5, 2), false, "unsupported warp")
  for _, data in ipairs({
    {37, 447, 470, 74, 34, 4},  -- Azalea Town west of Route 33
    {36, 448, 293, 36, 25, 3}, -- Route 32 itself
    {60, 704, 397, 31, 11, 2},  -- Route 27 east of New Bark
    {33, 638, 383, 48, 114, 9}, -- Route 46 north of Route 29
    {60, 692, 416, 0, 208, 0},  -- trees
    {60, 704, 416, 0, 209, 0},  -- water
  }) do
    local map, x, z, id, model, area = unpack(data)
    local cell = assert(w:renderCell(map, x, z))
    S.eq(key(cell.map, cell.model, cell.area), key(id, model, area), "scenery map/model/area")
    S.eq(w:cell(map, x, z) ~= nil, Maps[id] ~= nil, "rendering does not open a route")
  end
  S.check(w:headbuttTree(60, 692, 416) and not w:headbuttTree(60, 704, 416), "the filler forest can be headbutted, the sea can't")
  S.check(not w:headbuttTree(60, 693, 398) and not w:headbuttTree(60, -1, 0) and not w:headbuttTree(9999, 1, 1), "no tree there")
  -- Every tree in the ROM's tables for the open maps stands on such a tile.
  local trees, bare = 0, {}
  for id in pairs(Maps) do
    local data = type(id) == "number" and cart:member("a/2/5/2", id)
    if data and #data >= 76 then
      local r = require("src.import.gen5.Binary").reader(data)
      for at = 76, #data-4, 4 do
        local x, z = r.u16(at), r.u16(at+2)
        if x < 0x8000 then
          trees = trees+1
          if not w:headbuttTree(id, x, z) then bare[id] = (bare[id] or 0)+1 end
        end
      end
    end
  end
  -- Route 35's table also names two tiles of plain grass, 378 and 379,266,
  -- and that of map 21 four.
  S.check(trees > 600, "tree tables of the open maps ("..trees.." tiles)")
  S.same(bare, {[39]=2, [21]=Maps[21] and 4}, "tree tables match the map")
  S.eq(w:step(67, 550, 384, "up", true).map, 34, "Route 30 across a matrix edge")
  S.eq(w:step(61, 6, 6, "up", false), nil, "Elm blocks movement")
  S.eq(w:step(67, 566, 397, "up", true), nil, "Guide Gent blocks movement")
  S.eq(w:step(60, 700, 400, "right", true), nil, "no walking on water")
  S.eq(w:step(33, 650, 400, "right", true).x, 652, "ledge jump")
  S.eq(w:step(33, 652, 400, "left", true), nil, "cannot climb up ledge")
  S.eq(w:warp(64, 3, 4).map, 63, "bedroom stairs")
  S.eq(w:warp(384, 3, 4).map, 66, "shared matrix uses correct events")
  S.eq(w:encounter(33, 665, 404, 4), 16, "morning grass slot")
  S.eq(w:encounter(33, 665, 404, 19), 16, "evening grass slot")
  S.eq(w:encounter(33, 665, 404, 20), 163, "night grass slot")
  S.eq(w:encounter(34,548,296,12),16,"Route 30 grass")
  S.eq(w:encounter(35,520,275,23),cart.version=="soulsilver" and 163 or 167,"Route 31 at night")
  S.eq(w:encounter(155,5,8,12),19,"tower floor during the day")
  S.eq(w:encounter(156,11,8,23),92,"tower floor at night")
  S.eq(w:encounter(33, 650, 400, 12), nil, "no encounter off grass")
  -- How the step was made reaches the roll, on grass and on cave floor.
  local strong={ability=0,level=100}
  S.eq(w:encounter(99,10,48,12,{lead=strong,repel=100}),nil,"Repel holds in Union Cave")
  S.check(w:encounter(99,10,48,12,{lead=strong,repel=1}),"weak Repel lets a stronger one through")
  w.random = function() return 21 end
  S.eq(w:encounter(36,474,293,12),nil,"a walking step misses on 21")
  S.eq(w:encounter(36,474,293,12,{running=true}) ~= nil,cart:member(encounters,8):byte(1)>=21,
    "running raises the first roll")
  w.random = function() return 100 end
  S.eq(w:encounter(33, 665, 404, 12), nil, "unsuccessful roll")
end
S.finish()
