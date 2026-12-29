-- Shared field suites use SOULSILVER_ROM when set, HEARTGOLD_ROM otherwise.
-- Keep the choice on the cart so each suite can run with the launcher idle.
local Cart = require("src.import.gen4.Cart")
local silver = os.getenv("SOULSILVER_ROM")
local version = silver and silver ~= "" and "soulsilver" or "heartgold"
local Johto = {label = Cart.labelFor(version), version = version}

function Johto.open()
  local path = os.getenv(version:upper() .. "_ROM")
  if not path or path == "" then return end
  local file = assert(io.open(path, "rb"))
  local data = file:read("*a")
  file:close()
  return Cart.open(data, version), data
end

return Johto
