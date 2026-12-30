-- Read-only inspection. No command handler, game session or save is run.
local Binary = require("src.import.gen5.Binary")
local Field = require("src.core.game5.Field")
local Commands = require("src.core.game5.script.Commands")
local Opening = require("src.core.game5.script.Opening")
local Common = require("src.core.game5.script.Common")
local Maps = require("src.core.game5.field.Maps")
local Movement = require("src.core.game5.field.Movement")
local Rewards = require("src.core.game5.script.Rewards")
local Connections = require("src.core.game5.script.Connections")
local Desk = require("src.core.game5.activities.Desk")
local Coverage = {}

-- Operand bytes from script/Commands.lua. A command needs both a runtime
-- handler and a known width before it is safe to follow its fall-through.
local width = {}
for size, ids in pairs({
  [0]={0x177,0x172,0x211,0x21d,0x21f,0x152,0x161,0x1c0,0x22e,0x16f,0x171,0x1c8,
    0x157,0xdb,0x162,0x166,0x02,0x05,0x1d,0x2e,0x2f,0x30,0x32,0x36,0x39,0x3e,0x3f,0x41,0x42,0x44,0x4b,0x65,0x74,0x77,
    0x81,0x8c,0x8e,0x9e,0xa7,0xa8,0xaa,0xac,0xb0,0xb1,0xb4,0xe3,0x104,0x125,0x134,0x13d,0x13e,0x13f,
    0x140,0x141,0x142,0x145,0x14a,0x14b,0x179,0x17a,0x18a,0x18b,0x196,0x1a5,0x1a6,0x1ac,0x1ad,0x1ae,
    0x1af,0x1b1,0x1b5,0x1b6,0x1bb,0x1d0,0x1d2,0x1d4,0x1d5,0x1f4,0x1f5,0x1f8,0x23f,0x252,0x257,0x258,
    0x25e,0x25f,0x260,0x1c2,0x1c3,0x1c7,0xec,0xed,
    0x135,0x1cc,
    0x15c,0x15e,0x31,0x24e,0x24f,0x250,0x1b2,0x1b7,0x1b8,
    0x13c,0x1f9,0x1fa,0x1ff,0x17d,0x19d,0xa0,0x23c},
  [1]={0x4c},
  [2]={0x174,0x173,0x176,0x1e2,0x212,0x216,0x218,0x219,0x21e,0x15f,0x160,0xbc,0x22a,0x170,0x175,0x1d9,0x1e1,0x1e3,
    0x165,0x03,0x06,0x08,0x09,0x0a,0x10,0x11,0x1c,0x21,0x23,0x24,0x3b,0x47,0x6b,0x6c,0x6e,0x75,0x78,
    0x7a,0x7e,0x80,0x83,0x84,0x8b,0x8d,0x95,0x96,0x98,0x9f,0xa1,0xa6,0xa9,0xcc,0xcd,0xcf,0xd2,0xd6,
    0xd9,0xe0,0xe1,0xe4,0xe7,0xfa,0x11e,0x128,0x12a,0x12c,0x13b,0x144,0x147,0x155,0x156,0x168,0x17b,
    0x17c,0x180,0x181,0x182,0x185,0x186,0x187,0x188,0x189,0x18c,0x18d,0x18e,0x190,0x191,0x192,0x193,
    0x194,0x195,0x198,0x199,0x19b,0x19e,0x19f,0x1a1,0x1a2,0x1a3,0x1a4,0x1ab,0x1d1,0x240,0x246,0x24b,
    0x254,0x259,0x25d,0x1db,0x238,0x1c5,0x16c,0x16d,0xf9,0xeb,0xee,0xef,0xf0,0xf1,0xf7,0x106,
    0x17e,0xa3,0xa4,0xc8,0xe9,0x1cd,
    0x22,0x231,0x11d,0x1d6,0x1d7,0x241,
    0x137,0x33,0xd3,0x235,0x15b,0x15d,0x1bc,0x37,0x139,0x13a,0x1fb,0x200,0x201,0x202,0x203,0x205,0x206,0x208,
    0x239,0x24c,0x153,0x19c,0x223,0x224,0x226,0x230},
  [3]={0x5e,0x5f,0x63,0x1c1,
    0x167,0x38,0x4a,0x4d,0x4f,0x50,0x51,0x52,0x53,0x54,0x56,0x57,0x5a,0x5b},
  [4]={0x214,0x215,0x124,0x1d8,0x1da,0x1dc,0x1dd,0x1de,
    0x164,0xde,0xbd,0x23e,0x228,0x136,0x1bd,0x35,0x1b9,0x1ba,0x1fd,0x1fe,0x204,0x207,0x20b,0x20e,0x24a,0x11f,0xe6,0xe8,
    0xa5,0x1cb,0x1f0,0x5d,0xd4,0x04,0x13,0x19,0x1e,0x25,0x26,0x27,0x28,0x29,0x2a,0x2b,0x34,0x40,0x43,0x66,0x68,0x6a,0x73,
    0x7f,0x82,0x8a,0x92,0x93,0x97,0xa2,0xab,0xba,0xbb,0xcb,0xd0,0xd1,0xd5,0xd8,0xdd,0xfb,0xfc,0xfe,
    0x103,0x10d,0x121,0x129,0x146,0x154,0x16e,0x17f,0x197,0x19a,0x1a7,0x1a8,0x1ce,0x1ee,0x232,0x233,
    0x23a,0x245,0x248,0x253,0xb9,0x102,0x108,0x112,0x113,0x114,0x116,0x120,0x1be,0x1e4,0x1e8,0x1e9,
    0xff,0x117,0x229,0x236,0x23b,0x242,0x243,0xf2,0xf3,0xf4,0xf5,0xf6,0xf8,0x24d,0x149,0x1c4,0x1c9,0x151,0x234,0x1ef,0x21c,0x101,0x22b,0x22c,0x22d,0x22f},
  [5]={
    0x1f,0x5c,0x169,0x16a},
  [6]={0x1df,0x213,
    0x225,0x1c6,0x138,0x20f,0x79,0x1fc,
    0x4e,0x64,0x85,0x87,0x88,0xaf,0xb5,0xb6,0xb7,0xc1,0xda,0xdf,0x107,0x12b,0x12e,0x178,0x1cf,
    0x1d3,0x1f6,0x256,0x67,0x7c,0xfd,0xb8,0x105,0x10a,0x10b,0x110,0x111,0x115,0x118,0x11b,0x11c,0x1bf,0x1e5,0x1e6,
    0x1e7,0x237,0x10f,0x251,0x14e},
  [7]={0xb2},
  [8]={0x210,0x1e0,
    0x1ed,0x20c,0x20d,0x249,0x209,0x20a,0x11a,
    0x76,0x3a,0x3d,0x7b,0x86,0xb3,0xbe,0xbf,0xc2,0x127,0x12d,0x16b,0x1a9,0x1aa,0x1ea,0x1eb,0x1f3,
    0x247,0x94,0x109,0x10c,0x220,0x222,0x227,0x126,0x15a},
  [10]={0x25a,0x3c,0x6d,0xc4,0xdc,0x1ec},
  [12]={0x48,0x49,0x69,0x1f7,0x221,0x255,0x25c},
  [16]={0x148,0x18f},
  [18]={0x10e},
  [22]={0x143},
}) do
  for _, op in ipairs(ids) do
    assert(not width[op],("duplicate width for 0x%04X"):format(op))
    width[op]=size
  end
