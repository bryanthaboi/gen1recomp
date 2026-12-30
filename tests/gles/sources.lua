local Sources = {}

local function tokens(text)
  local out, at, line = {}, 1, 1
  local function push(kind, value) out[#out + 1] = { kind = kind, value = value, line = line } end
  while at <= #text do
    local c = text:sub(at, at)
    local stop, _
    if text:find("^%s", at) then
      stop = at
    elseif text:find("^%-%-", at) then
      local _, open, eq = text:find("^%-%-%[(=*)%[", at)
      if open then
        _, stop = text:find("]" .. eq .. "]", open + 1, true)
      else
        stop = (text:find("\n", at, true) or #text + 1) - 1
      end
    elseif text:find("^%[=*%[", at) then
      local _, open, eq = text:find("^%[(=*)%[", at)
      local first
      first, stop = text:find("]" .. eq .. "]", open + 1, true)
      push("string", (text:sub(open + 1, first - 1):gsub("^\n", "")))
    elseif c == '"' or c == "'" then
      stop = at + 1
      while text:sub(stop, stop) ~= c do
        stop = stop + (text:sub(stop, stop) == "\\" and 2 or 1)
      end
      push("string", assert((loadstring or load)("return " .. text:sub(at, stop)))())
    elseif text:find("^[%a_]", at) then
      _, stop = text:find("^[%w_]+", at)
      push("name", text:sub(at, stop))
    elseif text:find("^%.%.%.?", at) then
      _, stop = text:find("^%.%.%.?", at)
      push(text:sub(at, stop), text:sub(at, stop))
    elseif text:find("^%d", at) then
      _, stop = text:find("^[%w%.]+", at)
      push("number", text:sub(at, stop))
    else
      stop = at
      push(c, c)
    end
    stop = stop or #text
    for _ in text:sub(at, stop):gmatch("\n") do line = line + 1 end
    at = stop + 1
  end
  return out
end

local expression

local function term(list, at, known)
  local token = list[at]
  if not token then return nil, at end
  if token.kind == "string" then return { token.value }, at + 1 end
  if token.kind == "(" then
    local value, after = expression(list, at + 1, known)
    if value and list[after] and list[after].kind == ")" then return value, after + 1 end
    return nil, at
  end
  if token.kind ~= "name" then return nil, at end
  local path = token.value
  at = at + 1
  while list[at] and list[at].kind == "." and list[at + 1].kind == "name" do
    path = path .. "." .. list[at + 1].value
    at = at + 2
  end
  local index = list[at] and list[at].kind
  if index == "[" then
    path, at = path .. "[]", at + 3
  elseif index == "(" or index == ":" then
    return nil, at
  end
  return known[path], at
end

local function joined(list, at, known)
  local value, after = term(list, at, known)
  while value and list[after] and list[after].kind == ".." do
    local more
    more, after = term(list, after + 1, known)
    if not more then return nil, after end
    local all = {}
    for _, left in ipairs(value) do
      for _, right in ipairs(more) do all[#all + 1] = left .. right end
    end
    value = all
  end
  return value, after
end

function expression(list, at, known)
  local token = list[at]
  if token and token.kind == "name" and list[at + 1] and list[at + 1].value == "and" then
    at = at + 2
  end
  local value, after = joined(list, at, known)
  while value and list[after] and list[after].value == "or" do
    local more
    more, after = joined(list, after + 1, known)
    if not more then return value, after end
    local all = {}
    for _, text in ipairs(value) do all[#all + 1] = text end
    for _, text in ipairs(more) do all[#all + 1] = text end
    value = all
  end
  return value, after
end

local function strings(list, known)
  for at = 1, #list - 2 do
    if list[at].kind == "name" and list[at + 1].kind == "=" and list[at + 2].kind ~= "="
        and (at == 1 or list[at - 1].kind ~= ".") then
      local value = expression(list, at + 2, known)
      if value then known[list[at].value] = value end
      if list[at + 2].kind == "{" then
        local inner, all = at + 3, {}
        while list[inner + 1] and list[inner].kind == "name" and list[inner + 1].kind == "=" do
          local more
          more, inner = expression(list, inner + 2, known)
          if not more then break end
          for _, text in ipairs(more) do all[#all + 1] = text end
          if list[inner].kind == "," then inner = inner + 1 end
        end
        if #all > 0 then known[list[at].value .. "[]"] = all end
      end
    end
  end
end

function Sources.calls(text, name)
  local known = { ["VoidFill.dissolve"] = { require("src.core.ds.VoidFill").dissolve } }
  local list, calls = tokens(text), {}
  strings(list, known)
  for at = 1, #list - 1 do
    if list[at].kind == "name" and list[at].value == name
        and not (list[at - 1] and list[at - 1].value == "function") then
      local open = list[at + 1].kind
      if open == "(" or open == "," then
        local call = { line = list[at].line }
        local after
        call.first, after = expression(list, at + 2, known)
        if not call.first then
          after = at + 3
        end
        if list[after] and list[after].kind == "," then
          call.second = expression(list, after + 1, known)
          call.partial = not call.second
        end
        calls[#calls + 1] = call
      end
    end
  end
  return calls
end

local function shading(where, projection, visit)
  local canvas = setmetatable({}, { __index = function() return function() end end })
  for _, targets in ipairs({ 1, 4 }) do
    require("src.core.game4.field.Shading").new({
      newShader = function(source) visit(where, source) return canvas end,
      newCanvas = function() return canvas end,
      getSystemLimits = function() return { multicanvas = targets } end,
      getSupported = function() return {} end,
    }, projection)
  end
end

local function pairsOf(where, first, second, visit)
  for _, a in ipairs(first) do
    for _, b in ipairs(second or { false }) do visit(where, a, b or nil) end
  end
end

local special = {
  ["src/render/ShaderFX.lua"] = function() end,
  ["src/core/game4/field/Shading.lua"] = function() end,
  ["src/core/game3/battle/anim_port/g2_pret.lua"] = function(path, text, visit)
    local calls = Sources.calls(text, "shader")
    assert(#calls > 0, path)
    for _, call in ipairs(calls) do
      pairsOf(path .. ":" .. call.line, assert(call.second, path), nil, visit)
    end
  end,
  ["src/render/Renderer.lua"] = function(path, _, visit)
    local graphics, source = love.graphics, nil
    love.graphics = setmetatable({ newShader = function(text) source = text error("seen") end },
      { __index = graphics })
    pcall(require("src.render.Renderer").occludeUprightActors, { tiltMesh = function() return true end })
    love.graphics = graphics
    assert(source, path)
    visit(path, source)
  end,
}

function Sources.each(root, visit)
  local paths, projections = {}, 0
  local list = assert(io.popen('cd "' .. root .. '" && find main.lua src -name "*.lua" | sort'))
  for path in list:lines() do paths[#paths + 1] = path end
  list:close()
  for _, path in ipairs(paths) do
    local file = assert(io.open(root .. path, "rb"))
    local text = file:read("*a")
    file:close()
    if text:find("newShader", 1, true) then
      local dynamic
      for _, call in ipairs(Sources.calls(text, "newShader")) do
        local where = path .. ":" .. call.line
        if call.first and not call.partial then
          pairsOf(where, call.first, call.second, visit)
        else
          dynamic = assert(special[path], where .. ": this shader's source could not be read")
        end
      end
      if dynamic then dynamic(path, text, visit) end
    end
    if text:find("%f[%w_]Shading%.%a+%(") and path ~= "src/core/game4/field/Shading.lua" then
      for _, token in ipairs(tokens(text)) do
        if token.kind == "string" and token.value:find("vec4 position(", 1, true)
            and not token.value:find("vec4 effect(", 1, true) then
          projections = projections + 1
          shading(path .. ":" .. token.line, token.value, visit)
        end
      end
    end
  end
  assert(projections >= 5, "only " .. projections .. " projections of Shading were found")
end

return Sources
