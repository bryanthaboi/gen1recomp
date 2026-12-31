-- Shared field and battle inventory. Keys are decimal strings so sparse
-- pockets retain their item IDs when serialized to JSON.
local ItemList = require("src.core.game4.ItemList")
local Dialogue = require("src.core.game4.Dialogue")
local Art = require("src.core.game4.UiArt")
local Forms = require("src.core.game4.Forms")
local Machines = require("src.core.game4.Machines")
local DSHooks = require("src.mods.DSHooks")
local Inventory = {}

-- Field tab order differs from both the cartridge pocket numbers and the
-- four categories used by the battle item selector.
local ranges = {
  {16,3}, {54,2}, {67,7}, {112,1}, {134,false}, {136,1}, {148,6},
  {212,5}, {327,1}, {427,4}, {428,false}, {484,8}, {491,1}, {500,3},
  {504,8}, {531,1}, {536,8},
}
function Inventory.pocket(id)
  if type(id) ~= "number" or id < 1 or id % 1 ~= 0 then return end
  id = ItemList.base(id)
  for _, r in ipairs(ranges) do
    if id <= r[1] then return r[2] or nil end
  end
end

function Inventory.count(p,id)
  return p.inventory and p.inventory[tostring(id)] or 0
end

function Inventory.space(p,id)
  local pocket = Inventory.pocket(id)
  if not pocket then return 0 end
  local limit = (pocket == 8 or (pocket == 4 and id >= 420)) and 1 or pocket == 4 and 99 or 999
  return math.max(0,limit-Inventory.count(p,id))
end

local function valid(n)
  return type(n) == "number" and n > 0 and n%1 == 0
end

-- New items go to the end of their pocket and MOVE puts them anywhere, so
-- p.bagOrder lists all that are in the Bag. A save without one was in the
-- order of the item numbers.
local function sorted(p)
  p.bagOrder = Inventory.list(p)
  return p.bagOrder
end

