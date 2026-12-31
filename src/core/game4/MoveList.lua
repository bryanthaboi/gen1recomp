-- The moves of this session: the cartridge's, and those that mods added with
-- moves:register. An added one has no files, so its look, and what its record
-- leaves out, come from the move it names as its base.
local MoveList = {LAST=467,FIRST=468,MAX=9999}
-- added[number] is the base's number.
local added = {}

function MoveList.reset() for number in pairs(added) do added[number]=nil end end
function MoveList.add(number,base) added[number]=base end
function MoveList.added(number) return added[number]~=nil end
function MoveList.base(number) return added[number] or number end

function MoveList.known(number)
  return type(number)=="number" and number%1==0 and (number>=1 and number<=MoveList.LAST or added[number]~=nil)
end

-- One that a save may have, also while its mod is off.
function MoveList.stored(number)
  return type(number)=="number" and number%1==0 and number>=1 and number<=MoveList.MAX
end

function MoveList.list()
  local out={}
  for number in pairs(added) do out[#out+1]=number end
  table.sort(out)
  return out
end

-- The archives and message banks with one entry for each move.
local members={["a/0/1/1"]=true,["a/0/1/0"]=true}
function MoveList.member(path,index) return members[path] and added[index] or index end
function MoveList.line(bank,index) return bank>=749 and bank<=751 and added[index] or index end

-- What a species learns by level: {level,move} in order. An entry has 9 bits
-- for the move. A larger number follows an entry for move 0.
function MoveList.learned(cart,species)
  local data,out,at=cart:member("a/0/3/3",species),{},1
  while at<#data do
    local low,high=data:byte(at,at+1)
    local entry=low+high*256
    if entry==65535 then break end
    local move=entry%512
    if move==0 and at+3<=#data then
      at=at+2
      low,high=data:byte(at,at+1)
      move=low+high*256
    end
    out[#out+1]={math.floor(entry/512),move}
    at=at+2
  end
  return out
end

-- Takes out the moves whose mod is off, as the other games do on loading.
function MoveList.drop(mon)
  if type(mon)~="table" or type(mon.moves)~="table" then return end
  local gone=false
  for i=#mon.moves,1,-1 do
    local id=mon.moves[i]
    if MoveList.stored(id) and not MoveList.known(id) then
      table.remove(mon.moves,i)
      gone=true
      for _,key in ipairs({"pp","ppUps"}) do if type(mon[key])=="table" then mon[key][tostring(id)]=nil end end
    end
  end
  if gone and #mon.moves==0 then mon.moves[1]=33 end -- Tackle
end

return MoveList