end
Coverage.width = width

-- Handlers that accept only particular owners reject every other use at
-- run time. Positive numbers are zones and negative numbers are members.
local owners = {}
for op, ids in pairs({
  [0x25d]={-78},[0x25e]={-78},
  [0x1a5]={-104},[0x1a6]={-104},[0x1a7]={-104},[0x1a8]={-104},[0x1a9]={-104},[0x1aa]={-104},
  [0x1ab]={-104},[0x1ac]={-104},[0x23f]={-556},[0x245]={-556},[0x259]={-556},[0x1d5]={-556},
  [0x1d3]={-556,64},[0x7a]={-428},[0x247]={-330},[0x1a1]={-316,-32},
  [0x12d]={-274,38,40,418},[0x126]={418},[0x234]={418},[0x15a]={-882,66,67,68,69,70,71,72,73,74,76},[0x157]={-882},[0x12e]={140,141,142,143},
  [0x146]={356,357,358,359,360,361,362,363},[0x7b]={198},[0x7e]={144},[0x125]={145},
  [0x182]={18},[0x185]={18},[0x18c]={29},[0x18d]={29},[0x18e]={29},[0x18f]={29},
  [0x77]={114},[0x193]={114},[0x194]={114},[0x195]={114},[0x17f]={63},[0x180]={63},[0x181]={63},
  [0x18a]={97},[0x190]={97},[0x191]={97},[0x18b]={98},[0x192]={98},
  [0x196]={121},[0x197]={121},[0x198]={121},[0x199]={121},[0x19a]={121},[0x1bb]={137},
  [0x260]={63},[0x23c]={235},[0x1c8]={294,295},
  [0x172]={279},[0x173]={279},[0x174]={279},[0x176]={279},[0x177]={279},
  [0x170]={279},[0x171]={279},[0x16f]={279},[0x175]={279},
  [0x1d8]={37,148,149},[0x1d9]={148,149},[0x1da]={149},[0x1dc]={148,149},
  [0x1dd]={149},[0x1de]={149},[0x1df]={149},[0x1e0]={148,149},[0x1e1]={148},[0x1e3]={148},
  [0x1b9]={-875},[0x1ba]={-890,-870},
  [0x134]={32,33,34,254},[0x156]={-556,-290},[0xdc]={-866,241,242,243,244},[0xe4]={-866},
  [0x167]={-154},[0x168]={-154},[0x169]={-154,-156},[0x16b]={-154,-156},[0x16e]={-154},
}) do
  owners[op]={}
  for _, id in ipairs(ids) do owners[op][id]=true end
