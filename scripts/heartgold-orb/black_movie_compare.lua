-- Compare unscaled 256x384 melonDS captures with English Black's native
-- opening decoder. Requires LuaJIT and ffmpeg on PATH, no LÖVE guest.
-- Match by content because the emulator can advance at a variable rate.
local usage = [[
Usage: BLACK_ROM="/path/to/Black.nds" luajit scripts/heartgold-orb/black_movie_compare.lua PROJECT CAPTURES [FIRST LAST]
Example: BLACK_ROM="$HOME/Black.nds" luajit scripts/heartgold-orb/black_movie_compare.lua . ./out/reference

CAPTURES contains s012.png through s084.png by default. FIRST and LAST
override this inclusive range. TSV output gives the first exact match's
zero-based ROM frame and its 60 Hz tick from the start of the opening.
Blank captures have no unique position. This checks pixels, not timing.
]]
if arg[1]=="--help" then io.write(usage) os.exit(0) end
local project, directory = arg[1], arg[2]
local first, last = tonumber(arg[3] or 12), tonumber(arg[4] or 84)
local rom = os.getenv("BLACK_ROM")
if not rom or rom=="" or (#arg~=2 and #arg~=4) or not first or not last
    or first<0 or last<first or first%1~=0 or last%1~=0 then
  io.stderr:write(usage)
  os.exit(2)
end
package.path = project.."/?.lua;"..package.path
local Cart = require("src.import.gen5.Cart")
local Movie = require("src.core.game5.opening.Movie")
local Opening = require("src.core.game5.Opening")

local function filename(i) return ("s%03d.png"):format(i) end
local function captures()
  -- Reject gaps and rescaled images before ffmpeg can skip or resample one.
  local header = "\137PNG\r\n\26\n\0\0\0\13IHDR\0\0\1\0\0\0\1\128"
  for i=first,last do
    local path = directory.."/"..filename(i)
    local f = assert(io.open(path,"rb"))
    local actual = f:read(#header)
    f:close()
    assert(actual==header,"Expected a 256x384 PNG: "..path)
  end
  local pattern = directory:gsub("%%","%%%%").."/s%03d.png"
  local quoted = "'"..pattern:gsub("'","'\\''").."'"
  local command = "ffmpeg -nostdin -v error -xerror -f image2 -start_number %d -start_number_range 1"
    .." -i %s -frames:v %d -f rawvideo -pix_fmt rgba -"
  return assert(io.popen(command:format(first,quoted,last-first+1),"r"))
end

-- Sample the common interior of the tall and letterboxed clips. Keep
-- every candidate sharing a key, including repeated frames and fades.
local function fingerprint(rgba,height)
  local samples = {}
  local offset = (192-height)/2
  for y=13,178,7 do
    for x=4,251,9 do
      local p = ((y-offset)*256+x)*4+1
      samples[#samples+1] = rgba:sub(p,p+3)
    end
  end
  return table.concat(samples)
end

local function indexFrames(movie)
  local buckets, total = {},0
  local start = math.floor((Opening.duration-Movie.duration)*60+0.5)
  local prevClip, prevIndex
  for tick=0,math.floor(Movie.duration*60+0.5)-1 do
    local clip,index = Movie.at(tick/60)
    if index and (clip~=prevClip or index~=prevIndex) then
      local key = fingerprint(movie:decode(clip,index),clip.height)
      local bucket = buckets[key] or {}
      bucket[#bucket+1] = {clip=clip,index=index,tick=start+tick}
      buckets[key] = bucket
      total = total+1
    end
    prevClip,prevIndex = clip,index
  end
  assert(total==995,"Expected 995 decoded movie frames, got "..total)
  return buckets
end

local black = string.rep("\0\0\0\255",256*192)
local function match(movie,buckets,rgba)
  local candidates = buckets[fingerprint(rgba,192)]
  if not candidates then return end
  for _,frame in ipairs(candidates) do
    local image = movie:decode(frame.clip,frame.index)
    local border = black:sub(1,(#black-#image)/2)
    -- Require exact RGBA equality across both LCDs, including borders.
    if rgba==border..image..border..black then return frame end
  end
end

local f = assert(io.open(rom,"rb"))
local movie = Movie.new(Cart.open(assert(f:read("*a"))))
f:close()
local buckets = indexFrames(movie)
local stream = captures()
local matched, blank, failed = 0,0,0
local allBlack = black..black
print("capture\tarchive\tframe_zero_based\topening_tick\tresult")
for i=first,last do
  local rgba = stream:read(#allBlack)
  assert(rgba and #rgba==#allBlack,"Incomplete ffmpeg output for "..filename(i))
  local frame = match(movie,buckets,rgba)
  if not frame then
    print(filename(i).."\t\t\t\tMISMATCH")
    failed = failed+1
  elseif rgba==allBlack then
    print(filename(i).."\t\t\t\tBLANK")
    blank = blank+1
  else
    print(("%s\t%s\t%d\t%d\tMATCH"):format(filename(i),frame.clip.path,frame.index,frame.tick))
    matched = matched+1
  end
end
assert(stream:close(),"ffmpeg failed")
io.stderr:write(("%d/%d exact matches (%d nonblank, %d blank), %d mismatches\n")
  :format(matched+blank,last-first+1,matched,blank,failed))
if failed>0 then os.exit(1) end
