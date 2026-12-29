-- Isolated tests only. No player saves or cartridge records.
local ffi=require('ffi')
local function little(v,n)
  local buf={}
  for i=1,n do buf[i]=string.char(v%256) v=math.floor(v/256) end
  return table.concat(buf)
end

-- An artificial decoded box slot. Use the actual species curve in GUI tests.
local function fixture(species,pid,fateful,move,origin,experience)
  local b=ffi.new("uint8_t[136]")
  local function at(off,v,n) ffi.copy(b+off,little(v,n),n) end
  at(0,pid,4)
  at(8,species,2)
  at(12,1234,4)
  at(16,experience or 125001,4)
  b[21],b[23]=30,2
  b[24],b[27],b[30],b[33]=128,200,40,47
  at(36,0x8000001,4)
  at(40,move,2)
  at(42,105,2)
  b[52]=2
  at(56,0x8000001f,4)
  at(60,0x92345678,4)
  b[64]=fateful and 1 or 0
  at(72,0x12b,2)
  at(74,0x188,2)
  at(76,65535,2)
  b[95]=origin or 7
  at(96,0x90001,4)
  at(104,0x13e,2)
  at(106,0x12f,2)
  at(108,65535,2)
  b[131],b[132],b[134]=4,128,16
  local sum=0
  for i=8,134,2 do sum=sum+b[i]+256*b[i+1] end
  at(6,sum,2)
  return ffi.string(b,136)
end
return {little=little,box=fixture}
