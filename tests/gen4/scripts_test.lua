-- queueScript on real US maps. The game's own field runs under it.
local T=require("tests.harness").suite("HeartGold mod scripts")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then print("[skip] HeartGold mod scripts (set HEARTGOLD_ROM)") T.finish() return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local Inventory=require("src.core.game4.Inventory")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Runtime=require("src.mods.Runtime")
local Loader=require("src.mods.Loader")
local WorldAPI=require("src.world.game4.WorldAPI")
local oldEvents,oldHooks,oldErrors=Runtime.events,Runtime.hooks,Runtime.errors
local bus=Loader.new({fs={},generation=4,version="heartgold"})
Runtime.install(bus.events,bus.hooks,bus.errors)
local seen,rows,payload,edit,verb={}, {}, {}, nil, nil
for _,name in ipairs({"script.started","script.ended","pokemon.before_give"}) do
  bus.events:on(name,function(ev)
    seen[#seen+1],payload[name]=name,ev
    if edit and name=="pokemon.before_give" then edit(ev) end
  end)
end
bus.hooks:wrap("script.command",function(nextLink,ctx,name,args)
  rows[#rows+1]=name
  if verb then return verb(nextLink,ctx,name,args) end
  return nextLink(ctx,name,args)
end,0,"other")

local center="GOLDENROD_POKECENTER_1F"
local p=goldenrod(0,155)
p.map,p.x,p.z,p.dir=185,8,13,"up"
local r=Run.new(cart,p)
local game,audio=r.game,r.game.audio
game.scene.height=function(_,...) return game.world:height(...) end
game.mods,game.data,bus.game=bus,{},game
require("src.mods.DSRecords").bind(game.data,game)
p.modData={}
bus.modSave=p.modData
game.adopted={player=p}
local heard={}
for _,name in ipairs({"fanfare","play","effect","cry","stopMusic","fadeMusic"}) do
  audio[name]=function(_,id) heard[#heard+1]=name..tostring(id) end
end
for _,name in ipairs({"fanfarePlaying","effectPlaying","cryPlaying"}) do audio[name]=function() return false end end
local w=WorldAPI.new(game,"writer")

local pages,pick={}, nil
local function settle(key)
  for _=1,6000 do
    if not game.motion and not game.events.thread and game:roaming() then return true end
    game.fade=nil
    game.time=(game.time or 0)+1/30
    if game.dialog and key~="none" then
      if pages[#pages]~=game.dialog then pages[#pages+1]=game.dialog end
      game.textTime=1e7
      if game.prompt and not game.pages[1] then game:advance(key or "z") else game:advance("z") end
    elseif game.list then
      if pick then game.list.cursor=pick end
      game:action(key=="x" and "x" or "z")
    elseif game.motion then game:updateMotion(1/30)
    else
      if game.dialog then game.textTime=1e7 end
      game.events:update(1/30)
    end
  end
end
local result
local function queue(list)
  result,pages,seen,rows={count=0},{}, {}, {}
  local ok,why=w:queueScript(list,{onDone=function(done,reason)
    result.done,result.why,result.count=done,reason,result.count+1
  end})
  if not ok then result.refused=why end
  return ok
end
local function run(list,key)
  T.check(queue(list),"queued: "..tostring(result.refused))
  T.check(settle(key),"the script ends")
end
local function finished(name) T.check(result.done==true and result.count==1,name..": "..tostring(result.why)) end
local function refused(why,list)
  local before=p.money
  T.check(not queue(list) and result.refused==why,why..": "..tostring(result.refused))
  T.check(p.money==before and not game.events.thread and #seen==0,"nothing ran")
end
local function text(page) return type(page)=="table" and table.concat(page," ") or tostring(page) end

p.money=1000
local potions=Inventory.count(p,17)
run({{"text","Hello {PLAYER}, {WHO}",{WHO="friend"}},{"give_money",50},{"check_money",1050},
  {"jump_if_false","end"},{"set_field","mod:step",3},{"check_flag","mod:step"},{"set_flag","mod:done"},
  {"give_item","POTION",2},{"take_item","POTION",1},{"check_item","POTION"},{"jump_if_false","end"},{"wait",4}})
finished("a plain script")
T.check(text(pages[1]):find("Hello "..p.name..", friend",1,true),"substitutions: "..text(pages[1]))
T.eq(p.money,1050,"money")
T.eq(Inventory.count(p,17),potions+1,"items")
T.same({p.modData.writer.step,w:getFlag("mod:done")},{3,true},"fields and flags")
T.same({seen[1],seen[#seen]},{"script.started","script.ended"},"events")
T.eq(payload["script.ended"].completed,true,"completed")
T.eq(#rows,12,"every row passes the hook")

refused("unsupported script command: dance",{{"give_money",5},{"dance"}})
refused("missing or invalid script jump target",{{"jump","nowhere"}})
refused("unknown item: NOTHING",{{"give_item","NOTHING"}})
refused("native audio unavailable: 5",{{"play_music",5}})
refused("invalid emote bubble",{{"emote","player","love"}})

local again
T.check(w:queueScript({{"wait",3}},{onDone=function()
  Runtime.currentMod="writer"
  again=w:queueScript({{"give_money",7}},{onDone=function(done) result={done=done,count=1} end})
end}),"queued")
local second,busy=w:queueScript({{"wait",1}})
T.check(second==nil and busy=="a script is already running","one at a time: "..tostring(busy))
settle()
T.check(again and p.money==1057,"onDone can queue the next one")
finished("the next one")

-- Rows and words of a mod's own.
local own={}
game.data.tokens={CLOCK=function(g) return g==game and 12 or nil end}
game.data.commands={add=function(ctx,a,b) own.sum,own.game=a+b,ctx.game ctx.lastCheck=a<b end,
  hop={fn=function() return "over" end}}
run({{"add",1,2},{"jump_if_false","end"},{"hop"},{"give_money",9},{"label","over"},{"text","It is {CLOCK} {NOON}"}})
finished("rows of a mod's own")
T.check(own.sum==3 and own.game==game,"with their values")
T.check(p.money==1057,"a row can jump")
T.check(text(pages[1]):find("It is 12 {NOON}",1,true),"words are filled in: "..text(pages[1]))
game.data.tokens,game.data.commands=nil,nil

run({{"warp","GOLDENROD",352,370,"left"},{"warp",center,8,13,"up"},{"move_player","down",2},{"face_player_dir","right"}})
finished("warp and walk")
T.same({p.map,p.x,p.z,p.dir},{185,8,15,"right"},"the player's place")
run({{"move_player","up",900}})
T.check(result.done==false and result.why:find("leaves the map",1,true),"too far: "..tostring(result.why))

local id=assert(w:spawnNpc(center,{x=9,y=13,sprite=1,facing="down"}))
local function at() return select(1,w:npc(center,id):position()),select(2,w:npc(center,id):position()) end
run({{"move_npc",id,"down",2},{"emote",id,"happy",20},{"emote","player","question"},{"face_object",id,"left"}})
finished("people")
T.same({at()},{9,15},"moved")
run({{"walk_npc",id,{"up","up"},{wait=false}},{"text","Look!"},{"move_npc_to",id,9,16}})
finished("walks in the background")
T.same({at()},{9,16},"and by path")
run({{"place_npc",id,9,14,"up"}})
T.same({at()},{9,14},"placed")

run({{"ask","Yes?"},{"jump_if_false","no"},{"give_money",3},{"label","no"}},"x")
T.eq(p.money,1057,"no")
local many={}
for i=1,20 do many[i]="Row "..i end
pick=15
run({{"choice",many,{default=2}},{"jump_if_true","end"},{"set_field","mod:pick","second"}})
pick=nil
T.eq(p.modData.writer.pick,"second","choice")
run({{"choice",{"One","Two"},{cancel=1}},{"jump_if_false","end"},{"set_field","mod:pick","cancel"}},"x")
T.eq(p.modData.writer.pick,"cancel","a cancelled choice")
run({{"fade","out","white"},{"wait",5},{"fade","in","white"},{"fade","out"}})
finished("fades")
T.check(game.shade==nil,"the picture comes back")
run({{"text_opts",{auto=true}},{"text","Closes by itself"}},"none")
finished("auto text")
heard={}
run({{"play_music",1100},{"play_sound",1500},{"wait_sound"},{"play_once",1185},{"play_default_music"}})
finished("sound")
T.same({heard[1],heard[2],heard[3],heard[4]},{"play1100","effect1500","fanfare1185","play185"},"in order")

edit=function(ev) ev.species,ev.level,ev.nickname="HOOTHOOT",9,"Rex" end
while #p.party>2 do table.remove(p.party) end
run({{"give_pokemon","RATTATA",5}})
finished("a changed gift")
T.same({payload["pokemon.before_give"].isEgg,p.party[3].species,p.party[3].level,p.party[3].nickname},{false,163,9,"Rex"},"the gift")
edit=function(ev) ev.cancel=true end
run({{"give_pokemon","RATTATA",5},{"jump_if_true","end"},{"set_field","mod:none",true}})
T.check(#p.party==3 and p.modData.writer.none,"a refused gift")
edit=nil
run({{"give_pokemon","RATTATA",5,false,true}})
T.check(#p.party==4 and p.party[4].nickname=="Silver","a nickname: "..tostring(p.party[4].nickname))
run({{"give_pokemon","RATTATA",5,true},{"give_pokemon","RATTATA",5,true},{"give_pokemon","RATTATA",5,true}})
finished("a gift to the Box")
T.check(#p.party==6 and p.box[#p.box].species==19,"the seventh is in the Box")
while #p.party>2 do table.remove(p.party) end

function game.startBattle(_,species,level,after)
  T.same({species,level},{19,5},"the wild Pokémon")
  after(r.lose[species] and "lost" or "won")
end
run({{"static_battle","RATTATA",5,"mod:beaten"},{"check_battle_result","win"},{"jump_if_false","end"},{"set_field","mod:won",true}})
finished("static_battle")
T.same({p.modData.writer.won,w:getFlag("mod:beaten")},{true,true},"a win")
run({{"start_battle","trainer",1}})
finished("a trainer")
r.lose[1]=true
local blackouts=r.blackouts
queue({{"start_battle","trainer",1},{"give_money",9}})
settle()
T.check(result.done==false and result.why=="world changed","a loss: "..tostring(result.why))
T.check(p.money<=1057 and r.blackouts==blackouts+1,"and a blackout")

r:go(185,8,13)
game.adopted={player=p}
verb=function() error("broken") end
run({{"give_money",1}})
verb=nil
T.check(result.done~=nil,"a broken hook does not stop the game")
queue({{"text","Waiting"},{"give_money",500}})
local money=p.money
T.check(game.dialog~=nil,"a text box is open")
bus.hooks:removeOwner("writer")
settle()
T.check(result.done==false and result.why=="world changed" and p.money==money,"a disabled mod's script stops: "..tostring(result.why))
queue({{"text","Waiting"}})
game.dialog=nil
game.events:abort()
T.check(result.done==false and result.why=="battle cancelled" and result.count==1,"an abort is answered")
T.check(not game.events.beside and not game.events.finished,"nothing is left behind")
Runtime.install(oldEvents,oldHooks,oldErrors)
T.finish()
