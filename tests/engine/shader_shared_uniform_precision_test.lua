package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
love = love or require("tests.love_stub")
local Sources = require("tests.gles.sources")
local check = T.check

local function stage(source, name)
  local out, open = {}, { true }
  for line in (source:gsub("//[^\n]*", ""):gsub("/%*.-%*/", "") .. "\n"):gmatch("([^\n]*)\n") do
    local word, rest = line:match("^%s*#%s*(%a+)%s*(.-)%s*$")
    local top = open[#open]
    if word == "ifdef" then
      open[#open + 1] = top and (rest == name or rest ~= "VERTEX" and rest ~= "PIXEL")
    elseif word == "ifndef" then
      open[#open + 1] = top and rest ~= name
    elseif word == "if" then
      open[#open + 1] = top
    elseif word == "else" then
      open[#open] = open[#open - 1] and not top
    elseif word == "endif" then
      open[#open] = nil
    elseif top and not word then
      out[#out + 1] = line
    end
  end
  return table.concat(out, "\n")
end

local plain = { float = true, int = true, uint = true }
for size = 2, 4 do
  for _, kind in ipairs({ "vec", "ivec", "uvec", "mat" }) do plain[kind .. size] = true end
end

local function uniforms(source)
  local out = {}
  for _, word in ipairs({ "uniform", "extern" }) do
    for declaration in (";" .. source):gmatch("%f[%w_]" .. word .. "%s+([^;]+);") do
      local kind, names = declaration:match("^([%w_]+)%s+(.+)$")
      local bare = plain[kind]
      if not bare then names = names and names:gsub("^[%w_]+%s+", "", names:find("^[%w_]+%s+[%w_]") and 1 or 0) end
      for found in (names or ""):gsub("%b[]", ""):gmatch("[%a_][%w_]*") do out[found] = bare and kind or false end
    end
  end
  return out
end

local function shared(first, second)
  local vertex, pixel = {}, {}
  for _, source in ipairs({ first, second }) do
    if source:find("vec4%s+position%s*%(") or source:find("void%s+vertexmain") then vertex = uniforms(stage(source, "VERTEX")) end
    if source:find("vec4%s+effect%s*%(") or source:find("void%s+effect") then pixel = uniforms(stage(source, "PIXEL")) end
  end
  local found = {}
  for name, kind in pairs(vertex) do
    if kind and pixel[name] then found[#found + 1] = kind .. " " .. name end
  end
  table.sort(found)
  return table.concat(found, ", ")
end

local body = "\n#ifdef VERTEX\nuniform float a;\nvec4 position(mat4 m, vec4 v) { return m*v; }\n#endif\n"
  .. "#ifdef PIXEL\nuniform float b;\nvec4 effect(vec4 c, Image i, vec2 u, vec2 p) { return c; }\n#endif\n"
check(shared("uniform int pass;" .. body) == "int pass", "a bare uniform of both stages is found")
check(shared("uniform highp int pass;" .. body) == "", "a uniform with a precision passes")
check(shared("uniform bool pass;" .. body) == "", "a bool has no precision")
check(shared("extern vec2 size[4], at;" .. body) == "vec2 at, vec2 size", "arrays and lists are read")

local count, seen = 0, {}
Sources.each("./", function(where, first, second)
  count = count + 1
  local found = shared(first, second)
  if found == "" or seen[where] then return end
  seen[where] = true
  check(false, ("%s: both stages share %s without a precision, which OpenGL ES refuses to link"):format(where, found))
end)
check(count >= 100, "the sweep found the shaders (" .. count .. ")")

T.finish("shader_shared_uniform_precision")
