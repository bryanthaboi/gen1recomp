-- The two mine rooms share the same platform models, switch textures
-- and shaft doors. Check all resources before entering either room.
local Nitro=require("src.core.game4.Nitro")
local Model=require("src.core.game4.title.Model")
local Materials=require("src.core.game4.title.Materials")
local Joints=require("src.core.game4.title.Joints")
local LiftView={}
local sizes={[0]=6248,5708,10400,292,292,192,192,2692}

local function decode(field)
  local archive=field.cart:archive("a/1/3/8")
  assert(archive.count==8)
  local out={}
  for i=0,7 do
    local bytes=archive.member(i)
    assert(#bytes==sizes[i])
    if i<3 then
      local set=Nitro.textures(bytes)
      local model=Model.new(bytes,set)
      local parts=model:skin()
      assert(#parts>0)
      for _,part in ipairs(parts) do
        Nitro.pixels(set,set.textures[part.texture],set.palettes[part.palette])
      end
      out[i]={bytes=bytes,set=set}
    elseif i<7 then
      local anim=Materials.textureAnimation(bytes)
      assert(anim.frames==11)
      for name in pairs(anim.tracks) do
        for frame=0,anim.frames-1 do anim:sample(frame,name) end
      end
      out[i]=anim
    else
      out[i]=Joints.new(bytes)
      assert(out[i].frames==301 and out[i].count==7)
    end
  end
  return out
end

function LiftView.load(field)
  if field.liftResources then return field.liftResources end
  local ok,resources=pcall(decode,field)
  if not ok then return nil,"Missing or damaged lift data. Please re-import Black." end
  field.liftResources=resources
  return resources
end

-- Controls are upright, with the same tile reused by multiple lifts.
-- Only the signed current deck can supply a switch hit.
function LiftView.pick(g,x,y,project)
  local Lifts=require("src.core.game5.field.Lifts")
  local p,field=g.player,g.field
  for _,deck in ipairs(Lifts.platforms(field,p)) do
    if deck.level==(p.liftHeight or 0) then
      for _,tx in ipairs({deck.x,deck.x+deck.width-1}) do
        -- The lobby's right control is an invisible event actor.
        if Lifts.sign(field,p,tx,deck.y) or p.map=="zone:98" and field:objectAt(p,tx,deck.y) then
          local sx,sy,k=project(g,tx,deck.y,0)
          if sx and math.abs(x-sx)<=9*k and y>=sy-24*k and y<=sy+5*k then
            return tx,deck.y
          end
        end
      end
    end
  end
end

-- Supply offsets in tile coordinates for X/Z and signed field units
-- for Y, matching the geometry used to decide where the player stands.
function LiftView.draw(scene,p,time,meshes,animate,draw)
  local field=scene.field
  local resources=LiftView.load(field)
  if not resources then return end
  local Lifts=require("src.core.game5.field.Lifts")
  local platforms=Lifts.platforms(field,p)
  local motion=field.liftMotion
  local function parts(index,model,clip,frame)
    local cache=scene.liftMeshes
    local result=cache[index]
    if not result then
      local asset=resources[model]
      result=meshes(asset.bytes,asset.set,nil,resources[clip])
      cache[index]=result
    end
    animate(result,frame,resources[clip])
    return result
  end
  scene.liftMeshes=scene.liftMeshes or {}
  local shaft
  for index,deck in ipairs(platforms) do
    local moving=motion and motion.index==index
    local level=moving and Lifts.level(field,p,time) or deck.level
    local model=index==6 and 1 or 0
    local clip=model==0 and 3 or 5
    -- At rest the lower stop offers up, the upper stop offers down.
    -- The lobby and the arrival platform have only one destination.
    local low=index==7 or p.map=="zone:97" and p.flags and p.flags[index+9]
    local frame=low and 0 or 10
    if moving then
      if motion.to<motion.from then clip=clip+1 end
      frame=math.min(10,math.max(0,math.floor((time-motion.start)*30)))
    end
    local x,y=deck.x+(deck.width-1)/2,deck.y+(deck.height-1)/2
    draw(parts(index,model,clip,frame),x,level,y)
    if index==6 then shaft=level end
  end
  if shaft then
    -- The chamber opens as the last platform descends. Tie the clip to
    -- travel rather than wall time so skipped motion leaves it in place.
    local progress=(800-shaft)/(800+944)
    local frame=math.floor(math.max(0,math.min(1,progress))*(resources[7].frames-1))
    draw(parts(8,2,7,frame),15,-640,24)
  end
end

return LiftView
