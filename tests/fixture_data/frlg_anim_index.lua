local root = "data/generated/gba/native/"
local index = { "return { pairs = {" }
local files = {}
for _, name in ipairs({ "celadon_fountain", "silph_fountain", "ember_steam", "vermilion_beam", "celadon_gym_flowers" }) do
  local file = "anim_" .. name .. ".idx"
  index[#index + 1] = ("fixture_%s = { name = %q, file = %q },"):format(name, name, file)
  files[root .. "fixture_" .. name .. "/anim_manifest.lua"] = true
  files[root .. "fixture_" .. name .. "/" .. file] = true
end
index[#index + 1] = "} }"

return { path = root .. "anim_index.lua", text = table.concat(index, "\n"), files = files }
