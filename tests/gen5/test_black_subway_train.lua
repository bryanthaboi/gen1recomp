-- The parked train at each platform and its departure, member 882 +0x2509.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Subway train skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
local T=require("tests.harness")
local Train=require("src.core.game5.field.SubwayTrain")
local Platform=require("src.core.game5.activities.SubwayPlatform")
local Scenes=require("src.core.game5.Scenes")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local p=require("src.core.game5.Profile").new()
local field=require("src.core.game5.Field").new(cart)
local g={player=p,cart=cart,field=field,time=0}
p.stage,p.starter=5,498

local loads=0
local scene={field=field,cart=cart}
local shown
local function meshes(bytes,set,_,anim)
  loads=loads+1
  local model=require("src.core.game4.title.Model").new(bytes,set)
  T.check(#model:skin()>0 and model.count==anim.count,"the train and its clip share their joints")
  return {anim=anim,model=model}
end
local function animate(parts,frame,clip)
  shown=math.min(frame,clip.frames-1)
  for i=0,parts.model.count-1 do
    parts.model:pose(i,clip:sample(shown,i,parts.model.nodes[i].bind))
  end
end
local function left(time)
  local edge=math.huge
  Train.draw(scene,p,time,meshes,animate,function(parts,x,level,z)
    T.check(x==44.5 and level==-32 and z==10.875,"the train stands on the rails")
    for _,part in ipairs(parts.model:skin()) do
      for _,v in ipairs(part.vertices) do edge=math.min(edge,v[1]+(x+0.5)*16) end
    end
  end)
  return edge
end

for id,model in pairs({[67]=85,[68]=86,[69]=87,[70]=88,[71]=89,[72]=90,[73]=91}) do
  p.map="zone:"..id
  T.eq(Train.model(p),model,"train at platform "..id)
  T.check(left(0)<16*16,"the parked train reaches the door")
end
for _,map in ipairs({"zone:66","zone:74","town"}) do
  T.check(not Train.model({map=map}),"no train at "..map)
end
p.map="zone:67"
local parked=left(0)
local count=loads
left(1)
T.eq(loads,count,"the same train is loaded once")

-- Clip 3, sound, 20 ticks, sound, 30 ticks and the fade.
local log={}
g.audio={effect=function(_,id) log[#log+1]=("%x"):format(id) end}
Scenes.field=function(self,name)
  self.field:animate(self.player,name,0)
  assert(self.field:animate(self.player,name,60),"unfinished walk")
end
local edges={}
Scenes.timed=function(self,_,duration)
  T.check(p.x==16 and p.y==13 and field.subwayTrain,"the player is aboard while the train leaves")
  log[#log+1]=math.floor(duration*60+0.5)
  self.time=self.time+duration
  edges[#edges+1]=left(self.time)
end
g.time=7
p.x,p.y,p.dir=12,16,"up"
Platform.board(g)
T.eq(table.concat(log," "),"7b3 20 7b4 30 8","departure order")
T.check(edges[1]<parked+8 and edges[2]>edges[1]+40 and edges[3]>edges[2],"the train pulls away to the right")
T.eq(shown,58,"one clip frame per tick")
T.check(not field.subwayTrain and p.x==12 and p.y==16,"the save stays beside the attendant")
T.eq(left(g.time),parked,"a train waits again afterwards")
Train.depart(g)
left(g.time+100)
T.eq(shown,100,"the clip stops on its last frame")
p.map="zone:68"
T.eq(Train.frame(field,p,g.time+1),0,"another platform keeps its train")
T.finish("Black Subway train")
