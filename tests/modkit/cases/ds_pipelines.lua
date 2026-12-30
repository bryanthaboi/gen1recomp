package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.modkit")
local DSHost=require("src.mods.DSHost")
local DSPipelines=require("src.mods.DSPipelines")
local Pipelines=require("src.render.Pipelines")
local Runtime=require("src.mods.Runtime")
local Version=require("src.core.GameVersion")
T.sdk.captureRuntime()
local previous=Version.get()
love.graphics.setDepthMode=love.graphics.setDepthMode or function() end
for _,name in ipairs({"manifest.json","main.lua"}) do
  local file=assert(io.open("tests/support/ds_layers/"..name,"rb"))
  love.filesystem.write("mods/ds_layers/"..name,file:read("*a"))
  file:close()
end
local function session(version,generation)
  Version.set(version)
  local options={tilt=2,pipelines={}}
  local game={player={},options=options,writeOptions=function() end,canvas=love.graphics.newCanvas(512,384)}
  if generation==5 then game.host=options end
  local scene={emote=function(self) self.emotes=(self.emotes or 0)+1 end}
  local passes
  local function draw()
    passes[#passes+1]=scene.pass or "vanilla"
    scene.view={x=100,y=0,z=200,sin=0.8,cos=0.6,inv=0,rx=1,rz=0,near=0,scale=2}
    if scene.pass then
      scene.people={{actor={},x=100,y=0,z=200,width=32,height=32,foot=0,jump=0,scale=1,
        image=love.graphics.newCanvas(32,32),emote={id=1}}}
    end
  end
  local overlays
  local function frame(transition)
    passes,overlays={},0
    DSPipelines.draw(game,scene,draw,function() overlays=overlays+1 end,transition)
    return table.concat(passes," ")
  end
  T.eq(frame(),"vanilla",version.." without mods")
  DSHost.start(game,version)
  local out=assert(game.mods.exports.ds_layers)
  local calls=out.calls
  T.eq(frame(),"vanilla","every layer starts OFF")
  T.eq(calls.old,nil,"drawWorld needs the generation's flag")
  T.eq(DSPipelines.hotkey(game,"f8",false,options),false,"the gate holds outside free roam")
  T.check(DSPipelines.hotkey(game,"f8",true,options),"the hotkey steps the ladder")
  T.eq(options.pipelines["ds_layers:world"],1,"the level is saved")
  T.eq(options.tilt,0,"one of them turns Tilt off, as in the earlier games")
  DSPipelines.update(game,0.5)
  T.check(calls.update==1 and out.dt==0.5 and out.level==1,"update")
  T.eq(frame(),"actors","the engine draws people alone")
  local ctx=out.ctx
  T.check(ctx.generation==generation and ctx.claimed and ctx.actorMode=="engine" and ctx.level==1,"ctx names the frame")
  T.check(ctx.width==512 and ctx.height==384 and overlays==1,"the overlay has its own canvas")
  T.eq(ctx.transition,false,"an ordinary frame")
  local x,y,scale=ctx.project(110,10,200)
  T.check(x==276 and y==180 and scale==2,"ctx.project")
  T.check(DSPipelines.takeOverride()~=nil and DSPipelines.takeOverride()==nil,"render.compose gets the override once")
  frame(true)
  T.eq(out.ctx.transition,true,"a battle is starting")
  Pipelines.setLevel("ds_layers:world",2)
  T.eq(frame(),"none","the mod draws the people")
  T.check(#out.ctx.actors==1 and scene.emotes==1,"ctx.actors and ctx.drawFx")
  T.eq(out.ctx.drawActors(),out.ctx.renderer.uprightCanvas,"ctx.drawActors")
  T.eq(passes[2],"actors","people on request")
  out.stage="decline"
  T.eq(frame(),"none vanilla","nil hands the frame back")
  out.stage,out.available="world",false
  T.eq(frame(),"vanilla","available")
  out.available,out.stage=nil,"throw"
  T.eq(frame(),"none vanilla","an error falls back")
  T.eq(frame(),"vanilla","and retires the pipeline")
  out.stage="world"
  DSPipelines.applyOptions(options)
  T.eq(frame(),"actors","applying the options tries it again")
  Pipelines.setLevel("ds_layers:world",0)
  Pipelines.setLevel("ds_layers:owner",1)
  local blank=DSPipelines.blankFrames
  T.eq(frame(),"actors","ownsField never draws the game's map")
  T.eq(DSPipelines.blankFrames,blank+1,"the frame is blank")
  Pipelines.setLevel("ds_layers:owner",0)
  DSHost.close(game)
  T.check(calls.invalidate==1 and Pipelines.worldPipeline()==nil,"closing drops the pipelines")
  T.eq(frame(),"vanilla","the game is back")
  T.eq(Runtime.wants and Runtime.wants("render.compose") or false,false,"no hooks are left")
end
session("heartgold",4)
session("black",5)
require("src.mods.Loader").endSession()
T.sdk.restoreRuntime()
Version.set(previous)
T.finish("ds_pipelines")
