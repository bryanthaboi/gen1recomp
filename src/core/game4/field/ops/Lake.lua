-- The Lake of Rage: 390 to 393, 530 and 775, and the partner that copies the
-- player: 604. Reference: pokeheartgold's scrcmd_size_record.c.
local bit=require("bit")
local Binary=require("src.import.gen5.Binary")
local Movement=require("src.core.game4.field.Movement")

-- The longest Magikarp so far. A new game starts with one of 3'6".
local RECORD,first="16437",56150
-- Length in thousandths of the Pokédex height, how many hashes share one, and
-- the first hash of the row.
local sizes={{290,1,0},{300,1,10},{400,2,110},{500,4,310},{600,20,710},{700,50,2710},{800,100,7710},
  {900,150,17710},{1000,150,32710},{1100,100,47710},{1200,50,57710},{1300,20,62710},{1400,5,64710},
  {1500,2,65210},{1600,1,65410},{1700,1,65510}}

-- A hash of what never changes about a Pokémon. 0 to 65535.
local function hash(mon)
  local iv,pid={},mon.pid or 0
  for i=1,6 do iv[i]=(mon.ivs and mon.ivs[i] or 0)%16 end
  local low=bit.bxor(bit.bxor(iv[6],iv[5])*iv[4],math.floor(pid/256)%256)
  local high=bit.bxor(bit.bxor(iv[2],iv[3])*iv[1],pid%256)
  return (low+high*256)%65536
end
-- Tenths of an inch, by way of whole millimetres.
local function length(cart,species,value)
  local row=sizes[#sizes]
  for i=2,#sizes-1 do
    if value<sizes[i][3] then row=sizes[i-1];break end
  end
  local height=Binary.reader(cart:member("a/0/7/4",0)).u32(4*species)
  local size=math.floor(height*(row[1]+math.floor((value-row[3])/row[2]))/10)
  return math.floor((math.floor(size*1000/254)+5)/10)
end
local function member(s,slot) return assert(s.p.party[s:get(slot)+1],"No such party member") end
local function record(p) return p.vars[RECORD] or first end
local function write(s,whole,tenth,inches)
  s.buffers[s:get(whole)+1]=tostring(math.floor(inches/10))
  s.buffers[s:get(tenth)+1]=tostring(inches%10)
end

-- The land that events change, and what stands for it in the save.
local land={[0]=25096,61993}

return {ops={
  [390]={"SizeRecordCompare","hh",run=function(s,to,slot)
    local mon=member(s,slot)
    local a,b=length(s.cart,mon.species,hash(mon)),length(s.cart,mon.species,record(s.p))
    if a~=b then return s:set(to,a>b and 2 or 0) end
    -- An equal one leaves the variable as it was. It only takes an update.
    coroutine.yield("wait",1/Movement.rate)
  end},
  [391]={"SizeRecordUpdate","h",run=function(s,slot) s.p.vars[RECORD]=hash(member(s,slot)) end},
  [392]={"BufferMonSize","hhh",run=function(s,whole,tenth,slot)
    local mon=member(s,slot)
    write(s,whole,tenth,length(s.cart,mon.species,hash(mon)))
  end},
  [393]={"BufferRecordSize","hhh",run=function(s,whole,tenth,species)
    write(s,whole,tenth,length(s.cart,s:get(species),record(s.p)))
  end},
  -- Seen from the next warp on, see edit in maps/mahogany.lua.
  [530]={"MapEventKeyAction","hb",run=function(s,key,on)
    key=s:get(key)
    s:set(0x4036+key,on~=0 and assert(land[key],"Unknown map event") or 0)
  end},
  -- 55 resumes following during a script, even when the map change placed the
  -- partner inside the player. 56 has it make the player's moves instead.
  [604]={"FollowingPokemonMovement","h",run=function(s,kind)
    local game,p=s.game,s.p
    if not p.starter then return end
    if kind==55 and not p.travel and not game.follower then
      game.follower,game.tucked={x=p.x,z=p.z,dir=p.dir},nil
    end
    Movement.follow(p,(kind==55 or kind==56) and game.follower or nil,kind==56)
  end},
  -- Lance leaves on his Dragonite. The player looks on.
  [775]={"LanceFlyAway","hh",run=function(s,rider,mount)
    local game,lance,dragonite=s.game,s:actor(s:get(rider)),s:actor(s:get(mount))
    s:flush()
    coroutine.yield("task",require("src.core.game4.field.Show").start(game,function(show)
      dragonite.unseen=true
      require("src.core.game4.field.Effect").play(show,dragonite,"a/1/0/3",0x83,{0xA7,0xA5},15)
      require("src.core.game4.field.CutIn").riderFlight(show,(lance.x-s.p.x)*8,(lance.z-s.p.z)*16,
        function() lance.unseen=true end)
    end))
  end},
}}
