-- What the item data says about using an item in battle.
local ItemList = require("src.core.game4.ItemList")
local DSMechanics = require("src.mods.DSMechanics")
local Inventory = require("src.core.game4.Inventory")
local Medicine = {}
local floor = math.floor

local function data(cart,id)
  return ItemList.data(cart,id)
end

-- Which of the four lists an item is in: 1 is for HP and PP, 2 for Balls, 3
-- for status and 4 for the rest. Only Full Restore is in two of them.
local bits = {{4,16},{1},{8},{2}}
local function native(cart,id,list)
  if not Inventory.pocket(id) then return false end
  local pockets = floor(data(cart,id):byte(10)/8)
  for _,bit in ipairs(bits[list] or {}) do
    if floor(pockets/bit)%2==1 then return true end
  end
  return false
end

function Medicine.listed(cart,id,list)
  local own=DSMechanics.listed(id,list,function(other) return native(cart,id,other) end)
  if own~=nil then return own end
  return native(cart,id,list)
end

-- What an item heals besides HP, and how many of those there are. The last
-- numbers are the messages: on the field and, for one that isn't there, on
-- the party's screen.
local order = {{"sleep",1210,92},{"poison",1207,83},{"burn",1209,85},{"freeze",1211,86},
  {"paralyze",1208,84},{"confusion",1212,90},{"love",1213,91}}
function Medicine.heals(cart,id)
  local byte,heals,n,last = data(cart,id):byte(15),{},0,nil
  for i,row in ipairs(order) do
    if floor(byte/2^(i-1))%2==1 then heals[row[1]],n,last=true,n+1,row end
  end
  return heals,n==1 and last[2] or 1229,n==1 and last[3] or 89
end

function Medicine.restoresHP(cart,id) return floor(data(cart,id):byte(20)/4)%2==1 end

-- The three flutes are never used up.
function Medicine.lasts(id) id=ItemList.base(id) return id>=65 and id<=67 end

return Medicine