end

-- These objects never reach the script runner: Services.interact, the
-- Subway desks and the Musical handle them first.
local function native(z,obj)
  local id=obj.script
  return id==2100 or id==10000 and (obj.model==8195 or obj.model==8197) or id==10004 and obj.model==108
    or Desk.route(z.id,id)~=nil
end

local function entries(r)
  local offsets = {}
  for at=0,4095*4,4 do
    if r.u16(at)==0xfd13 then return offsets,at+2 end
    offsets[#offsets+1]=at+4+r.s32(at)
  end
  error("unterminated script directory")
end

-- Visit both sides of branches, plus subroutines and their continuations.
-- Never treat embedded motion data or bytes after an unknown opcode as code.
local function walk(r,base,offsets,report,where,ref,zone,member,add)
  local queue,seen = {},{}
  for i,pc in pairs(offsets) do
    -- Only a registered activity can own an entry. Its directory record
    -- must still point into the code area of the supplied member.
    if pc<base or pc>r.size-2 then
      report("invalid script target",("%s entry=%d +0x%X"):format(where,i,pc))
    elseif type(Desk.nativeEntry(member,i))=="function" then add("native entries")
    else queue[#queue+1]={pc=pc,entry=i} end
  end
  while #queue>0 do
    local nextPath = table.remove(queue)
    local pc = nextPath.pc
    while not seen[pc] do
      seen[pc]=true
      local at = ("%s entry=%d +0x%X"):format(where,nextPath.entry,pc)
      if pc<base or pc>r.size-2 then report("invalid script target",at); break end
      local op = r.u16(pc)
      if not Commands[op] or not width[op] then
        local reason = Commands[op] and "unknown operand width" or "unsupported opcode"
        report(("%s 0x%04X"):format(reason,op),at)
        break
      end
      if owners[op] and not owners[op][zone] and not owners[op][-member] then
        report(("unsupported owner of 0x%04X"):format(op),at)
      end
      local after = pc+2+width[op]
      if after>r.size then report("truncated operands",at); break end
      -- 0x157 hands over to the Subway desk.
      if op==0x02 or op==0x05 or op==0x1d or op==0x157 then break end
      if op==0x04 or op==0x1e or op==0x1f then
        local target = after+r.s32(after-4)
        queue[#queue+1]={pc=target,entry=nextPath.entry}
        if op==0x1e then break end
      elseif op==0x1c then
        ref("common",r.u16(pc+2),at,member)
      elseif op==0x64 then
        local target = after+r.s32(after-4)
        if target<base or target>r.size-4 then report("invalid movement target",at)
        else
          local terminated=false
          for pos=target,math.min(r.size-4,target+4*(Movement.maxRecords-1)),4 do
            local cmd=r.u16(pos)
            if cmd==254 then terminated=true break end
            if not Movement.supports(cmd) then
              report(("unsupported movement 0x%02X"):format(cmd),at,"actor="..r.u16(pc+2))
            end
          end
          if not terminated then report("unterminated movement",at) end
        end
      elseif op==0x85 then
        ref("trainer",r.u16(pc+2),at,member)
        local partner = r.u16(pc+4)
        if partner~=0 then ref("trainer",partner,at) end
      elseif op==0xc2 or op==0xbe or op==0x25a then
        ref("zone",r.u16(pc+2),at)
      end
      pc=after
    end
  end
end

-- Describe a rejected static arrival. Some are scripted, on another layer
-- or conditional on flags. A rejection alone does not establish a softlock.
local function explain(field,p,w)
  local map=field:mapName(w.zone)
  local z=map and field:zone(map)
  local a=z and z.warps[w.anchor]
  if not a then return z and "missing anchor" or "missing zone" end
  if not a.dir then return "no direction" end
  if a.width==0 or a.height==0 then return "empty rectangle" end
  local x,y=a.x+math.floor(a.width/2),a.y+math.floor(a.height/2)
  if a.dir=="up" then y=a.y-1
  elseif a.dir=="down" then y=a.y+a.height
  elseif a.dir=="left" then x=a.x-1
  else x=a.x+a.width end
  local target={map=map,stage=p.stage,flags=p.flags,vars=p.vars,townMap=p.townMap}
  local index,owner=field:cell(target,math.floor(x/32),math.floor(y/32))
  if not index then return "no cell" end
  if owner~=w.zone then return "other zone" end
  local block=field:block(index)
  if not block or not block.grid then return "no grid" end
  local object=field:objectAt(target,x,y)
  if object then return ("object %d flag 0x%X"):format(object.id,object.flag or 0) end
  return "terrain"
end

-- An actor standing outside a two-way door also keeps the player from
-- entering it, so nobody can be inside while the landing is occupied.
local function guarded(field,z,i,w,err)
  if err~="Occupied Black warp landing" then return false end
  local back=field:zone(field:mapName(w.zone)).warps[w.anchor]
  return back.zone==z.id and back.anchor==i or back.zone==65535 and back.anchor==65535
end

-- Zones with a second matrix can have a door on only one of them.
local function alternate(field,p,w)
  local z=field:zone(field:mapName(w.zone))
  for _,row in ipairs(z and z.replacements or {}) do
    local switch=Maps.switches[row.kind-3]
    if switch then
      local vars=setmetatable({[switch[1]]=switch[2]},{__index=p.vars})
      local landing=field:warp(setmetatable({vars=vars},{__index=p}),w.zone,w.anchor)
      if landing then return landing end
    end
  end
end

local function hooks(r,check)
  local seen={}
  for at=0,6*16,6 do
    local kind=r.u16(at)
    if kind==0 then return end
    assert(kind<=4 and not seen[kind],"unknown or duplicate hook "..kind)
    seen[kind]=true
    if kind==1 then
      local start=at+6+r.s32(at+2)
      for i=0,255 do
        local pos=start+6*i
        if r.u16(pos)==0 then break end
        check(r.u16(pos+4),"conditional hook "..i)
        assert(i<255,"unterminated conditional hooks")
      end
    else
      check(r.u16(at+2),"hook "..kind)
    end
  end
  error("unterminated zone hooks")
end

local function encounter(r,cart,report,where)
  assert(r.size==232 or r.size==928,"unknown encounter table length "..r.size)
  for start=0,r.size-1,232 do
    local pos=start+8
    for method=1,7 do
      for slot=1,(method<=3 and 12 or 5) do
        if r.u8(start+method-1)>0 then
          local species,low,high=r.u16(pos)%1024,r.u8(pos+2),r.u8(pos+3)
          local context=("%s season=%d method=%d slot=%d"):format(where,start/232+1,method,slot)
          if species<1 or species>cart.maxSpecies or species>=cart:archive("a/0/1/6").count then
            report("invalid encounter species",context.." species="..species)
          end
          if low<1 or high<low or high>100 then report("invalid level range",context) end
        end
        pos=pos+4
      end
    end
  end
end

-- Members that take a Trainer from a table of the port, with that table.
local variables = {[0]=0x8022,[104]=0x8027,[896]=0x8022}
local rosters = {
  [0]=function(cart)
    local ids={}
    for id=0,29 do ids[id+1]=require("src.core.game5.field.BlackCity").person(cart,id).trainer end
    return ids
  end,
  [104]=function()
    local ids={}
    for i,row in ipairs(require("src.core.game5.script.RoyalUnova").trainers) do ids[i]=row[3] end
    return ids
  end,
  [896]=function()
    local ids={}
    for i=0,7 do ids[i+1]=require("src.core.game5.field.Wheel").trainer(i) end
    return ids
  end,
}

function Coverage.run(cart)
  local out={counts={},issues={}}
  local function add(name,n) out.counts[name]=(out.counts[name] or 0)+(n or 1) end
  local function issue(reason,where)
    local list=out.issues[reason] or {}
    list[#list+1]=where
    out.issues[reason]=list
  end
  local function guard(reason,where,fn)
    local ok,err=pcall(fn)
    if not ok then issue(reason,where.." "..tostring(err)) end
  end
  local field=Field.new(cart)
  local p=Opening.begin({stage=5,flags={},vars={},townMap=true},cart)
  local checked,areas={},{}
  local ref
  local shared={}
  local function common(id,where,caller)
    if Rewards.owns(id) or Connections.owns(caller,id) then
      add("native events")
      return
    end
    local ok,member,entry=pcall(Common.resolve,id)
    if not ok then issue("unsupported common event "..id,where) return end
    local key=member..":"..entry
    if shared[key] then return end
    shared[key]=true
    local context="common="..id.." script="..member
    guard("unknown script format",context,function()
      local r=Binary.reader(cart:member("a/0/5/7",member))
      local offsets,base=entries(r)
      add("common entries")
      if not offsets[entry] then issue("missing common entry",context.." entry="..entry) return end
      walk(r,base,{[entry]=offsets[entry]},issue,context,ref,-1,member,add)
    end)
  end
  function ref(kind,id,where,member)
    add(kind.." references")
    local context=where.." "..kind.."="..id
    if kind=="common" then return common(id,context,member) end
    local roster=kind=="trainer" and id==variables[member] and rosters[member]
    if roster then
      guard("missing roster",context,function()
        for _,trainer in ipairs(roster(cart)) do ref(kind,trainer,context) end
      end)
      return
    end
    if id>=0x4000 then issue("dynamic "..kind,context); return end
    if kind=="zone" then
      if not field:zone(field:mapName(id)) then issue("missing zone",context) end
      return
    end
    if id<1 or id>=cart:archive("a/0/9/2").count then issue("missing trainer",context); return end
    if checked[id] then return end
    checked[id]=true
    guard("unknown trainer format",context,function()
      local meta=Binary.reader(cart:member("a/0/9/2",id))
      local flags,count=meta.u8(0),meta.u8(3)
      local party=Binary.reader(cart:member("a/0/9/3",id))
      local stride=8+8*(flags%2)+2*math.floor(flags/2)
      assert(flags<4 and count>0 and count<=6 and count*stride==party.size,"invalid team layout")
      for i=0,count-1 do
        local at=i*stride
        local species,level=party.u16(at+4),party.u16(at+2)
        assert(species>=1 and species<=cart.maxSpecies and level>=1 and level<=100,"invalid party row "..i)
        if flags%2==1 then
          for slot=at+stride-8,at+stride-2,2 do
            assert(party.u16(slot)<cart:archive("a/0/2/1").count,"invalid move in party row "..i)
          end
        end
      end
      add("trainer teams")
    end)
  end
  local function zone(z)
    local where="zone="..z.id
    if z.text>=cart:archive("a/0/0/3").count then issue("missing text bank",where.." text="..z.text) end
    if z.encounter then
      local context=where.." area="..z.encounter
      add("encounter references")
      if z.encounter>=cart:archive("a/1/2/6").count then issue("missing encounter",context)
      elseif not areas[z.encounter] then
        areas[z.encounter]=true
        guard("unknown encounter format",context,function()
          encounter(Binary.reader(cart:member("a/1/2/6",z.encounter)),cart,issue,context)
          add("encounter tables")
        end)
      end
    end
    for i=0,z.warpCount-1 do
      local w=z.warps[i]
      local context=("%s warp=%d (%d,%d) -> %d:%d"):format(where,i,w.x,w.y,w.zone,w.anchor)
      add("warp references")
      guard("unknown warp format",context,function()
        if w.zone==65535 and w.anchor==65535 then add("scripted anchors") return end
        local landing,err=field:warp(p,w.zone,w.anchor)
        if guarded(field,z,i,w,err) then add("guarded doors") return end
        if not landing and not alternate(field,p,w) then issue(err or "unsupported rail map",context.." ["..explain(field,p,w).."]")
        else add("static landings") end
      end)
    end
    local script=where.." script="..z.script
    local count
    guard("unknown script format",script,function()
      local r=Binary.reader(cart:member("a/0/5/7",z.script))
      local offsets,base=entries(r)
      count=#offsets
      add("local entries",count)
      walk(r,base,offsets,issue,script,ref,z.id,z.script,add)
    end)
    local function check(id,source,obj)
      local context=script.." "..source.." entry="..id
      add("event references")
      if id>=3000 and id<4000 or id>=5000 and id<6000 then
        ref("trainer",id%1000,context)
      elseif id>=2000 then
        if obj and native(z,obj) then add("native events") else common(id,context) end
      elseif not count or id<1 or id>count then
        issue("missing local event",context)
      end
    end
    for _,objects in ipairs({z.signs,z.list,z.triggers}) do
      for _,obj in ipairs(objects) do check(obj.script,(obj.kind or "trigger").." "..obj.id,obj) end
    end
    guard("unknown hook format",where.." init="..z.init,function()
      hooks(Binary.reader(cart:member("a/0/5/7",z.init)),check)
    end)
  end
  for id=0,field.zoneCount-1 do
    local z=field:zone(field:mapName(id))
    if z then add("zones"); zone(z)
    else issue("unknown zone format","zone="..id.." "..tostring(field.lastError)) end
  end
  return out
end

return Coverage
