-- The trains at Gear Station's platforms, field effect 11 in overlay 21.
local Nitro=require("src.core.game4.Nitro")
local Joints=require("src.core.game4.title.Joints")
local SubwayTrain={}

-- Overlay 21 +0x43dc4 numbers the platforms, +0x52e88 turns that number
-- into a train and +0x539cc into its model in a/0/7/5. +0x42dee gives
-- the Anville Town platform the eighth model.
local models={[67]=85,[68]=86,[69]=87,[70]=88,[71]=89,[72]=90,[73]=91,[74]=92}
-- Overlay 21 +0x52e70 parks every train at 720,-32,182. +0x539c4 lists
-- the four clips and member 882 +0x2509 plays the last one.
local x,level,z=720/16-0.5,-32,182/16-0.5
local departure=127

function SubwayTrain.model(p)
  return models[tonumber(p.map:match("^zone:(%d+)$"))]
end

-- Overlay 21 +0x48428 advances one frame per tick and stops on the last.
function SubwayTrain.frame(field,p,time)
  local t=field.subwayTrain
  return t and t.start and t.map==p.map and math.max(0,math.floor((time-t.start)*30+1e-6)) or 0
end

function SubwayTrain.depart(g)
  g.field.subwayTrain={map=g.player.map,start=g.time}
end

-- Passengers stay out of sight until the train has stopped.
function SubwayTrain.arrive(g)
  g.field.subwayTrain={map=g.player.map}
end

function SubwayTrain.waiting(g)
  local t=g.field.subwayTrain
  return t and not t.start and t.map==g.player.map
end

function SubwayTrain.aboard(field,p)
  local t=field.subwayTrain
  return t and t.map==p.map
end

function SubwayTrain.park(g)
  g.field.subwayTrain=nil
end

function SubwayTrain.draw(scene,p,time,meshes,animate,draw)
  local id=SubwayTrain.model(p)
  local cache=scene.trainMeshes
  if not cache or cache.id~=id then
    local body=scene.cart:member("a/0/7/5",id)
    cache={id=id,parts=meshes(body,Nitro.textures(body),nil,Joints.new(scene.cart:member("a/0/7/5",departure)))}
    scene.trainMeshes=cache
  end
  animate(cache.parts,SubwayTrain.frame(scene.field,p,time),cache.parts.anim)
  draw(cache.parts,x,level,z)
end

return SubwayTrain
