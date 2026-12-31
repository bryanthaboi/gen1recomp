-- The machine behind the move animations, overlay 94 and a/0/6/6.
local T=require("tests.harness")
local MoveScript=require("src.core.game5.battle.MoveScript")
local Camera=require("src.core.game5.battle.Camera")
local cartridge=require("tests.gen5._black_move_script")

local function run(list,o)
  o=o or {}
  local all={move=1,turn=0,attacker=0,defender=1,range=0,format=0,present={[0]=true,true}}
  for k,v in pairs(o) do all[k]=v end
  local versions=type(list[1][1])=="table" and list or {list}
  return MoveScript.new(cartridge({[1]=versions}),all),cartridge({[1]=versions}),all
end
local function length(list,o)
  local _,cart,all=run(list,o)
  return MoveScript.measure(cart,all)
end
local function steps(script,n) for _=1,n do script:step() end return script end

T.eq(length({{77}}),0,"an empty script ends at once")
T.eq(length({{57,5},{77}}),6,"a wait of five resumes on the sixth tick")
T.eq(length({{26,14,1},{26,14,0},{77}}),2,"one command a tick")
T.eq(length({{58,0},{26,14,1},{26,14,0},{77}}),0,"a batch runs in one tick")
T.eq(length({{0,1,11,16,0,8},{56,0},{77}}),26,"the pan halves its step on the eighth tick")

local pan=steps(run({{0,1,11,16,0,0},{56,0},{77}}),17)
T.check(math.abs(pan:pose().eye.x-Camera.foe.eye.x)<1e-9,"the pan ends on the opponent")
pan=steps(run({{0,1,9,16,0,0},{56,0},{77}},{attacker=1,defender=0}),17)
T.check(math.abs(pan:pose().eye.x-Camera.foe.eye.x)<1e-9,"view 9 follows an attacking opponent")
local still=steps(run({{0,1,14,16,0,0},{56,0},{77}}),3)
T.check(math.abs(still:pose().eye.x-Camera.action.eye.x)<1e-3,"view 14 leaves single battles alone")

local lunge={{18,14,2,4096,0,4,0,1},{56,3},{77}}
local s=steps(run(lunge),4)
T.eq(s.actors[0].x-s.actors[0].home.x,4096,"our side lunges to the right")
s=steps(run(lunge,{attacker=1,defender=0}),4)
T.eq(s.actors[1].x-s.actors[1].home.x,-4096,"the other side to the left")
steps(s,4)
T.eq(s.actors[1].x,s.actors[1].home.x,"and comes back")

local tint=steps(run({{42,2,0,3,1,0},{56,0},{77}}),7)
T.eq(tint.layers.stage.level,3,"platforms darken every second tick")
T.eq(tint.layers.field.level,3,"with the field")

local charge={{{28,14,3},{57,4},{77}},{{57,2},{28,14,4},{57,4},{77}}}
T.check(steps(run(charge),2).actors[0].hidden,"the first turn takes the user away")
s=run(charge,{turn=1,hidden={[0]=true}})
T.check(steps(s,2).actors[0]==nil and s.hidden[0],"still away as the second begins")
T.eq(steps(s,3).actors[0].hidden,false,"back for the strike")

local _,cues=length({{58,0},{52,1420,1,14,10,300,115,0,0,0},{52,1376,1,2,20,0,0,0,0,0},{77}})
T.eq(cues[1].id,1420,"sound of the script")
T.eq(cues[1].tick,10,"after its delay")
T.eq(cues[1].pan,-128,"on the user's side")
T.eq(cues[2].pan,0,"or in the middle")

local multi={attacker=2,defender=0xff,format=1,range=5,present={[2]=true,[3]=true,[4]=true,[5]=true}}
s=steps(run({{29,16,1},{57,9},{77}},multi),1)
T.check(s.actors[3] and s.actors[5] and not s.actors[4],"a spread move reaches both opponents")
multi.range=4
s=steps(run({{29,16,1},{57,9},{77}},multi),1)
T.check(s.actors[3] and s.actors[4] and s.actors[5] and not s.actors[2],"Earthquake reaches the partner too")

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local data=require("src.core.game5.battle.Data").new(cart)
  local plain=0
  for id=1,559 do
    local range=data:move(id).target
    for turn=0,1 do for attacker=0,1 do
      local ticks=MoveScript.measure(cart,{move=id,turn=turn,attacker=attacker,
        defender=range==7 and attacker or (range==8 or range==10) and 0xff or 1-attacker,
        range=range,format=0,present={[0]=true,true}})
      if ticks==0 then plain=plain+1 end
    end end
    local ok,why=pcall(MoveScript.measure,cart,{move=id,turn=0,attacker=2,defender=range==0 and 3 or 0xff,range=range,
      format=1,present={[2]=true,[3]=true,[4]=true,[5]=true}})
    T.check(ok,"move "..id.." in a double battle "..tostring(ok or why))
  end
  T.eq(plain,12,"only Mirror Move, Transform and Nature Power show nothing")
end
T.finish("Black move scripts")
