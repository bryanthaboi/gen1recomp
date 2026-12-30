-- Real GPU regression test. Run in an isolated, imported HeartGold profile
-- via POKEPORT_DRIVER=tests/drivers/heartgold_depth.lua love . --game=heartgold
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local Scene=require("src.core.game4.Scene")
  local g=love.graphics
  local canvas=g.newCanvas(512,384,{dpiscale=1})
  local cell={cx=0,cz=0,map=1}
  local world={player={},npcs={}}
  function world:camera() return self.preset end
  function world:objects() return self.npcs end
  function world:weather() return 0 end
  function world:tile() end
  function world.renderCell(_,_,x,z) if x==0 and z==0 then return cell end end
  local scene=Scene.new(game.cart,world)
  local land={parts={},props={}}
  function scene.height() return 0 end
  function scene.land() return land end
  local function wall(z,opacity)
    local function vertex(x,y) return {x,y,z,0,0,0,1,0,1} end
    return {{alpha=opacity or 1,mesh=g.newMesh({
      {"VertexPosition","float",3},{"VertexTexCoord","float",2},{"VertexColor","byte",4},
    },{vertex(-60,-32),vertex(60,-32),vertex(60,90),vertex(-60,90)},"fan","static")}}
  end
  local far,rear,front,glass=wall(-20),wall(-8),wall(10),wall(10,0.5)
  local function draw(actor,npc,parts)
    world.npcs=npc and {actor} or {}
    land.parts=parts or {}
    g.push("all")
    g.origin()
    g.setCanvas({canvas,depth=true})
    g.clear(0,0,0,0,0,1)
    scene:draw(1,15.5,15.5,npc and {} or {actor},0)
    g.pop()
    return canvas:newImageData(1,1,196,60,120,240)
  end
  local total=0
  local function check(preset,id,dir,actorX,actorZ,step,jump)
    local npc=id==365
    local actor={x=actorX,z=actorZ,y=0,sprite=id,dir=dir,frame=step,jump=jump}
    local plain=draw(actor,npc,far)
    actor.y=nil -- enable the shadow under the same sprite
    local behind=draw(actor,npc,rear)
    local covered=draw(actor,npc,front)
    local tinted=draw(actor,npc,glass)
    local visible,missing,leaks,opaque=0,0,0,0
    for y=0,239 do
      for x=0,119 do
        local r,green,b,a=plain:getPixel(x,y)
        if a>0.99 and not (r==0 and green==1 and b==0) then
          visible=visible+1
          local r1,g1,b1=behind:getPixel(x,y)
          if r~=r1 or green~=g1 or b~=b1 then missing=missing+1 end
          local r2,g2,b2=covered:getPixel(x,y)
          if r2~=0 or g2~=1 or b2~=0 then leaks=leaks+1 end
          local _,g3,_,a3=tinted:getPixel(x,y)
          if a3<0.99 or math.abs(g3-(1+green)/2)>0.01 then opaque=opaque+1 end
        end
      end
    end
    print("camera, sprite, pixels, missing, leaks, blend errors",preset,id,visible,missing,leaks,opaque)
    assert(visible>100 and missing+leaks+opaque==0,"invalid actor depth")
    total=total+visible
    plain:release();behind:release();covered:release();tinted:release()
  end
  for _,preset in ipairs({4,0,1}) do
    world.preset=preset
    for _,id in ipairs({0,97,365,581}) do
      check(preset,id,"down",15.5,15.5,0)
      check(preset,id,"left",15.0625,15.625,1)
      check(preset,id,"right",16,15.125,2,8)
      check(preset,id,"up",15.5,15.5,2)
    end
  end
  canvas:release()
  print("HeartGold depth checks passed",total)
end
