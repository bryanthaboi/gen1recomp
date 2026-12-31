-- A cartridge that holds only the given move scripts: lists of commands,
-- one list for each version of a move.
local function u16(v) v=v%65536 return string.char(v%256,math.floor(v/256)) end
local function u32(v) v=v%4294967296 return u16(v%65536)..u16(math.floor(v/65536)) end

local function encode(versions)
  local head,body=u32(#versions),""
  local base=4+#versions*0x38
  for _,list in ipairs(versions) do
    head=head..u32(base+#body):rep(14)
    for _,c in ipairs(list) do
      body=body..u16(c[1])
      for i=2,#c do body=body..u32(c[i]) end
    end
  end
  return head..body
end

return function(scripts)
  local members={}
  for id,versions in pairs(scripts) do members[id]=encode(versions) end
  return {archive=function() return {count=600} end,
    member=function(_,path,id)
      assert(path=="a/0/6/6","unexpected archive "..path)
      return assert(members[id],"no script "..id)
    end}
end
