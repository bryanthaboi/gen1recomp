-- Read only a file the player drops onto the local Download Play partner.
-- No source path, held item, party or raw save contents travel to Black.
local Binary=require("src.import.gen5.Binary")
local Text=require("src.core.game5.Text")
local Serializer=require("src.core.SaveSerializer")
local ffi=require("ffi")
local bit=require("bit")
local floor=math.floor
local Donor={limit=4*1024*1024}
local origins={[7]=true,[8]=true,[10]=true,[11]=true,[12]=true}
local forms={[201]=27,[386]=3,[412]=2,[413]=2,[422]=1,[423]=1}
local hm={[15]=true,[19]=true,[57]=true,[70]=true,[127]=true,[249]=true,[431]=true}

local function number(n,lo,hi,label)
  if type(n)~="number" or n%1~=0 or n<lo or n>hi then
    error(label or "Invalid Pokémon data.",0)
  end
  return n
end

local function name(s,limit)
  assert(type(s)=="string" and #s<=limit*3,"Check the name.")
  local out={}
  local i=1
  while i<=#s do
    local a,b,c=s:byte(i,i+2)
    local code=a
    if a>=224 then
      assert(a<=239 and b and c and b>=128 and b<192 and c>=128 and c<192)
      code=(a-224)*4096+(b-128)*64+c-128
      assert(code>=2048)
      i=i+2
    elseif a>=128 then
      assert(a>=194 and b and b>=128 and b<192)
      code=(a-192)*64+b-128
      i=i+1
    end
    assert(code>=32 and (code<127 or code>=160) and (code<0xd800 or code>0xf8ff) and code<0xfff0)
    out[#out+1]=code
    i=i+1
  end
  assert(#out<=limit)
  return out
end

local function letters(r,pos,n)
  local font=require("src.core.game4.Font")
  local result={}
  for i=0,n do
    local c=r.u16(pos+2*i)
    if c==65535 then return table.concat(result) end
    local ch=font.character(c)
    if c>=0x15f and c<=0x19e then ch=Text.character(c-0x15f+192)
    elseif c==0x1e2 then ch=" " end
    assert(ch,"Unsupported name.")
    result[i+1]=ch
  end
  error("Name too long.",0)
end

local function growth(cart,species)
  local p=cart:member("a/0/1/6",species)
  return Binary.reader(cart:member("a/0/1/7",p:byte(22))).u32
end

-- Only already decoded, fixed-layout 136-byte box exports are supported.
-- The four blocks in pokemon_types_def.h are A, B, C, D in that order.
local function boxFile(cart,data)
  assert(#data==136)
  local r=Binary.reader(data)
  local sum=0
  for at=8,134,2 do sum=sum+r.u16(at) end
  assert(r.u16(4)==0 and sum%65536==r.u16(6),"Invalid box export.")
  local species=number(r.u16(8),1,493)
  local xp=r.u32(16)
  local tableXP=growth(cart,species)
  local level=1
  while level<100 and tableXP(4*(level+1))<=xp do level=level+1 end
  assert(xp>=tableXP(4) and xp<=tableXP(400))
  local ivs=r.u32(56)
  local m={species=species,pid=r.u32(0),otId=r.u32(12),experience=xp,level=level,
    ability=r.u8(21),language=r.u8(23),version=r.u8(95),item=r.u16(10),
    ivs={},evs={},contest={},moves={},ppUps={},ot=letters(r,104,7),
    ribbons={r.u32(36),r.u32(60),r.u32(96)},otGender=floor(r.u8(132)/128),
    egg=bit.band(ivs,0x40000000)~=0,fateful=r.u8(64)%2==1,form=floor(r.u8(64)/8),
    ball=r.u8(134)~=0 and r.u8(134) or r.u8(131)}
  if ivs>=2147483648 then m.nickname=letters(r,72,10) end
  assert(r.u32(100)==0 and m.ability>0)
  for i=1,6 do
    m.ivs[i]=floor(ivs/2^(5*i-5))%32
    m.evs[i],m.contest[i]=r.u8(23+i),r.u8(29+i)
  end
  for i=1,4 do
    local move,ups=r.u16(38+i*2),r.u8(51+i)
    if move~=0 then
      assert(#m.moves==i-1)
      m.moves[i],m.ppUps[tostring(move)]=move,ups
    else assert(ups==0) end
  end
  return m
end

local function shiny(pid,ot)
  return bit.band(bit.bxor(pid,bit.rshift(pid,16),ot,bit.rshift(ot,16)),65535)<8
end

local function convert(cart,p,m,mode)
  if m.egg then error("Eggs cannot be transferred.",0) end
  local hg=p~=nil
  local species=number(m.species,1,493)
  local version=hg and 7 or m.version
  assert(origins[version])
  if not hg and m.language~=2 then error("Use an English box export.",0) end
  local pid=number(m.pid,0,4294967295,"Missing personality data.")
  local otId=number(m.otId or hg and p.trainerId,0,4294967295,"Missing Trainer ID.")
  local ot=m.ot or hg and p.name
  assert(type(ot)=="string" and ot~="")
  local fateful=not hg and m.fateful==true
  if mode==2 then
    local shine=shiny(pid,otId)
    if not (fateful and (species==251 and not shine or species>=243 and species<=245 and shine)) then
      error("No Relocator event for this Pokémon.",0)
    end
  end
  local level=number(m.level,1,100)
  local xp=number(m.experience or 0,0,2000000)
  if xp~=0 then
    local exp=growth(cart,species)
    assert(xp>=exp(4*level) and (level==100 and xp==exp(400) or level<100 and xp<exp(4*(level+1))))
  end
  local ball=m.ball or 4
  if hg and ball>=492 and ball<=499 then ball=ball-475 end
  local form=number(m.form or 0,0,forms[species] or 0,"This form cannot transfer.")
  local out={species=species,pid=pid,ot_id=otId,level=level,version=version,
    experience=xp,ball=number(ball,1,24),form=form,language=2,ability=number(m.ability or 0,0,123),
    ot_gender=number(m.otGender or (hg and p.sprite==97 and 1 or 0),0,1),
    ot=name(ot,7),nickname=name(m.nickname or "",10),fateful=fateful and 1 or 0,
    moves={},pp_ups={},ivs={},evs={},contest={},ribbons={}}
  local ev=0
  if m.ivs then assert(type(m.ivs)=="table" and #m.ivs==6) end
  for i=1,6 do
    out.ivs[i]=number(m.ivs and m.ivs[i] or (hg and (m.iv or 15)),0,31)
    out.evs[i]=number(m.evs and m.evs[i] or 0,0,255)
    out.contest[i]=number(m.contest and m.contest[i] or 0,0,255)
    ev=ev+out.evs[i]
  end
  assert(ev<=510)
  for i,limit in ipairs({0x0fffffff,4294967295,0xfffff}) do
    out.ribbons[i]=number(m.ribbons and m.ribbons[i] or 0,0,limit)
  end
  local seen={}
  assert(type(m.moves)=="table" and #m.moves>=1 and #m.moves<=4)
  for slot,move in pairs(m.moves) do
    number(slot,1,#m.moves)
    number(move,1,467)
    assert(not seen[move])
    seen[move]=true
    if hm[move] or move==(version<=8 and 250 or 432) then error("Forget the HM move first.",0) end
    out.moves[slot]=move
    out.pp_ups[slot]=number(m.ppUps and m.ppUps[tostring(move)] or 0,0,3)
  end
  for i=1,#m.moves do assert(out.moves[i]) end
  return out,ot
end

local function entry(cart,p,m,mode,slot)
  local ok,record,ot=pcall(convert,cart,p,m,mode)
  if ok then
    return {slot=slot,record=record,species=record.species,level=record.level,
      nickname=m.nickname,ot=ot,held=(m.item or 0)~=0,
      key=("%08x-%08x"):format(record.pid,record.ot_id)}
  end
  local why=type(record)=="string" and not record:find(":",1,true) and record or "Incompatible record."
  return {slot=slot,reason=why}
end

function Donor.read(cart,data,extension,mode)
  if type(data)~="string" or #data>Donor.limit then return nil,"File too large." end
  if extension=="pk4" then
    local ok,m=pcall(boxFile,cart,data)
    if not ok then return nil,"Use a decoded 136-byte .pk4 box file." end
    local row=entry(cart,nil,m,mode,1)
    if row.reason then return nil,row.reason end
    return {row}
  end
  if extension~="lua" then return nil,"Drop an HG .lua save or a boxed .pk4." end
  local p=Serializer.decode(data,{maxBytes=Donor.limit,maxNodes=220000,maxDepth=24,
    maxStringBytes=16384,maxTableEntries=50000})
  if not p or p.engine~="game4" or p.version~="heartgold" or p.schema~=1 or
      type(p.box)~="table" or (p.sprite~=0 and p.sprite~=97) then
    return nil,"Use a HeartGold RECOMP save."
  end
  local list={}
  for slot=1,540 do
    local m=p.box[slot]
    if type(m)=="table" then list[#list+1]=entry(cart,p,m,mode,slot) end
  end
  if #list==0 then return nil,"Deposit Pokémon in a PC Box first." end
  return list
end

-- Reset the whole array even for an empty batch. Only a deliberate
-- confirmation gets a one-frame donor_action, never a previous offer.
function Donor.write(req,selection,score)
  req.donor_action,req.donor_count,req.donor_score=0,0,0
  ffi.fill(req.donor,ffi.sizeof(req.donor))
  number(#selection,0,6)
  local seen={}
  for i,row in ipairs(selection) do
    assert(row.record and not seen[row.key])
    seen[row.key]=true
    local dst=req.donor[i-1]
    for k,v in pairs(row.record) do
      if type(v)=="table" then
        for j,c in ipairs(v) do dst[k][j-1]=c end
      else dst[k]=v end
    end
  end
  req.donor_score=number(score or 0,0,65535)
  req.donor_count=#selection
  req.donor_action=1
end

return Donor