function Inventory.add(p,id,n)
  if n == nil then n = 1 end
  if not valid(n) or Inventory.space(p,id) < n then return false end
  p.inventory = p.inventory or {}
  local order = Inventory.count(p,id) == 0 and sorted(p) or nil
  p.inventory[tostring(id)] = Inventory.count(p,id)+n
  if order then order[#order+1] = id end
  return true
end

function Inventory.remove(p,id,n)
  if n == nil then n = 1 end
  if not valid(n) or not Inventory.pocket(id) then return false end
  local left = Inventory.count(p,id)-n
  if left < 0 then return false end
  p.inventory[tostring(id)] = left > 0 and left or nil
  return true
end

-- The machines and the Berries always stay in the order of their numbers.
function Inventory.movable(id)
  local pocket = Inventory.pocket(id)
  return pocket ~= nil and pocket ~= 4 and pocket ~= 5
end

-- Puts an item where another one of its pocket is (MoveItemSlotInList).
function Inventory.place(p,id,at)
  local pocket,order = Inventory.pocket(id),{}
  local list = Inventory.list(p,pocket)
  for i,other in ipairs(list) do if other==id then table.remove(list,i) break end end
  table.insert(list,at,id)
  for _,other in ipairs(Inventory.list(p)) do
    if Inventory.pocket(other)~=pocket then order[#order+1]=other end
  end
  for _,other in ipairs(list) do order[#order+1]=other end
  p.bagOrder = order
end

function Inventory.list(p,pocket)
  local list = {}
  for key, n in pairs(p.inventory or {}) do
    local id = tonumber(key)
    local tab = Inventory.pocket(id)
    if tab and valid(n) and (not pocket or tab == pocket) then list[#list+1]=id end
  end
  local at = {}
  for i,id in ipairs(p.bagOrder or {}) do if Inventory.movable(id) then at[id]=at[id] or i end end
  table.sort(list,function(a,b)
    local x,y = at[a] or math.huge,at[b] or math.huge
    if x~=y then return x<y end
    return a<b
  end)
  return list
end

local boosts = {[57]="attack",[58]="defense",[59]="speed",[60]="accuracy",
  [61]="specialAttack",[62]="specialDefense"}
local hp = {[17]=20,[23]=999,[24]=999,[25]=200,[26]=50,[30]=50,[31]=60,
  [32]=80,[33]=100,[34]=50,[35]=200,[43]=20,[155]=10,[158]="quarter"}
local revives = {[28]=0.5,[29]=1,[37]=1}
local cures = {[18]="poison",[19]="burn",[20]="freeze",[21]="sleep",[22]="paralyze",
  [23]="all",[27]="all",[36]="all",[42]="all",[54]="all",[149]="paralyze",
  [150]="sleep",[151]="poison",[152]="burn",[153]="freeze",[157]="all"}
local pp = {[38]=10,[39]=99,[40]=10,[41]=99,[154]=10}
local repel = {[76]=200,[77]=250,[79]=100}
-- What a medicine is for: hp, revive and cure, or pp for one move or for all.
function Inventory.medicine(id)
  id = ItemList.base(id)
  return {hp=hp[id],revive=revives[id],cure=cures[id],pp=pp[id],all=id==40 or id==41}
end
-- TM01 to HM08 are items 328 to 427.
function Inventory.move(id) return id and Machines[id-327] end
-- Hidden Machines can be taught again, and their moves can't be replaced.
function Inventory.hidden(id) return id>=420 and id<=427 end
local hiddenMoves = {}
for i=93,100 do hiddenMoves[Machines[i]]=true end
function Inventory.locked(move) return hiddenMoves[move]==true end

local function knownSlot(record,id)
  for i,known in ipairs(record.moves) do if known==id then return i end end
end

function Inventory.levelMove(cart,record)
  if record.egg or record.level>=100 then return end
  local Rules=require("src.core.game4.battle.Rules")
  for _,id in ipairs(Rules.learnset(cart,Forms.index(record.species,record.form),record.level+1,record.level)) do
    if not knownSlot(record,id) then return id end
  end
end

function Inventory.canTeach(cart,id,record)
  local move=Inventory.move(id)
  if record.egg then return false,120 end
  if not move then return false end
  if knownSlot(record,move) then return false,64 end
  local bit=id-328
  local mask=Forms.personal(cart,record):byte(29+math.floor(bit/8))
  if math.floor(mask/2^(bit%8))%2==0 then return false,63 end
  return true
end

local function learn(cart,record,id,replace)
  if #record.moves<4 then
    record.moves[#record.moves+1]=id
    record.pp[tostring(id)]=cart:member("a/0/1/1",id):byte(7)
    DSHooks.learned(nil,record,id)
    return true
  end
  local slot=knownSlot(record,replace)
  if not slot or Inventory.locked(replace) then return false end
  return require("src.core.game4.battle.Roster").replace(cart,record,slot,id)
end

function Inventory.boostStat(id) return boosts[ItemList.base(id)] end
function Inventory.battlePocket(id)
  if Inventory.pocket(id) == 3 then return 2 end
  id = ItemList.base(id)
  if hp[id] or pp[id] then return 1 end
  if cures[id] or revives[id] then return 3 end
  if id and id >= 55 and id <= 64 then return 4 end
end

-- Also says whether the item has to stay in the Bag, as HMs and key items do.
local function itemData(cart,id)
  local data = ItemList.data(cart,id)
  return data,math.floor(data:byte(9)/32)%2 == 1
end

function Inventory.price(cart,id)
  if not Inventory.pocket(id) or Inventory.pocket(id) == 8 then return 0 end
  local data,stays = itemData(cart,id)
  return stays and 0 or data:byte(1)+256*data:byte(2)
end

-- A Pokémon can hold anything else but the Balls Kurt makes.
function Inventory.holdable(cart,id)
  local kind = ItemList.base(id)
  if not Inventory.pocket(id) or kind>=492 and kind<=500 then return false end
  local _,stays = itemData(cart,id)
  return not stays
end

-- What the player must keep is neither thrown away nor sold.
function Inventory.kept(cart,id)
  local _,stays = itemData(cart,id)
  return stays
end

-- Whether it can be thrown away. The machines can't, though they can be held.
function Inventory.disposable(cart,id)
  local _,stays = itemData(cart,id)
  return not stays and Inventory.pocket(id)~=4
end

-- Which of the field's functions USE runs. With 0 there is no USE. Medicine,
-- machines, Berries and stones all go to the party screen.
function Inventory.fieldUse(cart,id) return itemData(cart,id):byte(11) end
local toParty={[1]=true,[6]=true,[8]=true,[20]=true}
function Inventory.forParty(cart,id) return toParty[Inventory.fieldUse(cart,id)]==true end

local function battleRoster() return require("src.core.game4.battle.Roster") end
local function signed(n) return n>=128 and n-256 or n end
-- One bit of the item data. Offsets count from 0, as in struct ItemData.
local function flag(data,at,bit) return math.floor(data:byte(at+1)/2^bit)%2==1 end

-- What the item does to a Pokémon for good, or nil: a level ("candy"), an
-- evolution ("stone") or what it learned in battle ("train").
function Inventory.growth(cart,id)
  if not Inventory.pocket(id) or Inventory.pocket(id)==8 then return end
  local data=itemData(cart,id)
  if data:byte(13)~=1 then return end -- not for a Pokémon
  if flag(data,15,2) then return "candy" elseif flag(data,15,3) then return "stone" end
  for i=1,6 do if data:byte(21+i)~=0 then return "train" end end
end

-- ItemIdGetMoodEffect
local moods={[34]=-20,[35]=-30,[36]=-20,[37]=-40,[45]=8,[46]=8,[47]=8,[48]=8,[49]=8,[50]=40,[52]=8}
for id=55,62 do moods[id]=10 end

-- What a Pokémon thinks of an item, which depends on how friendly it is.
local function opinion(cart,id,record)
  local data,now=itemData(cart,id),battleRoster().friendship(cart,record)
  local tier=now<100 and 1 or now<200 and 2 or 3
  if flag(data,20,tier) then return signed(data:byte(29+tier)),now end
end
function Inventory.regard(cart,p,id,record)
  local points=opinion(cart,id,record)
  if points then battleRoster().befriend(cart,p,record,points,moods[ItemList.base(id)],"item") end
end

-- CalcMonExpToNextLevel and what follows from it. A fainted Pokémon gets up
-- with the HP that the level brought. Returns it before and after.
function Inventory.candy(cart,p,id,record)
  if record.egg or record.level>=100 or not Inventory.remove(p,id) then return end
  local Roster=battleRoster()
  local old=Roster.mon(cart,record)
  record.level=record.level+1
  record.experience=old.growth.u32(4*record.level)
  local new=Roster.recount(cart,record)
  if old.hp==0 then
    new.hp=new.maxHp==1 and 1 or math.max(0,new.maxHp-old.maxHp)
    record.hp=new.hp
  end
  Inventory.regard(cart,p,id,record)
  Roster.sync(p)
  DSHooks.leveled(DSHooks.owner(p),record,record.level-1,Roster.newMoves(cart,record))
  return old,new
end

-- TryModEV: vitamins stop at 100 for a stat and at 510 for all. The Berries
-- take some away and make friends, and are eaten for either. Returns the stat
-- (1 for HP) and whether it changed and whether it is friendlier now.
function Inventory.train(cart,p,id,record)
  if record.egg or Inventory.count(p,id)<1 then return end
  local data,Roster=itemData(cart,id),battleRoster()
  local evs,total={},0
  for i=1,6 do evs[i]=record.evs and record.evs[i] or 0; total=total+evs[i] end
  local stat,changed
  for i=1,6 do
    local by=signed(data:byte(21+i))
    if by~=0 and (i<6 and flag(data,19,2+i) or i==6 and flag(data,20,0)) then
      stat=i
      local rest,ev=total-evs[i],evs[i]
      if i==1 and record.species==292 then by=0 end
      if by<0 and ev>0 or by>0 and ev<100 and total<510 then
        evs[i]=math.min(math.max(0,math.min(100,ev+by)),510-rest)
        total,changed=rest+evs[i],true
      end
    end
  end
  if not stat then return end
  local points,now=opinion(cart,id,record)
  local kinder=signed(data:byte(21+stat))<0 and points and points>0 and now<255
  if not (changed or kinder) then return end
  Inventory.remove(p,id)
  if changed then
    record.evs=evs
    Roster.recount(cart,record)
  end
  local before=Roster.friendship(cart,record)
  Inventory.regard(cart,p,id,record)
  Roster.sync(p)
  return stat,changed or false,Roster.friendship(cart,record)>before
end

-- Everything at once, without the evolution scene. The Bag takes the steps
-- of a level or a stone one by one.
function Inventory.use(p,id,record,cart,move)
  if Inventory.count(p,id) < 1 or (record and record.egg) then return false end
  local used, kind = false, ItemList.base(id)
  local growth = record and cart and cart.archive and Inventory.growth(cart,id)
  if repel[kind] then
    if (p.repel or 0) > 0 then return false end
    p.repel, used = repel[kind], true
  elseif kind==78 then
    if p.escapeRope or not require("src.core.game4.field.Rope").allowed(p) then return false end
    p.escapeRope, used = true, true
  elseif not record then
    return false
  elseif growth=="candy" then
    if record.level>=100 then return false end
    local nextMove=Inventory.levelMove(cart,record)
    if nextMove and not learn(cart,record,nextMove,move) then return false end
    Inventory.candy(cart,p,id,record)
    local Evolution=require("src.core.game4.Evolution")
    local species,method=Evolution.target(cart,p,record)
    if species then Evolution.play(nil,cart,p,record,species,method,{},function() end) end
    return true
  elseif growth=="stone" then
    local Evolution=require("src.core.game4.Evolution")
    local species,method=Evolution.target(cart,p,record,id)
    if not species or not Inventory.remove(p,id) then return false end
    Evolution.play(nil,cart,p,record,species,method,{},function() end)
    return true
  elseif growth=="train" then
    return Inventory.train(cart,p,id,record)~=nil
  elseif cart and Inventory.move(id) then
    if not Inventory.canTeach(cart,id,record) then return false end
    used=learn(cart,record,Inventory.move(id),move)
    if used then battleRoster().befriend(cart,p,record,"machine") end
  elseif cart and (kind==51 or kind==53) and move then
    local key=tostring(move)
    if not record.pp[key] then return false end
    local base=cart:member("a/0/1/1",move):byte(7)
    local old=record.ppUps and record.ppUps[key] or 0
    if base<5 or old>=3 then return false end
    local up=kind==53 and 3 or old+1
    record.ppUps=record.ppUps or {}
    record.ppUps[key]=up
    record.pp[key]=record.pp[key]+math.floor(base*up/5)-math.floor(base*old/5)
    used=true
  elseif revives[kind] then
    if record.hp ~= 0 then return false end
    record.hp = math.max(1,math.floor(record.maxHp*revives[kind]))
    record.status, used = nil, true
  -- One that has fainted can still get its PP back.
  elseif record.hp > 0 or pp[kind] then
    if hp[kind] and record.hp < record.maxHp then
      local amount = hp[kind] == "quarter" and math.max(1,math.floor(record.maxHp/4)) or hp[kind]
      record.hp, used = math.min(record.maxHp,record.hp+amount), true
    end
    -- What cures poison cures bad poison.
    local status=record.status=="toxic" and "poison" or record.status
    if status and (cures[kind]=="all" or cures[kind]==status) then
      record.status,record.sleep,used = nil,nil,true
    end
    if pp[kind] and cart then
      local all = kind==40 or kind==41
      local keys = {}
      for key in pairs(record.pp or {}) do keys[#keys+1]=key end
      table.sort(keys,function(a,b) return tonumber(a)<tonumber(b) end)
      for _,key in ipairs(keys) do
        if all or not move or tonumber(key)==tonumber(move) then
          local base = cart:member("a/0/1/1",tonumber(key)):byte(7)
          local max = base+math.floor(base*(record.ppUps and record.ppUps[key] or 0)/5)
          if record.pp[key] < max then
            record.pp[key], used = math.min(max,record.pp[key]+pp[kind]), true
            if not all then break end
          end
        end
      end
    end
  end
  if used and record and cart and cart.archive and record.species and not Inventory.move(id) then
    Inventory.regard(cart,p,id,record)
  end
  if used and Inventory.hidden(id) then return true end
  return used and Inventory.remove(p,id)
end

-- Sacred Ash gets one after another back on its feet, and is used up once. An
-- Egg has nothing to be woken from. Returns whether this one got up.
function Inventory.awaken(cart,p,record)
  if record.egg or record.hp~=0 then return false end
  record.hp,record.status,record.sleep=record.maxHp,nil,nil
  Inventory.regard(cart,p,44,record)
  return true
end

function Inventory.held(record,cart)
  local id = record.item
  if Inventory.pocket(id) ~= 5 or record.hp <= 0 then return end
  local kind = ItemList.base(id)
  if hp[kind] and record.hp*2 > record.maxHp then return end
  local move
  if kind==154 then
    for key,n in pairs(record.pp or {}) do
      if n==0 then move=key; break end
    end
    if not move then return end
  end
  -- The held item has already left the Bag. Apply the same effect with
  -- a single isolated charge so the inventory stack is untouched.
  if Inventory.use({inventory={[tostring(id)]=1}},id,record,cart,move) then
    record.item=nil
    return id
  end
end

local messages = setmetatable({}, {__mode="k"})
local function text(cart,bank,id,layout)
  if not messages[cart] then messages[cart]=Dialogue.new(cart) end
  return messages[cart]:message(bank,id,nil,layout)
end
function Inventory.name(cart,id) return text(cart,222,id) end
function Inventory.description(cart,id) return text(cart,221,id,true) end

-- item.c associates item IDs with NCGR and NCLR members. Several items
-- share the same graphic with distinct palettes, especially medicines.
local art = {
  [10]={20,19},[11]={21},[12]={23,22},
  [17]={24},[18]={26},[19]={30,28},[20]={30,29},[21]={30},[22]={30,32},
  [23]={33},[24]={33,35},[25]={24,36},[26]={24,37},[27]={38},[28]={40,42},[29]={41},
  [30]={43},[31]={45},[32]={47},[33]={49},[34]={51},[35]={53},[36]={51,55},[37]={56},
  [38]={58},[39]={58,60},[40]={58,61},[41]={58,62},[42]={63},[43]={71},[45]={83},[50]={90},
  [51]={92},[55]={100,97},[56]={100,98},[57]={100,99},[58]={100},[59]={100,102},[60]={100,103},
  [61]={100,104},[62]={100,469},[63]={105},[64]={107},[72]={78},[73]={78,80},[74]={78,81},[75]={78,82},[76]={109},[77]={109,111},
  [78]={112},[79]={109,114},[88]={130},[89]={132,131},[91]={135,134},[92]={136},[93]={138},[94]={470},[95]={472},[96]={474},
  [97]={476},[98]={478},[100]={394,393},[101]={431},[103]={425},[106]={337},[107]={480},[216]={256},[217]={258},[218]={260},[229]={281},
  [238]={299},[239]={301},[242]={306},[245]={312},[249]={320},[251]={324},[253]={328,77},
  [332]={397,402},[336]={397,405},[339]={397,407},[355]={397,410},[357]={397,411},
  [360]={397,401},[371]={397,401},[372]={397,402},[378]={397,413},[390]={397,407},[393]={397,407},[397]={397,402},[416]={397,610},[419]={397,401},
  [420]={414,402},[422]={414,400},[424]={414,400},[425]={414,398},[426]={414,400},[427]={414,402},
  [429]={550},[430]={552},[431]={697},[432]={681},[433]={606},[434]={671},[435]={675},
  [436]={673},[437]={661},[438]={644},[439]={604},[440]={656},[441]={679},[442]={439},
  [443]={441},[444]={349},[445]={353},[446]={355},[447]={357},[448]={363},[449]={373},
  [450]={437},[451]={429},[452]={375,64},[453]={602},[454]={608},[455]={677},
  [456]={359},[457]={361},[458]={596},[459]={415},[460]={417},[461]={419},[462]={421},
  [463]={598},[464]={600},[465]={701},[466]={703},[467]={705},[468]={709},[469]={759},
  [470]={711},[471]={747},[474]={765},[477]={713},[484]={783},[485]={733},[486]={737},[487]={735},[488]={739},
  [489]={741},[490]={743},[491]={745},[492]={723},[493]={717},[494]={715},[495]={721},[496]={727},
  [497]={725},[498]={719},[503]={787},[504]={749},
}
for id=1,9 do art[id]={2*id} end
for id=13,16 do art[id]={663+2*(id-13)} end
for id=137,158 do art[id]={140+2*(id-137)} end
-- The rest of sItemData's pictures. Runs of goods whose picture and colors follow
-- one another are {first, last, picture}.
for _,run in ipairs({
  {80,85,115},{108,111,482},{159,183,184},{184,200,554},{201,208,234},{209,212,588},{220,228,263},{230,237,283},
  {254,260,329},{265,268,490},{270,273,498},{282,285,636},{314,320,522},{322,327,536},{478,483,771},
}) do
  for id=run[1],run[2] do art[id]=art[id] or {run[3]+2*(id-run[1])} end
end
for id,pair in pairs({
  [44]={73},[46]={85},[47]={85,87},[48]={85,88},[49]={85,89},[52]={85,94},[53]={95},[54]={466},[65]={65},
  [66]={65,67},[67]={65,68},[68]={65,69},[69]={65,70},[70]={51,75},[71]={76},[86]={127,129},[87]={128},
  [90]={133},[99]={392},[102]={433,432},[104]={617},[105]={615},[112]={699},[135]={648},[136]={646},[213]={250},
  [214]={252},[215]={254},[219]={252,262},[240]={303},[241]={305,304},[243]={308},[244]={310},[246]={314},
  [247]={316},[248]={318},[250]={322},[252]={326},[261]={341,343},[262]={341,344},[263]={341,345},
  [264]={341,346},[269]={611},[274]={335,658},[275]={659},[276]={506},[277]={508},[278]={613},[279]={650},
  [280]={654},[281]={510},[286]={652},[287]={512},[288]={514},[289]={683},[290]={691},[291]={693},[292]={685},
  [293]={687},[294]={689},[295]={516},[296]={518},[297]={520},[298]={619},[299]={619,621},[300]={619,622},
  [301]={619,623},[302]={619,624},[303]={619,625},[304]={619,626},[305]={619,627},[306]={619,628},
  [307]={619,629},[308]={619,630},[309]={619,631},[310]={619,632},[311]={619,633},[312]={619,634},
  [313]={619,635},[321]={695},[421]={414,413},[423]={414,402},[472]={761},[473]={763},[475]={767},[476]={769},
  [499]={731},[500]={729},[501]={606},[502]={785},[532]={755},[533]={791},[534]={751},[535]={753},[536]={757},
}) do art[id]=art[id] or pair end
for id=505,531 do art[id]=art[id] or {789} end
-- TM01 to TM92 are one disc in the colors of the move's type.
for i,colors in ipairs({
  398,399,400,401,402,403,404,398,405,402,406,407,404,404,402,401,402,400,405,402,402,405,408,409,409,410,402,
  410,401,411,398,402,401,409,406,403,412,406,412,413,407,402,402,401,402,407,408,401,407,406,413,398,405,402,
  400,407,409,402,399,398,406,610,407,402,411,407,402,402,412,402,412,404,409,408,402,412,402,402,407,412,610,
  402,402,403,401,405,402,413,610,402,408,401,
}) do art[327+i]=art[327+i] or {397,colors} end
local icons = setmetatable({}, {__mode="k"})
function Inventory.icon(cart,id)
  id = ItemList.base(id)
  local pair = art[id]
  -- The rest come from the cartridge's own list: eight bytes for each item.
  if not pair and id >= 1 and id <= 536 then
    local b = {cart:tableAt("arm9",0x10019C+(id-1)*8,8):byte(3,6)}
    pair = {b[1]+256*b[2],b[3]+256*b[4]}
  end
  if not pair then return end
  local cache = icons[cart] or {}
  icons[cart] = cache
  if not cache[id] then
    cache[id] = Art.tiles(cart,"a/0/1/8",pair[1],pair[2] or pair[1]+1,4,4)
  end
  return cache[id]
end

return Inventory
