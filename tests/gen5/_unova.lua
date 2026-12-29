-- The edition a shared Unova save test runs as. The archives a save needs are the same in both cartridges, so
-- White's rules can be checked with a Black dump.
local Unova={version=UNOVA_EDITION or "black"}
Unova.label=Unova.version=="white" and "White" or "Black"
Unova.number=Unova.version=="white" and 20 or 21
function Unova.cart()
  local own=os.getenv(Unova.version:upper().."_ROM")
  local path=own or os.getenv("BLACK_ROM")
  if not path then return end
  local f=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(f:read("*a"),own and Unova.version or "black")
  f:close()
  cart.version=Unova.version
  return cart
end
return Unova
