-- Prepared resource check only. No script execution, player state or saves.
local T = require("tests.harness").suite("Black first credits resources")
local Cart = require("src.import.gen5.Cart")
local Credits = require("src.core.game5.Credits")
local function rejected(cart,label)
  local result,reason = Credits.load(cart)
  T.check(not result and reason==Credits.missing,label)
end
rejected(Cart.new(function() return nil end),"missing staff roll requests re-import")
local path=os.getenv("BLACK_ROM")
if path and path~="" then
  local file=assert(io.open(path,"rb"))
  local cart=Cart.open(file:read("*a"))
  file:close()
  local data=assert(Credits.load(cart))
  local rows=data.rows
  local n,paired,cameras=0,0,0
  local durations={600,900,700,600,300,20}
  local text=require("src.core.game5.Text").new(cart)
  local valid=true
  for i=0,431 do
    local row=rows[i]
    if row.text then
      local font=data.fonts[row.font]
      valid=valid and row.id==n and row.text==text:get(177,n) and data.colors[row.color]~=nil
        and font:width(row.text)<=256
      n=n+1
      if row.value==0 then paired=paired+1 end
    elseif row.op==9 then
      cameras=cameras+1
      T.check(row.param==cameras and row.value==durations[cameras],"camera queue "..cameras)
    end
  end
  T.check(valid and n==345 and paired==13,"all bank references and paired lines")
  T.check(rows[0].op==1 and rows[0].value==80 and rows[0].align=="center" and rows[0].x==128,
    "initial page")
  T.check(rows[18].op==3 and rows[133].op==7 and rows[427].op==4,"scroll and background controls")
  T.check(rows[424].op==10 and rows[424+rows[424].param].id==343 and rows[429].op==5,
    "indirect text beyond stop")
  local raw=cart:archive("credits_tables")
  local r=require("src.import.gen5.Binary").reader(raw.member(0))
  for i=0,6 do
    local c=data.cameras[i]
    for j=1,3 do
      local pos=i*24+(j-1)*4
      T.check(c.eye[j]*4096==r.s32(pos) and c.target[j]*4096==r.s32(pos+12),"camera axis "..i.."/"..j)
    end
  end
  T.check(data.model.count==29 and data.joints.frames==240 and data.pattern.frames==240,
    "Black staff roll model and motion")
  T.eq(data.demo.camera.size,8672,"scene 7 camera")
  for i,count in ipairs({32,18,7}) do
    local obj=data.demo.objects[i]
    T.check(obj.model.count==count and obj.joints.frames==361 and obj.color.frames==361
      and obj.uv.frames==361 and (i~=2 or obj.pattern.frames==361),"scene 7 object "..i)
  end
  local archive=require("src.core.game5.audio.Archive").new(cart:readSound())
  T.check(data.music==1016 and #archive:sequence(data.music)>0,"credits music")
  local function changed(name,id,mutate)
    local proxy={}
    function proxy:archive(key)
      local source=cart:archive(key)
      if key~=name then return source end
      return {count=source.count,member=function(index)
        local bytes=source.member(index)
        if index==id then return mutate(bytes) end
        return bytes
      end}
    end
    function proxy:member(key,index) return self:archive(key).member(index) end
    return proxy
  end
  local function short(s) return s:sub(1,-2) end
  rejected(changed("a/2/2/0",1,function(s) return s:sub(1,6).."\255"..s:sub(8) end),"unknown timeline command")
  rejected(changed("a/2/2/0",1,function(s) return s:sub(1,424*16+7).."\255"..s:sub(424*16+9) end),
    "bad indirect row")
  rejected(changed("credits_tables",0,short),"short camera table")
  rejected(changed("a/1/6/0",45,short),"damaged interlude camera")
  rejected(changed("a/2/2/0",5,short),"damaged final screen")
end
T.finish()
