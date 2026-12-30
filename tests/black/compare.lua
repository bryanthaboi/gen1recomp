-- Compare a melonDS capture with one real frame of a moving scene.
-- Optional BLACK_REFERENCE points to 256x384 RGBA (ffmpeg -v error -i
-- reference.png -f rawvideo -pix_fmt rgba reference.rgba). Compare both
-- displays at the same instant, ignoring only the LCD's unused alpha.
local ffi = require("ffi")
local function measure(p,ref)
  local error,matched=0,0
  for i=0,c.BLACK_SCREEN-1,4 do
    local v=math.abs(p[i]-ref[i])+math.abs(p[i+1]-ref[i+1])+math.abs(p[i+2]-ref[i+2])
    error=error+v
    if v==0 then matched=matched+1 end
  end
  return error/(256*192*3),100*matched/(256*192)
end
return function(count,label)
  local path=os.getenv("BLACK_REFERENCE")
  if not path then return end
  local file=assert(io.open(path,"rb"))
  local data=file:read("*a")
  file:close()
  assert(#data==2*c.BLACK_SCREEN,"expected two stacked RGBA screens")
  local ref=ffi.new("uint8_t[?]",#data)
  ffi.copy(ref,data,#data)
  local best=math.huge
  local info
  local name=label.."-closest"
  local pair=wantsImage(name) and ffi.new("uint8_t[?]",2*c.BLACK_SCREEN)
  for i=1,count do
    T(0,c.BLACK_VIDEO)
    local top,mt=measure(core.top,ref)
    local bottom,mb=measure(core.bottom,ref+c.BLACK_SCREEN)
    if top+bottom<best then
      best=top+bottom
      info=("offset +%d, matched RGB pixels %.3f%% / %.3f%%, MAE %.3f / %.3f"):format(i,mt,mb,top,bottom)
      if pair then
        ffi.copy(pair,core.top,c.BLACK_SCREEN)
        ffi.copy(pair+c.BLACK_SCREEN,core.bottom,c.BLACK_SCREEN)
      end
    end
  end
  if pair and info then snapshot(name,pair,pair+c.BLACK_SCREEN) end
  print(label,info)
end
