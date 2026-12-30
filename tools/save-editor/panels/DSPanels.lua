local Theme = require("Theme")
local Form = require("Form")
local Touch = require("TouchEditor")
local Ops = require("Ops")
local D = require("DSOps")
local DS = require("src.box.DS")
local NATURES = require("src.box.Metadata").NATURES
local PAL = Theme.PAL

local P = {}
local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min
local SLOTS, GRID = 30, 6

local natures = {}
for i, name in ipairs(NATURES) do natures[i] = { i - 1, name } end
local SECTIONS = { { "main", "Main" }, { "stats", "Stats" }, { "moves", "Moves" }, { "more", "Origin" } }
local ONOFF = { { false, "No" }, { true, "Yes" } }

local function locked(S, Kit, x, y, w, h)
  if not S.dsError then return false end
  Kit.card(x, y, w, h)
  local pad = 20 * Kit.scale
  Kit.textWrapped("button", S.dsError, x + pad, y + pad, w - 2 * pad, PAL.heading)
  return true
end

local function scroller(S, Kit, key, x, y, w, h, body)
  local heights = S._dsHeights or {}
  S._dsHeights = heights
  local bar = 12 * Kit.scale
  S[key] = Kit.scrollPixels(x, y, w, h, S[key] or 0, heights[key] or 0)
  Kit.pushClip(x, y, w, h)
  heights[key] = body(x, y - S[key], w - bar)
  Kit.popClip()
  Kit.scrollbar(x + w - 6 * Kit.scale, y, 0, h, S[key], heights[key], h)
end

local function grid(Kit, cells, x, y, w, least)
  local s = Kit.scale
  local gapX, gapY = 20 * s, 16 * s
  local cols = w >= 2 * least * s + gapX and 2 or 1
  local cw = (w - (cols - 1) * gapX) / cols
  local cy = y
  for i = 1, #cells, cols do
    local tall = 0
    for c = 0, cols - 1 do
      if cells[i + c] then tall = max(tall, cells[i + c](x + c * (cw + gapX), cy, cw)) end
    end
    cy = cy + tall + gapY
  end
  return cy - y
end

local function draw(Kit, image, quad, w, h, x, y, size)
  if not image or not love.graphics.draw then return end
  local scale = min(size / w, size / h)
  love.graphics.setColor(1, 1, 1, 1)
  local dx, dy = x + (size - w * scale) / 2, y + (size - h * scale) / 2
  if quad then love.graphics.draw(image, quad, dx, dy, 0, scale, scale)
  else love.graphics.draw(image, dx, dy, 0, scale, scale) end
end

local function front(S, Kit, mon, x, y, size)
  local picture = D.picture(S, mon)
  if picture.front then draw(Kit, picture.front, nil, picture.front:getWidth(), picture.front:getHeight(), x, y, size) end
end

local function icon(S, Kit, mon, x, y, size)
  local picture = D.picture(S, mon)
  if not picture.icon then return end
  if rawget(picture, "quad") == nil then
    picture.quad = love.graphics.newQuad and love.graphics.newQuad(0, 0, picture.iconW, picture.iconH,
      picture.icon:getWidth(), picture.icon:getHeight()) or false
  end
  draw(Kit, picture.icon, picture.quad, picture.iconW, picture.iconH, x, y, size)
end

local function field(S, Kit, key, title, value, x, y, w, apply)
  local s, row = Kit.scale, Kit.controlH()
  local cy = y + Form.label(Kit, title, x, y, w)
  local setW = max(row, 72 * s)
  local function submit(text)
    if apply(text) then S.drafts[key] = nil end
  end
  S.drafts[key] = Kit.textfield("ds-" .. key, x, cy, w - setW - 8 * s, row, S.drafts[key] or value, "", { onSubmit = submit })
  if Kit.button(x + w - setW, cy, setW, row, "Set", { font = "small" }) then
    submit(S.drafts[key])
    Kit.blur()
  end
  return cy + row - y
end

local function picker(S, Kit, id, title, value, options, apply)
  return function(x, y, w)
    local cy = y + Form.label(Kit, title, x, y, w)
    return cy + Form.select(S, Kit, "ds-" .. id, title, value, options, x, cy, w, apply) - y
  end
end

local function number(S, Kit, id, title, value, lo, hi, apply, remaining)
  return function(x, y, w)
    return Form.numberRow(S, Kit, "ds-" .. id, title, value, { lo = lo, hi = hi, remaining = remaining }, x, y, w, apply)
  end
end

local function segments(Kit, id, title, options, value, apply)
  return function(x, y, w)
    local row = Kit.controlH()
    local cy = y + Form.label(Kit, title, x, y, w)
    Form.segmented(Kit, "ds-" .. id, options, value, x, cy, w, row, apply)
    return cy + row - y
  end
end

local function fact(Kit, title, value)
  return function(x, y, w)
    local cy = y + Form.label(Kit, title, x, y, w)
    return cy + Kit.textWrapped("button", tostring(value), x, cy, w, PAL.heading) - y
  end
end

local function chips(Kit, title, list, least, active, toggle)
  return function(x, y, w)
    local s, row, gap = Kit.scale, Kit.controlH(), 8 * Kit.scale
    local cy = y + Form.label(Kit, title, x, y, w)
    local cols = max(1, floor((w + gap) / (least * s + gap)))
    local cw = (w - (cols - 1) * gap) / cols
    for i, item in ipairs(list) do
      local col, line = (i - 1) % cols, floor((i - 1) / cols)
      if Kit.chip(x + col * (cw + gap), cy + line * (row + gap), cw, row, item[2], active(item[1])) then toggle(item[1]) end
    end
    return cy + ceil(#list / cols) * (row + gap) - gap - y
  end
end

local BODY = {}

function BODY.main(S, Kit, mon, facts, l, x, y, w)
  local cells = {}
  local function add(cell) cells[#cells + 1] = cell end
  if not mon.egg then
    add(function(cx, cy, cw)
      return field(S, Kit, "nickname", "Nickname (empty for none)", mon.nickname or "", cx, cy, cw,
        function(text) return D.setNickname(S, text) end)
    end)
  end
  add(picker(S, Kit, "species", "Species", facts.national, S.choices.species, function(v) D.setSpecies(S, v) end))
  if not mon.egg then
    add(number(S, Kit, "level", "Level", mon.level, 1, 100, function(v) D.setLevel(S, v) end))
    add(number(S, Kit, "exp", "Experience", l.exp, 0, l.maxExp, function(v) D.setExp(S, v) end))
  end
  add(picker(S, Kit, "nature", "Nature", facts.natureId, natures, function(v) D.setNature(S, v) end))
  add(picker(S, Kit, "ability", "Ability", l.slot, l.abilities, function(v) D.setAbility(S, v) end))
  if l.gendered then
    add(segments(Kit, "gender", "Gender", { { "Male", "Male" }, { "Female", "Female" } }, facts.gender,
      function(v) D.setGender(S, v == "Female" and 1 or 0) end))
  else
    add(fact(Kit, "Gender", facts.gender or "Genderless"))
  end
  add(segments(Kit, "shiny", "Shiny", ONOFF, facts.shiny, function(v) D.setShiny(S, v) end))
  if l.forms then add(picker(S, Kit, "form", "Form", mon.form or 0, l.forms, function(v) D.setForm(S, v) end)) end
  if not mon.egg then
    local held = mon.item ~= 0 and mon.item or nil
    if DS.isMail(D.game(S).generation, held) then add(fact(Kit, "Held item", facts.item))
    else add(picker(S, Kit, "item", "Held item", held or 0, S.choices.held, function(v) D.setItem(S, v) end)) end
    add(number(S, Kit, "friendship", "Friendship", facts.friendship, 0, 255, function(v) D.set(S, "friendship", v) end))
  end
  add(segments(Kit, "pokerus", "Pokérus", { { "none", "None" }, { "contagious", "Has it" }, { "cured", "Had it" } },
    D.pokerus(mon), function(v) D.setPokerus(S, v) end))
  add(chips(Kit, "Markings", D.MARKS, 104, function(mark) return floor((mon.markings or 0) / mark) % 2 == 1 end,
    function(mark) D.toggleMark(S, mark) end))
  return grid(Kit, cells, x, y, w, 300)
end

function BODY.stats(S, Kit, mon, facts, l, x, y, w)
  local cells = {}
  local values = { facts.hp, facts.attack, facts.defense, facts.speed, facts.spAtk, facts.spDef }
  local evs, sum = D.evs(mon)
  if S.sel.where == "party" and not mon.egg then
    cells[1] = number(S, Kit, "hp", "Current HP", mon.hp, 0, mon.maxHp, function(v) D.setHp(S, v) end)
    cells[2] = fact(Kit, "Status", mon.status and "Has a condition. Full heal removes it." or "Healthy")
  end
  for i, name in ipairs(D.STATS) do
    cells[#cells + 1] = number(S, Kit, "iv" .. i, name .. " IV  ·  stat " .. tostring(values[i]), l.ivs[i], 0, 31,
      function(v) D.setIv(S, i, v) end)
    cells[#cells + 1] = mon.egg and fact(Kit, name .. " EV", 0)
      or number(S, Kit, "ev" .. i, name .. " EV", evs[i], 0, 255, function(v) D.setEv(S, i, v) end, 510 - sum)
  end
  return grid(Kit, cells, x, y, w, 300)
end

function BODY.moves(S, Kit, _, facts, _, x, y, w)
  local cells = {}
  for slot = 1, min(4, #facts.moveDetails + 1) do
    local move = facts.moveDetails[slot]
    local options = S.choices.moves
    if move and #facts.moveDetails > 1 then
      options = { { 0, "Remove this move" } }
      for i, row in ipairs(S.choices.moves) do options[i + 1] = row end
    elseif not move then
      options = { { 0, "Empty" } }
      for i, row in ipairs(S.choices.moves) do options[i + 1] = row end
    end
    cells[#cells + 1] = picker(S, Kit, "move" .. slot, "Move " .. slot, move and move.id or 0, options, function(v)
      if v ~= 0 or move then D.setMove(S, slot, v ~= 0 and v or nil) end
    end)
    if move then
      cells[#cells + 1] = function(cx, cy, cw)
        local half = (cw - 14 * Kit.scale) / 2
        local a = number(S, Kit, "pp" .. slot, "PP", move.pp, 0, move.maxPP, function(v) D.setPP(S, slot, v) end)(cx, cy, half)
        local b = segments(Kit, "ups" .. slot, "PP Ups", { { 0, "0" }, { 1, "1" }, { 2, "2" }, { 3, "3" } }, move.ppUps,
          function(v) D.setPPUps(S, slot, v) end)(cx + half + 14 * Kit.scale, cy, half)
        return max(a, b)
      end
    end
  end
  return grid(Kit, cells, x, y, w, 300)
end

local LEAVES = { { 1, "Leaf A" }, { 2, "Leaf B" }, { 4, "Leaf C" }, { 8, "Leaf D" }, { 16, "Leaf E" }, { 32, "Crown" } }

function BODY.more(S, Kit, mon, facts, _, x, y, w)
  local four = D.gen4(S)
  local cells = {
    picker(S, Kit, "ball", "Ball", mon.ball or 4, S.choices.balls, function(v) D.set(S, "ball", v) end),
    fact(Kit, "Met at", facts.location or "Not known"),
    fact(Kit, "Trainer", (facts.trainer or S.save.name) .. "  ·  ID " .. ("%05d"):format(facts.trainerId or S.save.trainerId)),
    fact(Kit, "Personality number", ("%08X"):format(mon.pid or 0)),
  }
  if mon.metLevel and mon.metLevel > 0 and not mon.egg then
    cells[#cells + 1] = number(S, Kit, "met", "Met at level", mon.metLevel, 1, mon.level, function(v) D.set(S, "metLevel", v) end)
  end
  if four then
    for _, row in ipairs(D.CONTEST) do
      cells[#cells + 1] = number(S, Kit, row[1], row[2], mon[row[1]] or 0, 0, 255, function(v) D.set(S, row[1], v) end)
    end
    cells[#cells + 1] = chips(Kit, "Shiny Leaves", LEAVES, 104,
      function(mask) return floor((mon.shinyLeaves or 0) / mask) % 2 == 1 end,
      function(mask) D.set(S, "shinyLeaves", require("bit").bxor(mon.shinyLeaves or 0, mask)) end)
  end
  local used = grid(Kit, cells, x, y, w, 300)
  return used + chips(Kit, "Ribbons", D.ribbonList(S), 210,
    function(key) return mon.ribbons ~= nil and mon.ribbons[key] == true end,
    function(key) D.toggleRibbon(S, key) end)(x, y + used, w)
end

local function tools(S, mon)
  local out = {}
  local function add(label, fn, name, enabled, kind)
    out[#out + 1] = { label, fn, { icon = name, font = "small", enabled = enabled, kind = kind } }
  end
  local ref, box = S.sel, S.selectedBox or 1
  if ref.where == "party" then
    add("Up", function() D.shift(S, -1) end, "arrow-up", ref.index > 1)
    add("Down", function() D.shift(S, 1) end, "arrow-down", ref.index < #S.save.party)
    add("To Box " .. box, function() D.deposit(S, box) end, "upload")
  else
    add("To party", function() D.withdraw(S) end, "download", #S.save.party < 6)
    add("Move", function()
      S.dsMove, S.mobileInspector = ref, false
      Ops.say(S, "Pick the place to move it to", "info")
    end, "map-pin")
  end
  add("Copy", function() D.duplicate(S) end, "copy")
  if S.monSection == "stats" then
    add("Max IVs", function() D.maxIvs(S) end, "chevrons-up")
    if not mon.egg then add("Clear EVs", function() D.clearEvs(S) end, "x") end
  elseif S.monSection == "moves" then
    add("Fill PP", function() D.maxPP(S) end, "chevrons-up")
    add("Reset moves", function() D.learnset(S) end, "rotate-ccw")
  end
  if ref.where == "party" and not mon.egg then add("Full heal", function() D.heal(S) end, "heart") end
  add(Ops.armLabel(S, "ds-release", "Release"), function() D.release(S) end, "trash", true, "danger")
  return out
end

local function inspector(S, Kit, x, y, w, h, back)
  local s, row = Kit.scale, Kit.controlH()
  local pad = 18 * s
  Kit.card(x, y, w, h)
  local cx, inner = x + pad, w - 2 * pad
  local mon = D.mon(S)
  if not mon then
    Kit.textWrapped("button", "Select a Pokémon to edit it.", cx, y + pad, inner, PAL.muted)
    return
  end
  local facts, l = D.facts(S, mon), D.limits(S, mon)
  local section = S.monSection
  if not BODY[section] then section = "main" S.monSection = section end
  local size, cy = 72 * s, y + 12 * s
  if back then
    if Kit.iconButton(cx, cy + (size - row) / 2, row, row, "chevron-left", "Back", { kind = "ghost" }) then
      S.mobileInspector = false
    end
    cx, inner = cx + row + 8 * s, inner - row - 8 * s
  end
  front(S, Kit, mon, cx, cy, size)
  local tx, tw = cx + size + 14 * s, inner - size - 14 * s
  Kit.textBold("button", Kit.ellipsize("button", facts.name, tw), tx, cy + 12 * s, PAL.heading)
  local line = facts.egg and facts.species or ("%s  ·  Lv %d  ·  %s"):format(facts.species, mon.level, facts.nature or "")
  if facts.shiny then line = line .. "  ·  Shiny" end
  Kit.text("small", Kit.ellipsize("small", line, tw), tx, cy + 18 * s + Kit.textHeight("button"), PAL.muted)
  cx, inner = x + pad, w - 2 * pad
  cy = cy + size + 8 * s
  local function pick(value)
    S.monSection, S.inspectorScroll, S.valueEdit = value, 0, nil
  end
  if not Form.tabs(S, Kit, "monSection", SECTIONS, cx, cy, inner, row, pick) then
    Form.segmented(Kit, "ds-section", SECTIONS, section, cx, cy, inner, row, pick)
  end
  cy = cy + row + 12 * s
  local actions = tools(S, mon)
  local footH = Form.flowH(Kit, nil, actions, inner)
  local footY = y + h - 12 * s - footH
  scroller(S, Kit, "inspectorScroll", cx, cy, inner + pad - 4 * s, max(1, footY - 12 * s - cy), function(bx, by, bw)
    return BODY[section](S, Kit, mon, facts, l, bx, by, bw)
  end)
  S.toastBottom = min(S.toastBottom or footY, footY)
  Form.flow(Kit, nil, actions, cx, footY, inner)
end

local function split(S, Kit, x, y, w, h, list)
  if locked(S, Kit, x, y, w, h) then return end
  local s = Kit.scale
  if w < 800 * s then
    if S.mobileInspector and D.mon(S) then inspector(S, Kit, x, y, w, h, true)
    else list(x, y, w, h) end
    return
  end
  local listW = Theme.clamp(w * 0.32, 300 * s, 440 * s)
  list(x, y, listW, h)
  inspector(S, Kit, x + listW + 14 * s, y, w - listW - 14 * s, h)
end

local function addMenu(S, Kit, box)
  Touch.open(S, Kit, { mode = "choice", id = "ds-add", title = "Add a Pokémon", options = S.choices.species,
    apply = function(id) D.add(S, id, box) end })
end

P.party = { draw = function(S, Kit, x, y, w, h)
  split(S, Kit, x, y, w, h, function(lx, ly, lw, lh)
    local s, row = Kit.scale, Kit.controlH()
    local pad, party = 16 * s, S.save.party
    Kit.card(lx, ly, lw, lh)
    local cx, inner, cy = lx + pad, lw - 2 * pad, ly + pad
    Kit.caption(cx, cy, "PARTY")
    Kit.textRight("mono", #party .. "/6", cx + inner, cy, PAL.caption)
    cy = cy + Kit.textHeight("caption") + 12 * s
    local addY = ly + lh - pad - row
    local cardH, gap = 72 * s, 8 * s
    local drawn, shift = Kit.list(S, "partyOffset", cx, cy, inner, addY - 12 * s - cy, #party, cardH + gap)
    Kit.pushClip(cx, cy, inner, addY - 12 * s - cy)
    for i = 1, drawn do
      local index = S.partyOffset + i
      local mon = party[index]
      if not mon then break end
      local ry = cy + (i - 1) * (cardH + gap) - shift
      local on = S.sel and S.sel.where == "party" and S.sel.index == index
      if Kit.row(cx, ry, inner, cardH, on, PAL.text) then D.select(S, { where = "party", index = index }) end
      local facts = D.facts(S, mon)
      icon(S, Kit, mon, cx + 8 * s, ry + (cardH - 56 * s) / 2, 56 * s)
      local tx, tw = cx + 72 * s, inner - 84 * s
      Kit.textBold("button", Kit.ellipsize("button", facts.name, tw), tx, ry + 12 * s, PAL.heading)
      local line = facts.egg and facts.species or ("Lv %d  ·  HP %d/%d"):format(mon.level, mon.hp or 0, mon.maxHp or 0)
      Kit.text("small", Kit.ellipsize("small", line, tw), tx, ry + 16 * s + Kit.textHeight("button"), PAL.muted)
    end
    Kit.popClip()
    Kit.listScrollbar(S, "partyOffset", cx, cy, inner, addY - 12 * s - cy)
    if Kit.button(cx, addY, inner, row, "Add", { font = "button", icon = "plus", enabled = #party > 0 and #party < 6 }) then
      addMenu(S, Kit)
    end
  end)
end }

P.boxes = { draw = function(S, Kit, x, y, w, h)
  split(S, Kit, x, y, w, h, function(lx, ly, lw, lh)
    local s, row = Kit.scale, Kit.controlH()
    local pad, save = 16 * s, S.save
    local generation = D.game(S).generation
    local count = DS.layout(generation, save)
    local box = Theme.clamp(S.selectedBox or 1, 1, count)
    S.selectedBox = box
    local function go(to)
      S.selectedBox, S.drafts = (to - 1) % count + 1, {}
      if not S.dsMove then S.sel = nil end
    end
    Kit.card(lx, ly, lw, lh)
    scroller(S, Kit, "boxScroll", lx + pad, ly + pad, lw - pad - 4 * s, lh - 2 * pad, function(cx, top, inner)
      local cy = top
      if Kit.iconButton(cx, cy, row, row, "chevron-left", "Previous Box") then go(box - 1) end
      if Kit.iconButton(cx + inner - row, cy, row, row, "chevron-right", "Next Box") then go(box + 1) end
      local names = {}
      for i = 1, count do names[i] = { i, DS.boxName(save, i) } end
      Form.select(S, Kit, "ds-box", "Box", box, names, cx + row + 8 * s, cy, inner - 2 * row - 16 * s, go)
      cy = cy + row + 12 * s
      local gap = 6 * s
      local cell = (inner - (GRID - 1) * gap) / GRID
      local mons = DS.boxes(save, generation)[box] or {}
      for slot = 1, SLOTS do
        local gx = cx + (slot - 1) % GRID * (cell + gap)
        local gy = cy + floor((slot - 1) / GRID) * (cell + gap)
        local on = S.sel and S.sel.where == "box" and S.sel.box == box and S.sel.index == slot
        if Kit.row(gx, gy, cell, cell, on, PAL.text, 8 * s) then
          if S.dsMove then D.place(S, box, slot) else D.select(S, { where = "box", box = box, index = slot }) end
        end
        if mons[slot] then icon(S, Kit, mons[slot], gx + 2 * s, gy + 2 * s, cell - 4 * s) end
      end
      cy = cy + SLOTS / GRID * (cell + gap) + 8 * s
      if S.dsMove then
        if Kit.button(cx, cy, inner, row, "Cancel the move", { font = "button", icon = "x" }) then S.dsMove = nil end
      elseif Kit.button(cx, cy, inner, row, "Add", { font = "button", icon = "plus", enabled = D.freeSlot(S, box) ~= nil }) then
        addMenu(S, Kit, box)
      end
      cy = cy + row + 14 * s
      cy = cy + field(S, Kit, "box" .. box, "Box name", save.boxNames and save.boxNames[tostring(box)] or "", cx, cy, inner,
        function(text) return D.renameBox(S, box, text) end)
      return cy - top
    end)
  end)
end }

local function search(S, Kit, key, x, y, w)
  S[key] = Kit.textfield("ds-" .. key, x, y, w, Kit.controlH(), S[key] or "", "Search by name")
  return S[key]:lower()
end

P.items = { draw = function(S, Kit, x, y, w, h)
  if locked(S, Kit, x, y, w, h) then return end
  local s, row = Kit.scale, Kit.controlH()
  local pad, gap = 16 * s, 8 * s
  Kit.card(x, y, w, h)
  local cx, inner, cy = x + pad, w - 2 * pad, y + pad
  local addW = Kit.buttonWidth("Add item", { font = "button", icon = "plus" }, row)
  local query = search(S, Kit, "itemQuery", cx, cy, inner - addW - gap)
  if Kit.button(cx + inner - addW, cy, addW, row, "Add item", { font = "button", icon = "plus" }) then
    Touch.open(S, Kit, { mode = "choice", id = "ds-item", title = "Add an item", options = S.choices.bag, apply = function(id)
      local have = DS.itemCount(S.save, D.game(S).generation, id)
      if have >= D.itemMax(S, id) then Ops.say(S, "The Bag has no room for more of that.") else D.setItemCount(S, id, have + 1) end
    end })
  end
  cy = cy + row + 12 * s
  local list = {}
  for _, item in ipairs(D.bag(S)) do
    if item.name:lower():find(query, 1, true) then list[#list + 1] = item end
  end
  local listH, rowH = y + h - pad - cy, row + 12 * s
  if #list == 0 then
    Kit.emptyBox(cx, cy, inner, min(listH, 120 * s), query == "" and "The Bag is empty" or "Nothing matches that")
    return
  end
  local cols = inner >= 760 * s and 2 or 1
  local cw = (inner - 10 * s - (cols - 1) * gap) / cols
  local drawn, shift = Kit.list(S, "bagOffset", cx, cy, inner, listH, #list, rowH + gap, cols)
  Kit.pushClip(cx, cy, inner, listH)
  for i = 1, drawn do
    local item = list[S.bagOffset + i]
    if not item then break end
    local rx = cx + (i - 1) % cols * (cw + gap)
    local ry = cy + floor((i - 1) / cols) * (rowH + gap) - shift
    Theme.row(rx, ry, cw, rowH, 0, 0.6)
    local countW = 92 * s
    local bx = rx + cw - 6 * s - row
    if Kit.iconButton(bx, ry + 6 * s, row, row, "trash", "Remove " .. item.name, { kind = "ghost", id = "drop-" .. item.id }) then
      D.setItemCount(S, item.id, 0)
    end
    bx = bx - gap - countW
    if Kit.button(bx, ry + 6 * s, countW, row, tostring(item.count), { font = "button", face = "invert", id = "count-" .. item.id }) then
      Touch.open(S, Kit, { mode = "number", id = "ds-count", title = item.name, value = item.count,
        limits = { lo = 1, hi = D.itemMax(S, item.id), help = "How many are in the Bag." },
        apply = function(v) if v ~= item.count then D.setItemCount(S, item.id, v) end end })
    end
    Kit.text("button", Kit.ellipsize("button", item.name, bx - rx - 24 * s), rx + 14 * s,
      ry + (rowH - Kit.textHeight("button")) / 2, PAL.heading)
  end
  Kit.popClip()
  Kit.listScrollbar(S, "bagOffset", cx, cy, inner, listH)
end }

local STATES = { { "none", "No" }, { "seen", "Seen" }, { "caught", "Caught" } }

P.dex = { draw = function(S, Kit, x, y, w, h)
  if locked(S, Kit, x, y, w, h) then return end
  local s, row = Kit.scale, Kit.controlH()
  local pad, gap = 16 * s, 8 * s
  Kit.card(x, y, w, h)
  local cx, inner, cy = x + pad, w - 2 * pad, y + pad
  local seen, caught = D.dexCounts(S)
  Kit.text("button", ("Seen %d  ·  Caught %d"):format(seen, caught), cx, cy, PAL.heading)
  cy = cy + Kit.textHeight("button") + 12 * s
  local query = search(S, Kit, "dexQuery", cx, cy, inner)
  cy = cy + row + gap
  local function all(state, label)
    return { Ops.armLabel(S, "ds-dex-" .. state, label), function()
      if Ops.arm(S, "ds-dex-" .. state, "This changes the whole Pokédex. Press again to confirm") then D.setAllDex(S, state) end
    end, { font = "small" } }
  end
  cy = cy + Form.flow(Kit, nil, { all("seen", "See all"), all("caught", "Catch all"), all("none", "Clear all") }, cx, cy, inner)
    + 12 * s
  local list = {}
  for _, entry in ipairs(S.choices.species) do
    if entry[2]:lower():find(query, 1, true) then list[#list + 1] = entry end
  end
  local listH, rowH = y + h - pad - cy, row + 12 * s
  local cols = max(1, floor((inner + gap) / (400 * s + gap)))
  local cw = (inner - 10 * s - (cols - 1) * gap) / cols
  local drawn, shift = Kit.list(S, "dexOffset", cx, cy, inner, listH, #list, rowH + gap, cols)
  Kit.pushClip(cx, cy, inner, listH)
  for i = 1, drawn do
    local entry = list[S.dexOffset + i]
    if not entry then break end
    local rx = cx + (i - 1) % cols * (cw + gap)
    local ry = cy + floor((i - 1) / cols) * (rowH + gap) - shift
    Theme.row(rx, ry, cw, rowH, 0, 0.6)
    local segW = min(220 * s, cw * 0.56)
    Kit.text("small", Kit.ellipsize("small", entry[2], cw - segW - 26 * s), rx + 12 * s,
      ry + (rowH - Kit.textHeight("small")) / 2, PAL.heading)
    Form.segmented(Kit, "ds-dex-" .. entry[1], STATES, D.dexState(S, entry[1]), rx + cw - segW - 6 * s, ry + 6 * s, segW, row,
      function(state) D.setDex(S, entry[1], state) end)
  end
  Kit.popClip()
  Kit.listScrollbar(S, "dexOffset", cx, cy, inner, listH)
end }

P.trainer = { draw = function(S, Kit, x, y, w, h)
  if locked(S, Kit, x, y, w, h) then return end
  local pad = 18 * Kit.scale
  Kit.card(x, y, w, h)
  scroller(S, Kit, "trainerScroll", x + pad, y + pad, w - pad - 4 * Kit.scale, h - 2 * pad, function(cx, cy, inner)
    local cells = { function(fx, fy, fw)
      return field(S, Kit, "name", "Name", S.save.name, fx, fy, fw, function(text) return D.setName(S, text) end)
    end }
    for _, row in ipairs(D.trainer(S)) do
      cells[#cells + 1] = number(S, Kit, row.id, row.title, row.value, 0, row.hi, function(v) D.setTrainer(S, row.id, v) end)
    end
    local used = grid(Kit, cells, cx, cy, inner, 300)
    used = used + Kit.textWrapped("small", "Pokémon you already have keep the old ID, so they count as traded once you change it.",
      cx, cy + used, inner, PAL.muted) + 12 * Kit.scale
    local badges = {}
    for i = 1, D.badges(S) do
      badges[i] = { i, D.badges(S) == 8 and "Badge " .. i or (i > 8 and "Kanto " .. i - 8 or "Johto " .. i) }
    end
    return used + chips(Kit, "Badges", badges, 110, function(i) return D.hasBadge(S, i) end,
      function(i) D.toggleBadge(S, i) end)(cx, cy + used, inner)
  end)
end }

P.events = { draw = function(S, Kit, x, y, w, h)
  if locked(S, Kit, x, y, w, h) then return end
  require("Events").draw(S, Kit, x, y, w, h)
end }

P.map = { draw = function(S, Kit, x, y, w, h)
  if locked(S, Kit, x, y, w, h) then return end
  require("DSMaps").ready(S)
  require("MapBrowser").draw(S, Kit, x, y, w, h)
end }

P.legality = { draw = function(S, Kit, x, y, w, h)
  if locked(S, Kit, x, y, w, h) then return end
  local s = Kit.scale
  local pad = 20 * s
  Kit.card(x, y, w, h)
  local ok, why = D.check(S)
  local cx, cy, inner = x + pad, y + pad, w - 2 * pad
  cy = cy + Kit.textWrapped("button", ok and "The game accepts this save." or tostring(why), cx, cy, inner,
    ok and PAL.green or PAL.red) + 12 * s
  Kit.textWrapped("small", "This is the check the game itself makes when it opens a save. Saving waits until it passes. "
    .. "It does not judge whether a Pokémon could have been caught that way.", cx, cy, inner, PAL.muted)
end }

return P
