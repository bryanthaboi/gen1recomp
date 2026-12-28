-- game3 Pokédex UI: 1:1 Authentic Pokémon FireRed / LeafGreen Pokédex System.
-- Implements:
-- 1. Table of Contents (Mode Select) with orange section headers, Seen/Owned counts, and Category Icons.
-- 2. Pokémon List (9 visible rows, №xxx, Pokéball badge, Species Name / -----, Type badges).
-- 3. Detailed Data Screen (Top white card with specs, footprint, front pic; Bottom parchment card with 3-line flavor text; [START]CRY and {A}NEXT DATA).
-- 4. Habitat Category Screen (Warm beige background, pulsing circular spotlight disc behind mon sprite, mini-page card with scanlines, side page flip arrows).
-- 5. Area Map Screen (Kanto/Sevii Town Maps with blinking route markers or AREA UNKNOWN badge).
-- 6. Size Comparison Screen (Trainer vs Mon scaling).
-- 7. Caught Registration Screen.

local Dex = require("src.core.game3.dex")
local Pokemon = require("src.core.game3.pokemon")
local Stack = require("src.ui.game3.stack")
local Pal = require("src.core.game3.pal_fade")
local ScreenFade = require("src.ui.game3.screen_fade")
local FrlgFont = require("src.ui.game3.frlg_font")
local PokedexData = require("src.core.game3.pokedex_data")
local PokedexChrome = require("src.ui.game3.pokedex_chrome")
local Strings = require("src.core.Strings")
local RomText = require("src.core.game3.rom_text")

local Pokedex = { isMenu = true }

Pokedex.open = false
Pokedex.screen = "mode_select"
Pokedex.subScreenPrev = "mode_select"

-- Mode select state
Pokedex.modeCursor = 1
Pokedex.modeScroll = 0
Pokedex.MODES = {}

-- Habitat grid state
Pokedex.currentCategory = "grassland"
Pokedex.categoryPage = 1
Pokedex.categorySlot = 1
Pokedex.spotlightTimer = 0

-- Ordered list state
Pokedex.currentOrder = "numerical_kanto"
Pokedex.listCursor = 1
Pokedex.listScroll = 0

Pokedex.selectedSpecies = 1

-- Data screen state
Pokedex.dataPage = 1 -- 1: FR desc, 2: LG desc

-- Compatibility aliases
Pokedex.cursor = 1
Pokedex.mode = "kanto"
Pokedex.page = "list"

-- Session & Dex references
Pokedex._dex = nil
Pokedex._session = nil
Pokedex._onClose = nil
Pokedex._regSpecies = nil

local LIST_VISIBLE = 9

-- pokefirered/src/pokedex_screen.c:347
local MODE_MAX_SHOWED = 9

--- Authentic pret sCategoryPageIconCoords layout mapping:
--- 1..4 mons on page: pic coords (top-left of 64x64 front sprite), circle coords (center of 32px radius spotlight), card coords (top-left of 64x38 mini card)
local CATEGORY_PAGE_COORDS = {
  [1] = {
    { pic = { x = 88, y = 24 }, circle = { x = 120, y = 56 }, card = { x = 88, y = 88 } },
  },
  [2] = {
    { pic = { x = 24, y = 24 }, circle = { x = 56, y = 56 }, card = { x = 88, y = 24 } },
    { pic = { x = 144, y = 72 }, circle = { x = 176, y = 104 }, card = { x = 80, y = 88 } },
  },
  [3] = {
    { pic = { x = 8, y = 16 }, circle = { x = 40, y = 48 }, card = { x = 72, y = 16 } },
    { pic = { x = 88, y = 72 }, circle = { x = 120, y = 104 }, card = { x = 24, y = 88 } },
    { pic = { x = 168, y = 24 }, circle = { x = 200, y = 56 }, card = { x = 168, y = 88 } },
  },
  [4] = {
    { pic = { x = 0, y = 16 }, circle = { x = 32, y = 48 }, card = { x = 48, y = 24 } },
    { pic = { x = 56, y = 80 }, circle = { x = 88, y = 112 }, card = { x = 0, y = 96 } },
    { pic = { x = 120, y = 80 }, circle = { x = 152, y = 112 }, card = { x = 176, y = 88 } },
    { pic = { x = 176, y = 16 }, circle = { x = 208, y = 48 }, card = { x = 120, y = 32 } },
  },
}

local function se(name)
  local id = require("src.core.game3.se_ids")[name]
  if id == nil then error("pokedex: no SE " .. tostring(name), 2) end
  pcall(function() require("src.core.game3.audio").playSe(id) end)
end

local function play_cry(speciesId)
  pcall(function()
    local Audio = require("src.core.game3.audio")
    if Audio and Audio.playCry then
      Audio.playCry(speciesId)
    end
  end)
end

local function species_label(sp)
  return Pokemon.name(sp)
end

local HABITAT_IDS = { "grassland", "forest", "waters_edge", "sea", "cave", "mountain", "rough_terrain", "urban", "rare" }

-- src/pokedex_screen.c:320, :363
local function build_modes(session, dex)
  local isNat = PokedexData.isNationalUnlocked(session, dex)
  local rows = { { isHeader = true } }
  if isNat then
    rows[#rows + 1] = { id = "numerical_kanto", type = "order", icon = "numerical", unlocked = true }
    rows[#rows + 1] = { id = "numerical_national", type = "order", icon = "numerical", unlocked = true }
  else
    rows[#rows + 1] = { id = "numerical_kanto", type = "order", icon = "numerical", unlocked = true }
  end
  rows[#rows + 1] = { isHeader = true }
  for _, id in ipairs(HABITAT_IDS) do
    rows[#rows + 1] = { id = id, type = "habitat", icon = id, unlocked = PokedexData.isCategoryUnlocked(dex, id) }
  end
  rows[#rows + 1] = { isHeader = true }
  for _, id in ipairs({ "atoz", "type", "lightest", "smallest" }) do
    rows[#rows + 1] = { id = id, type = "order", icon = id, unlocked = true }
  end
  rows[#rows + 1] = { isHeader = true }
  rows[#rows + 1] = { id = "cancel", type = "cancel", icon = "cancel", unlocked = true }

  local items = isNat and "sListMenuItems_NatDexModeSelect" or "sListMenuItems_KantoDexModeSelect"
  for i, row in ipairs(rows) do
    row.label = RomText.at(items, i - 1)
  end
  return rows
end

-- src/pokedex_screen.c:803
local function category_title(id)
  for i, hid in ipairs(HABITAT_IDS) do
    if hid == id then return RomText.at("sDexCategoryNamePtrs", i - 1) end
  end
  error("unknown dex habitat " .. tostring(id))
end

-- src/pokedex_screen.c:2360
local function page_label(cur, total)
  return RomText.plain("gText_Page") .. string.format("%2d/%2d", cur, total)
end

function Pokedex.maxSpecies()
  if Pokedex.mode == "national" or Pokedex.currentOrder == "numerical_national" then
    return Dex.NATIONAL_MAX or 386
  end
  return Dex.regionalMax()
end

-- pokefirered/src/pokedex_screen.c:3113
function Pokedex.silhouetteScale(romScale)
  local s = tonumber(romScale) or 256
  if s <= 0 then s = 256 end
  return 256 / s
end

-- pokefirered/src/trainer_pokemon_sprites.c:276
function Pokedex.playerGender()
  local s = Pokedex._session
  local g = s and (s.gender or s.playerGender)
  if g == "female" or g == 1 then return "female" end
  return "male"
end

function Pokedex.show(dex, opts)
  opts = opts or {}
  Pokedex.open = true
  Pokedex._dex = dex or (opts.session and opts.session.dex) or Dex.new()
  Pokedex._session = opts.session
  Pokedex._onClose = opts.onClose
  Pokedex._menuFade, Pokedex._screenFade = opts.menuFade, nil
  Pokedex._regSpecies = nil

  PokedexData.init()
  PokedexChrome.install()
  if not Pokemon._names then Pokemon.install(nil) end

  Pokedex.MODES = build_modes(opts.session, Pokedex._dex)
  Pokedex.resetScreenState()

  if opts.mode then
    local m = opts.mode:lower()
    if m == "regional" or m == "kanto" then
      Pokedex.mode = "kanto"
      Pokedex.currentOrder = "numerical_kanto"
      Pokedex.screen = "ordered_list"
      Pokedex.page = "list"
    elseif m == "national" then
      Pokedex.mode = "national"
      Pokedex.currentOrder = "numerical_national"
      Pokedex.screen = "ordered_list"
      Pokedex.page = "list"
    else
      Pokedex.mode = "kanto"
      Pokedex.screen = "mode_select"
      Pokedex.page = "list"
    end
  else
    Pokedex.mode = "kanto"
    Pokedex.screen = "mode_select"
    Pokedex.page = "list"
  end

  Stack.push("pokedex", Pokedex, { hideBelow = true, fullscreen = true })
  se("SE_PIN")
end

-- pokefirered/src/pokedex_screen.c:3260
local HABITAT_CATEGORIES = {
  "grassland", "forest", "waters_edge", "sea", "cave",
  "mountain", "rough_terrain", "urban", "rare",
}

function Pokedex.categoryForSpecies(speciesId)
  local sp = tonumber(speciesId)
  if not sp then return nil end
  PokedexData.init()
  for _, catKey in ipairs(HABITAT_CATEGORIES) do
    for pageIdx, page in ipairs(PokedexData.getCategoryPages(catKey)) do
      for _, member in ipairs(page) do
        if member == sp then return catKey, pageIdx end
      end
    end
  end
  return nil
end

function Pokedex.showRegistration(speciesId, opts)
  opts = opts or {}
  Pokedex.open = true
  Pokedex._regSpecies = tonumber(speciesId) or 1
  Pokedex._unitTexts = nil
  Pokedex.selectedSpecies = Pokedex._regSpecies
  Pokedex._session = opts.session
  Pokedex._dex = (opts.session and opts.session.dex) or Dex.new()
  Pokedex._onClose = opts.onDone or opts.onClose

  PokedexData.init()
  PokedexChrome.install()
  if not Pokemon._names then Pokemon.install(nil) end

  Pokedex.mode = "registration"
  Pokedex.page = "entry"
  Pokedex.screen = "registration"
  Pokedex.dataPage = 1

  -- pokefirered/src/pokedex_screen.c:3316
  local catKey, pageIdx = Pokedex.categoryForSpecies(Pokedex._regSpecies)
  if catKey then
    Pokedex.currentCategory = catKey
    Pokedex.categoryPage = pageIdx or 1
    Pokedex.subScreenPrev = "category_grid"
  else
    Pokedex.subScreenPrev = "mode_select"
  end

  -- pokefirered/src/pokedex_screen.c:3363
  Pokedex._regPal = Pal.new()
  Pokedex._regPal:beginFade(Pal.ALL, 0, 16, 0, Pal.WHITE)
  Pokedex._regState = "in"

  Stack.push("pokedex", Pokedex, { hideBelow = true, fullscreen = true })
end

-- pokedex_screen.c
function Pokedex.resetScreenState()
  Pokedex._unitTexts = nil
  Pokedex.screen = "mode_select"
  Pokedex.subScreenPrev = "mode_select"
  Pokedex.modeCursor = 2
  Pokedex.modeScroll = 0
  Pokedex.listCursor = 1
  Pokedex.listScroll = 0
  Pokedex.cursor = 1
  Pokedex.mode = "kanto"
  Pokedex.page = "list"
  Pokedex.currentCategory = "grassland"
  Pokedex.categoryPage = 1
  Pokedex.categorySlot = 1
  Pokedex.spotlightTimer = 0
  Pokedex.currentOrder = "numerical_kanto"
  Pokedex.selectedSpecies = 1
  Pokedex.dataPage = 1
  Pokedex._regSpecies = nil
  Pokedex._regPal = nil
  Pokedex._regState = nil
end

function Pokedex.update(_dt)
  PokedexChrome._animTimer = (PokedexChrome._animTimer or 0) + 0.05
  ScreenFade.update(Pokedex)
  local pal = Pokedex._regPal
  if not pal then return end
  pal:updateFade()
  if pal:fadeActive() then return end
  if Pokedex._regState == "in" then
    -- pokefirered/src/pokedex_screen.c:3421
    Pokedex._regState = "input"
    play_cry(Pokedex._regSpecies)
  elseif Pokedex._regState == "out" then
    Pokedex.close()
  end
end

function Pokedex.close()
  Pokedex.open = false
  Stack.pop("pokedex")
  Pokedex.resetScreenState()
  local cb = Pokedex._onClose
  Pokedex._onClose = nil
  if cb then cb() end
end

function Pokedex.isOpen()
  return Pokedex.open
end

-- =========================================================================
-- Input Handling
-- =========================================================================

-- pokefirered/src/list_menu.c:438
local function mode_row_step(movingDown)
  local total = #Pokedex.MODES
  local maxScroll = math.max(0, total - MODE_MAX_SHOWED)
  local scroll = Pokedex.modeScroll
  local itemsAbove = Pokedex.modeCursor - 1 - scroll
  local newRow

  local function landOn(row)
    local item = Pokedex.MODES[scroll + row + 1]
    if item and not item.isHeader then
      Pokedex.modeCursor = scroll + row + 1
      return true
    end
    return false
  end

  if not movingDown then
    newRow = MODE_MAX_SHOWED - (math.floor(MODE_MAX_SHOWED / 2) + MODE_MAX_SHOWED % 2) - 1
    if scroll == 0 then
      while itemsAbove ~= 0 do
        itemsAbove = itemsAbove - 1
        if landOn(itemsAbove) then return 1 end
      end
      return 0
    end
    while itemsAbove > newRow do
      itemsAbove = itemsAbove - 1
      if landOn(itemsAbove) then return 1 end
    end
    scroll = scroll - 1
  else
    newRow = math.floor(MODE_MAX_SHOWED / 2) + MODE_MAX_SHOWED % 2
    if scroll >= maxScroll then
      while itemsAbove < MODE_MAX_SHOWED - 1 do
        itemsAbove = itemsAbove + 1
        if landOn(itemsAbove) then return 1 end
      end
      return 0
    end
    while itemsAbove < newRow do
      itemsAbove = itemsAbove + 1
      if landOn(itemsAbove) then return 1 end
    end
    scroll = scroll + 1
  end

  Pokedex.modeScroll = scroll
  Pokedex.modeCursor = scroll + newRow + 1
  return 2
end

-- pokefirered/src/list_menu.c:558
local function mode_change_selection(movingDown)
  local changed = false
  while true do
    local ret = mode_row_step(movingDown)
    if ret ~= 0 then changed = true end
    if ret ~= 2 then break end
    local item = Pokedex.MODES[Pokedex.modeCursor]
    if not (item and item.isHeader) then break end
  end
  return changed
end

local function leave()
  -- pokefirered/src/pokedex_screen.c:954
  if Pokedex._menuFade then return ScreenFade.leave(Pokedex, Pokedex.close) end
  Pokedex.close()
end

local function handle_mode_select_input(input)
  if input:wasPressed("up") then
    -- pokefirered/src/pokedex_screen.c:1175-1176
    if mode_change_selection(false) then se("SE_SELECT") end
  elseif input:wasPressed("down") then
    if mode_change_selection(true) then se("SE_SELECT") end
  elseif input:wasPressed("a") then
    local m = Pokedex.MODES[Pokedex.modeCursor]
    if not m or m.isHeader then return end
    if m.type == "habitat" then
      if m.unlocked then
        Pokedex.currentCategory = m.id
        Pokedex.categoryPage = 1
        Pokedex.categorySlot = 1
        Pokedex.screen = "category_grid"
        se("SE_SELECT")
      end
    elseif m.type == "order" then
      Pokedex.currentOrder = m.id
      Pokedex.listCursor = 1
      Pokedex.cursor = 1
      Pokedex.listScroll = 0
      Pokedex.screen = "ordered_list"
      se("SE_SELECT")
    elseif m.type == "cancel" then
      leave()
    end
  elseif input:wasPressed("b") or input:wasPressed("start") then
    leave()
  end
end

local function handle_category_grid_input(input)
  local dex = Pokedex._dex
  local pages = PokedexData.getUnlockedCategoryPages(Pokedex.currentCategory, dex)
  local maxPages = math.max(1, #pages)
  Pokedex.categoryPage = math.max(1, math.min(Pokedex.categoryPage, maxPages))
  local curMons = (pages[Pokedex.categoryPage] and pages[Pokedex.categoryPage].mons) or {}
  local numMons = math.max(1, #curMons)
  Pokedex.categorySlot = math.max(1, math.min(Pokedex.categorySlot, numMons))

  if input:wasPressed("left") or input:wasPressed("l") then
    if input:wasPressed("l") or Pokedex.categorySlot == 1 then
      if Pokedex.categoryPage > 1 then
        Pokedex.categoryPage = Pokedex.categoryPage - 1
        local newMons = (pages[Pokedex.categoryPage] and pages[Pokedex.categoryPage].mons) or {}
        Pokedex.categorySlot = math.max(1, #newMons)
        -- pokefirered/src/pokedex_screen.c:2549
        se("SE_BALL_TRAY_ENTER")
      elseif maxPages > 1 and input:wasPressed("l") then
        Pokedex.categoryPage = maxPages
        local newMons = (pages[Pokedex.categoryPage] and pages[Pokedex.categoryPage].mons) or {}
        Pokedex.categorySlot = 1
        -- pokefirered/src/pokedex_screen.c:2549
        se("SE_BALL_TRAY_ENTER")
      end
    else
      Pokedex.categorySlot = Pokedex.categorySlot - 1
      se("SE_SELECT")
    end
  elseif input:wasPressed("right") or input:wasPressed("r") then
    if input:wasPressed("r") or Pokedex.categorySlot == numMons then
      if Pokedex.categoryPage < maxPages then
        Pokedex.categoryPage = Pokedex.categoryPage + 1
        Pokedex.categorySlot = 1
        -- pokefirered/src/pokedex_screen.c:2570
        se("SE_BALL_TRAY_ENTER")
      elseif maxPages > 1 and input:wasPressed("r") then
        Pokedex.categoryPage = 1
        Pokedex.categorySlot = 1
        -- pokefirered/src/pokedex_screen.c:2570
        se("SE_BALL_TRAY_ENTER")
      end
    else
      Pokedex.categorySlot = Pokedex.categorySlot + 1
      se("SE_SELECT")
    end
  elseif input:wasPressed("up") then
    if Pokedex.categorySlot > 1 then
      Pokedex.categorySlot = Pokedex.categorySlot - 1
      se("SE_SELECT")
    end
  elseif input:wasPressed("down") then
    if Pokedex.categorySlot < numMons then
      Pokedex.categorySlot = Pokedex.categorySlot + 1
      se("SE_SELECT")
    end
  elseif input:wasPressed("a") then
    local sp = curMons[Pokedex.categorySlot]
    if sp and Dex.isSeen(dex, sp) then
      Pokedex.selectedSpecies = sp
      Pokedex.dataPage = 1
      Pokedex.page = "entry"
      Pokedex.subScreenPrev = "category_grid"
      Pokedex.screen = "data"
      se("SE_SELECT")
      play_cry(sp)
    end
  elseif input:wasPressed("select") then
    local sp = curMons[Pokedex.categorySlot]
    if sp and Dex.isSeen(dex, sp) then
      play_cry(sp)
    end
  elseif input:wasPressed("b") then
    Pokedex.screen = "mode_select"
    se("SE_SELECT")
  end
end

local function find_adjacent_seen(orderKey, startIdx, delta)
  local list = PokedexData.getOrderList(orderKey, Pokedex._dex)
  local total = #list
  local cur = startIdx + delta
  while cur >= 1 and cur <= total do
    local sp = list[cur]
    if Dex.isSeen(Pokedex._dex, sp) then
      return cur, sp
    end
    cur = cur + delta
  end
  return startIdx, list[startIdx]
end

local function handle_ordered_list_input(input)
  local list = PokedexData.getOrderList(Pokedex.currentOrder, Pokedex._dex)
  local total = #list

  if input:wasPressed("up") then
    if Pokedex.listCursor > 1 then
      Pokedex.listCursor = Pokedex.listCursor - 1
      Pokedex.cursor = Pokedex.listCursor
      if Pokedex.listCursor <= Pokedex.listScroll then
        Pokedex.listScroll = Pokedex.listCursor - 1
      end
      se("SE_SELECT")
    end
  elseif input:wasPressed("down") then
    if Pokedex.listCursor < total then
      Pokedex.listCursor = Pokedex.listCursor + 1
      Pokedex.cursor = Pokedex.listCursor
      if Pokedex.listCursor > Pokedex.listScroll + LIST_VISIBLE then
        Pokedex.listScroll = Pokedex.listCursor - LIST_VISIBLE
      end
      se("SE_SELECT")
    end
  elseif input:wasPressed("left") or input:wasPressed("l") then
    if Pokedex.currentOrder == "numerical_national" then
      Pokedex.currentOrder = "numerical_kanto"
      Pokedex.mode = "kanto"
      local kantoList = PokedexData.getOrderList("numerical_kanto", Pokedex._dex)
      Pokedex.listCursor = math.min(#kantoList, Pokedex.listCursor)
      Pokedex.cursor = Pokedex.listCursor
      se("SE_SELECT")
    else
      local prev = Pokedex.listCursor
      Pokedex.listCursor = math.max(1, Pokedex.listCursor - 10)
      Pokedex.cursor = Pokedex.listCursor
      Pokedex.listScroll = math.max(0, Pokedex.listCursor - 1)
      -- pokefirered/src/list_menu.c:623
      if Pokedex.listCursor ~= prev then se("SE_SELECT") end
    end
  elseif input:wasPressed("right") or input:wasPressed("r") then
    if Pokedex.currentOrder == "numerical_kanto" and Pokedex.mode == "kanto" then
      Pokedex.currentOrder = "numerical_national"
      Pokedex.mode = "national"
      se("SE_SELECT")
    else
      local prev = Pokedex.listCursor
      Pokedex.listCursor = math.min(total, Pokedex.listCursor + 10)
      Pokedex.cursor = Pokedex.listCursor
      if Pokedex.listCursor > Pokedex.listScroll + LIST_VISIBLE then
        Pokedex.listScroll = math.max(0, Pokedex.listCursor - LIST_VISIBLE)
      end
      -- pokefirered/src/list_menu.c:623
      if Pokedex.listCursor ~= prev then se("SE_SELECT") end
    end
  elseif input:wasPressed("a") then
    local sp = list[Pokedex.listCursor]
    if sp and Dex.isSeen(Pokedex._dex, sp) then
      Pokedex.selectedSpecies = sp
      Pokedex.dataPage = 1
      Pokedex.page = "entry"
      Pokedex.screen = "data"
      Pokedex.subScreenPrev = "ordered_list"
      se("SE_SELECT")
      play_cry(sp)
    end
  elseif input:wasPressed("select") then
    local sp = list[Pokedex.listCursor]
    if sp and Dex.isSeen(Pokedex._dex, sp) then
      play_cry(sp)
    end
  elseif input:wasPressed("b") then
    Pokedex.screen = "mode_select"
    se("SE_SELECT")
  end
end

local function handle_data_input(input)
  if input:wasPressed("a") then
    if Pokedex.dataPage == 1 then
      Pokedex.dataPage = 2
      se("SE_SELECT")
    else
      -- On page 2, A is CANCEL (returns to list/grid)
      Pokedex.page = "list"
      Pokedex.screen = Pokedex.subScreenPrev
      se("SE_SELECT")
    end
  elseif input:wasPressed("b") then
    if Pokedex.dataPage == 2 then
      -- On page 2, B is PREVIOUS DATA (returns to page 1)
      Pokedex.dataPage = 1
      se("SE_SELECT")
    else
      -- On page 1, B is CANCEL (returns to list/grid)
      Pokedex.page = "list"
      Pokedex.screen = Pokedex.subScreenPrev
      se("SE_SELECT")
    end
  elseif input:wasPressed("up") then
    local newIdx, newSp = find_adjacent_seen(Pokedex.currentOrder, Pokedex.listCursor, -1)
    if newIdx ~= Pokedex.listCursor then
      Pokedex.listCursor = newIdx
      Pokedex.cursor = newIdx
      Pokedex.selectedSpecies = newSp
      Pokedex.dataPage = 1
      se("SE_SELECT")
      play_cry(newSp)
    end
  elseif input:wasPressed("down") then
    local newIdx, newSp = find_adjacent_seen(Pokedex.currentOrder, Pokedex.listCursor, 1)
    if newIdx ~= Pokedex.listCursor then
      Pokedex.listCursor = newIdx
      Pokedex.cursor = newIdx
      Pokedex.selectedSpecies = newSp
      Pokedex.dataPage = 1
      se("SE_SELECT")
      play_cry(newSp)
    end
  elseif input:wasPressed("select") or input:wasPressed("start") then
    local sp = Pokedex._regSpecies or Pokedex.selectedSpecies
    play_cry(sp)
  end
end

-- pokefirered/src/pokedex_screen.c:3427
local function handle_registration_input(input)
  if Pokedex._regState ~= "input" then return end
  if input:wasPressed("a") or input:wasPressed("b") then
    -- pokefirered/src/pokedex_screen.c:954
    Pokedex._regPal:beginFade(Pal.ALL, 0, 0, 16, Pal.BLACK)
    Pokedex._regState = "out"
  end
end

function Pokedex.handleInput(input)
  if not input or ScreenFade.active(Pokedex) then return end

  if Pokedex.screen == "mode_select" then
    handle_mode_select_input(input)
  elseif Pokedex.screen == "category_grid" then
    handle_category_grid_input(input)
  elseif Pokedex.screen == "ordered_list" then
    handle_ordered_list_input(input)
  elseif Pokedex.screen == "data" then
    handle_data_input(input)
  elseif Pokedex.screen == "registration" then
    handle_registration_input(input)
  end
end

-- =========================================================================
-- Render Passes (Authentic FRLG Layout & Styling)
-- =========================================================================

--- 1. Table of Contents (Mode Select) Screen
local function draw_mode_select()
  local dex = Pokedex._dex
  PokedexChrome.drawPaperBg()

  -- Top Header Bar: POKéDEX   TABLE OF CONTENTS (centered, y=2)
  PokedexChrome.drawHeader(RomText.plain("gText_PokedexTableOfContents"), nil, 2)

  -- Left Column: 9 visible rows inside window (x=8, y=16..144, 14px pitch)
  local maxVisible = MODE_MAX_SHOWED
  local startIdx = Pokedex.modeScroll + 1
  local endIdx = math.min(#Pokedex.MODES, Pokedex.modeScroll + maxVisible)

  for i = startIdx, endIdx do
    local r = i - startIdx
    local y = 18 + r * 14
    local m = Pokedex.MODES[i]

    if m.isHeader then
      -- Section Header in bold vibrant orange with warm red shadow (GBA colors 15 & 14)
      FrlgFont.draw(m.label, 8, y, {
        colors = { fg = { 255/255, 139/255, 57/255, 1 }, shadow = { 205/255, 65/255, 57/255, 1 } }
      })
    else
      -- Cursor arrow
      if i == Pokedex.modeCursor then
        love.graphics.setColor(0x18/255, 0x18/255, 0x18/255, 1)
        love.graphics.polygon("fill",
          12, y + 2,
          17, y + 6,
          12, y + 10
        )
      end

      -- Text colors: Unlocked (black) vs Locked (faint light grey)
      local txtColors
      if m.unlocked == false then
        txtColors = { fg = { 0xB8/255, 0xC0/255, 0xC8/255, 1 }, shadow = { 0xE0/255, 0xE8/255, 0xF0/255, 1 } }
      else
        txtColors = { fg = { 0x18/255, 0x18/255, 0x18/255, 1 }, shadow = { 0xD0/255, 0xD0/255, 0xD0/255, 1 } }
      end

      FrlgFont.draw(m.label, 20, y, { colors = txtColors })
    end
  end

  -- Right Column: Seen & Owned Stats
  local isNat = PokedexData.isNationalUnlocked(Pokedex._session, dex)
  if isNat then
    local kantoSeen = Dex.countSeen(dex, "kanto")
    local natSeen = Dex.countSeen(dex, "national")
    local kantoOwn = Dex.countCaught(dex, "kanto")
    local natOwn = Dex.countCaught(dex, "national")

    FrlgFont.draw(RomText.plain("gText_Seen"), 168, 18, {
      small = true,
      colors = { fg = { 0x18/255, 0x18/255, 0x18/255, 1 }, shadow = { 0xD0/255, 0xD0/255, 0xD0/255, 1 } }
    })
    FrlgFont.draw(RomText.plain("gText_Kanto"), 176, 29, {
      small = true,
      colors = { fg = { 0x18/255, 0x18/255, 0x18/255, 1 }, shadow = { 0xD0/255, 0xD0/255, 0xD0/255, 1 } }
    })
    FrlgFont.draw(string.format("%3d", kantoSeen), 212, 29, {
      colors = { fg = { 255/255, 139/255, 57/255, 1 }, shadow = { 205/255, 65/255, 57/255, 1 } }
    })
    FrlgFont.draw(RomText.plain("gText_National"), 176, 40, {
      small = true,
      colors = { fg = { 0x18/255, 0x18/255, 0x18/255, 1 }, shadow = { 0xD0/255, 0xD0/255, 0xD0/255, 1 } }
    })
    FrlgFont.draw(string.format("%3d", natSeen), 212, 40, {
      colors = { fg = { 255/255, 139/255, 57/255, 1 }, shadow = { 205/255, 65/255, 57/255, 1 } }
    })

    FrlgFont.draw(RomText.plain("gText_Owned"), 168, 53, {
      small = true,
      colors = { fg = { 0x18/255, 0x18/255, 0x18/255, 1 }, shadow = { 0xD0/255, 0xD0/255, 0xD0/255, 1 } }
    })
    FrlgFont.draw(RomText.plain("gText_Kanto"), 176, 64, {
      small = true,
      colors = { fg = { 0x18/255, 0x18/255, 0x18/255, 1 }, shadow = { 0xD0/255, 0xD0/255, 0xD0/255, 1 } }
    })
    FrlgFont.draw(string.format("%3d", kantoOwn), 212, 64, {
      colors = { fg = { 255/255, 139/255, 57/255, 1 }, shadow = { 205/255, 65/255, 57/255, 1 } }
    })
    FrlgFont.draw(RomText.plain("gText_National"), 176, 75, {
      small = true,
      colors = { fg = { 0x18/255, 0x18/255, 0x18/255, 1 }, shadow = { 0xD0/255, 0xD0/255, 0xD0/255, 1 } }
    })
    FrlgFont.draw(string.format("%3d", natOwn), 212, 75, {
      colors = { fg = { 255/255, 139/255, 57/255, 1 }, shadow = { 205/255, 65/255, 57/255, 1 } }
    })
  else
    local kantoSeen = Dex.countSeen(dex, "kanto")
    local kantoOwn = Dex.countCaught(dex, "kanto")

    FrlgFont.draw(RomText.plain("gText_Seen"), 168, 25, {
      colors = { fg = { 0x18/255, 0x18/255, 0x18/255, 1 }, shadow = { 0xD0/255, 0xD0/255, 0xD0/255, 1 } }
    })
    FrlgFont.draw(string.format("%3d", kantoSeen), 212, 37, {
      colors = { fg = { 255/255, 139/255, 57/255, 1 }, shadow = { 205/255, 65/255, 57/255, 1 } }
    })

    FrlgFont.draw(RomText.plain("gText_Owned"), 168, 53, {
      colors = { fg = { 0x18/255, 0x18/255, 0x18/255, 1 }, shadow = { 0xD0/255, 0xD0/255, 0xD0/255, 1 } }
    })
    FrlgFont.draw(string.format("%3d", kantoOwn), 212, 65, {
      colors = { fg = { 255/255, 139/255, 57/255, 1 }, shadow = { 205/255, 65/255, 57/255, 1 } }
    })
  end

  -- Category Preview Icon at x=168, y=88 (64x48)
  local selMode = Pokedex.MODES[Pokedex.modeCursor]
  if selMode and selMode.icon then
    PokedexChrome.drawCategoryIcon(selMode.icon, 168, 88)
  end

  -- pokefirered/src/pokedex_screen.c:407-435, :1031-1035
  if Pokedex.modeScroll > 0 then
    PokedexChrome.drawUpArrow(200, 19)
  end
  if Pokedex.modeScroll < #Pokedex.MODES - maxVisible then
    PokedexChrome.drawDownArrow(200, 141)
  end

  -- Bottom Bar Controls: {DPAD_UPDOWN}PICK   {A_BUTTON}OK
  PokedexChrome.drawControlInfo(RomText.plain("gText_PickOK"), 236, 146)
end

--- 2. Pokémon List Screen (9 Rows)
local function draw_ordered_list()
  local dex = Pokedex._dex
  PokedexChrome.drawPaperBg()

  -- Top Header Bar: POKéMON LIST (centered, y=2)
  PokedexChrome.drawHeader(RomText.plain("gText_PokemonListNoColor"), nil, 2)

  local list = PokedexData.getOrderList(Pokedex.currentOrder, dex)
  local total = #list
  local textColors = { fg = { 0x18/255, 0x18/255, 0x18/255, 1 }, shadow = { 0xD0/255, 0xD0/255, 0xD0/255, 1 } }

  -- 9 visible rows (y = 18 + (i - 1) * 14)
  for i = 1, LIST_VISIBLE do
    local idx = Pokedex.listScroll + i
    if idx > total then break end

    local rowY = 18 + (i - 1) * 14
    local sp = list[idx]
    local seen = Dex.isSeen(dex, sp)
    local caught = Dex.isCaught(dex, sp)

    if idx == Pokedex.listCursor then
      -- Black cursor triangle at x=20
      love.graphics.setColor(0x18/255, 0x18/255, 0x18/255, 1)
      love.graphics.polygon("fill",
        20, rowY + 3,
        25, rowY + 7,
        20, rowY + 11
      )
    end

    -- Number: №001 (FONT_SMALL at x=28)
    local natId = Pokemon.national(sp) or 0
    local num = (Pokedex.currentOrder == "numerical_kanto") and sp or natId
    local numStr = string.format("№%03d", num)
    FrlgFont.draw(numStr, 28, rowY + 1, {
      small = true,
      colors = textColors,
    })

    -- Caught Poké Ball icon at x=56
    if caught then
      PokedexChrome.drawCaughtMarker(56, rowY + 1)
    end

    -- Name / dashes at x=72 (FONT_NORMAL)
    -- src/pokedex_screen.c:1396
    local nameStr = seen and species_label(sp) or RomText.plain("gText_5Dashes")
    FrlgFont.draw(nameStr, 72, rowY, {
      colors = textColors,
    })

    -- Type badges on right side if caught (Type 1 at x=136, Type 2 at x=168)
    if caught then
      local t = Pokemon.types and Pokemon.types(sp)
      if t and t[1] then
        PokedexChrome.drawTypeBadge(t[1], 136, rowY + 1)
      end
      if t and t[2] and t[2] ~= t[1] then
        PokedexChrome.drawTypeBadge(t[2], 168, rowY + 1)
      end
    end
  end

  -- Scroll Down Arrow at x=200, y=141
  if Pokedex.listScroll + LIST_VISIBLE < total then
    PokedexChrome.drawDownArrow(200, 141)
  end
  if Pokedex.listScroll > 0 then
    PokedexChrome.drawUpArrow(200, 19)
  end

  -- Bottom Bar Controls: {DPAD_UPDOWN}PICK   {A_BUTTON}OK   {B_BUTTON}CANCEL
  PokedexChrome.drawControlInfo(RomText.plain("gText_PickOKExit"), 236, 146)
end

-- pokefirered/src/pokedex_screen.c:2960
function Pokedex.controlInfoForDataPage(screen)
  if screen == "registration" then
    return nil, RomText.plain("gText_Next")
  end
  return RomText.plain("gText_Cry"), RomText.plain("gText_NextDataCancel")
end

local function unitTexts(sp, caught)
  local memo = Pokedex._unitTexts
  if memo and memo.sp == sp and memo.caught == caught then return memo end
  local Units = require("src.core.game3.pokedex_units")
  local metric = Units.metric(sp)
  memo = { sp = sp, caught = caught }
  if metric then
    memo.height = caught and Units.height(metric) or Units.unknownHeight()
    memo.weight = caught and Units.weight(metric) or Units.unknownWeight()
  end
  Pokedex._unitTexts = memo
  return memo
end

--- 3. Detailed Data Entry Screen (Page 1: Specs & Flavor Text, Page 2: Size Chart & Area Map)
local function draw_data_screen()
  local dex = Pokedex._dex
  local sp = Pokedex._regSpecies or Pokedex.selectedSpecies
  local natId = Pokemon.national(sp) or 0
  local dispNum = (Pokedex.currentOrder == "numerical_kanto") and sp or natId
  local name = species_label(sp)
  local entry = PokedexChrome.getEntry(sp)
  local isCaught = Dex.isCaught(dex, sp)
  local isPage2 = (Pokedex.dataPage == 2)

  -- Authentic pret Pokédex card text colors
  local upperColors = {
    fg = { 0, 0, 0, 1 },
    shadow = { 230 / 255, 222 / 255, 197 / 255, 1 },
  }
  local lowerColors = {
    fg = { 0, 0, 0, 1 },
    shadow = { 197 / 255, 180 / 255, 139 / 255, 1 },
  }

  if not isPage2 then
    -- ================= PAGE 1: SPECS & FLAVOR TEXT =================
    -- 1. Card Background Chassis (240x160 FRLG exact tilemap card)
    PokedexChrome.drawDataCardBg()

    -- 2. Top Header Bar
    if Pokedex.subScreenPrev == "category_grid" then
      PokedexChrome.drawHeader(category_title(Pokedex.currentCategory), 8, 2)
      PokedexChrome.drawHeader(page_label(1, 2), 176, 2)
    else
      PokedexChrome.drawHeader(RomText.plain("gText_PokemonListNoColor"), nil, 2)
    end

    -- 3. Top Specs Window (sWindowTemplate_DexEntry_SpeciesStats at x=16, y=24)
    -- Line 1 (y = 32): Dex No in FONT_SMALL at x=16; Species Name in FONT_NORMAL at x=44
    local noStr = string.format("№%03d", dispNum)
    FrlgFont.draw(noStr, 16, 32, { small = true, colors = upperColors })
    FrlgFont.draw(name, 44, 32, { small = false, colors = upperColors })

    -- Line 2 (y = 48): Category in FONT_SMALL at x=16
    -- src/pokedex_screen.c:2694
    local catStr = isCaught and entry.categoryName or (string.rep("?", 11) .. RomText.plain("gText_PokedexPokemon"))
    FrlgFont.draw(catStr, 16, 48, { small = true, colors = upperColors })

    -- Line 3 (y = 60): HT in FONT_SMALL at x=16; Height value at x=46
    FrlgFont.draw(RomText.plain("gText_HT"), 16, 60, { small = true, colors = upperColors })
    local units = unitTexts(sp, isCaught)
    local htStr = units.height or (isCaught and (entry.heightFormatted or " ??'??\"") or " ??'??\"")
    FrlgFont.draw(htStr, 46, 60, { small = true, colors = upperColors })

    -- Line 4 (y = 72): WT in FONT_SMALL at x=16; Weight value at x=46
    FrlgFont.draw(RomText.plain("gText_WT"), 16, 72, { small = true, colors = upperColors })
    -- src/pokedex_screen.c:2834
    local wtStr = units.weight or (isCaught and entry.weightFormatted or ("????.? " .. RomText.plain("gText_Lbs")))
    FrlgFont.draw(wtStr, 46, 72, { small = true, colors = upperColors })

    -- Footprint (16x16) at screen x=104, y=64 (window x=88, y=40)
    if isCaught then
      PokedexChrome.drawFootprint(sp, 104, 64)
    end

    -- Front Sprite (64x64) at screen x=152, y=24 (sWindowTemplate_DexEntry_MonPic at x=152, y=24)
    local pic = Pokemon.dexFrontPic(sp, Dex.defaultPersonality(Pokedex._dex, sp))
    if pic and pic.image then
      love.graphics.setColor(1, 1, 1, 1)
      love.graphics.draw(pic.image, 152, 24)
    end

    -- 4. Bottom Flavor Text Window (sWindowTemplate_DexEntry_FlavorText at x=0, y=88, w=240, h=56)
    if isCaught then
      local desc = entry.description
      if desc and #desc > 0 then
        local maxW = FrlgFont.measure(desc)
        local startX = math.max(0, math.floor((240 - maxW) / 2))
        FrlgFont.draw(desc, startX, 96, {
          colors = lowerColors,
          linePitch = 14,
          maxWidth = 240,
        })
      end
    end

    -- 5. Bottom Bar Controls
    local cryHint, controlInfo = Pokedex.controlInfoForDataPage(Pokedex.screen)
    if cryHint then
      PokedexChrome.drawControlInfoLeft(cryHint, 8, 146)
    end
    PokedexChrome.drawControlInfo(controlInfo, 236, 146)

  else
    -- ================= PAGE 2: SIZE CHART & AREA MAP =================
    -- 1. Area Card Background Chassis (240x160 white card with inset size box)
    PokedexChrome.drawAreaCardBg()

    -- 2. Top Header Bar
    if Pokedex.subScreenPrev == "category_grid" then
      PokedexChrome.drawHeader(category_title(Pokedex.currentCategory), 8, 2)
      PokedexChrome.drawHeader(page_label(2, 2), 176, 2)
    else
      PokedexChrome.drawHeader(RomText.plain("gText_PokemonListNoColor"), nil, 2)
    end

    -- 3. Top Left: Mon Icon (32x32) at (14, 20)
    local icon = Pokemon.dexIcon(sp, Dex.defaultPersonality(Pokedex._dex, sp))
    if icon and icon.image then
      local q = icon.quads and icon.quads[0]
      love.graphics.setColor(1, 1, 1, 1)
      if q then
        love.graphics.draw(icon.image, q, 14, 20)
      else
        love.graphics.draw(icon.image, 14, 20)
      end
    end

    -- Top Left: Dex No & Species Name
    local noStr = string.format("№%03d", dispNum)
    FrlgFont.draw(noStr, 48, 16, { small = true, colors = upperColors })
    FrlgFont.draw(name, 51, 28, { small = false, colors = upperColors })

    -- Top Left: Type Badges (at x=48, y=42)
    if isCaught then
      local t = Pokemon.types and Pokemon.types(sp)
      local t1 = t and t[1]
      local t2 = t and t[2]
      if t1 then
        PokedexChrome.drawTypeBadge(t1, 48, 42)
      end
      if t2 and t2 ~= t1 then
        PokedexChrome.drawTypeBadge(t2, 80, 42)
      end
    end

    -- 4. Left Bottom: SIZE Title & Size Comparison Silhouettes
    -- pokefirered/src/pokedex_screen.c:648
    local sizeW = FrlgFont.measure(RomText.plain("gText_Size"), { small = true })
    FrlgFont.draw(RomText.plain("gText_Size"), 16 + math.floor((80 - sizeW) / 2), 60, { small = true, colors = upperColors })

    if isCaught then
      -- pokefirered/src/pokedex_screen.c:3107
      local pic = Pokemon.dexFrontPic(sp, Dex.defaultPersonality(Pokedex._dex, sp))
      if pic and pic.image then
        PokedexChrome.drawSilhouette(pic.image, 40, 104 + (entry.pokemonOffset or 0),
          Pokedex.silhouetteScale(entry.pokemonScale), Pokedex.silhouetteScale(entry.pokemonScale), 32, 32)
      end

      -- pokefirered/src/pokedex_screen.c:3114
      local trainerImg = PokedexChrome.getTrainerPic(Pokedex.playerGender())
      if trainerImg then
        PokedexChrome.drawSilhouette(trainerImg, 80, 104 + (entry.trainerOffset or 0),
          Pokedex.silhouetteScale(entry.trainerScale), Pokedex.silhouetteScale(entry.trainerScale), 32, 32)
      end
    end

    -- 5. Right: AREA Title & Region Map
    -- pokefirered/src/pokedex_screen.c:658
    local areaW = FrlgFont.measure(RomText.plain("gText_Area"), { small = true })
    FrlgFont.draw(RomText.plain("gText_Area"), 136 + math.floor((96 - areaW) / 2), 52, { small = true, colors = upperColors })

    -- pokefirered/src/pokedex_screen.c:678
    local mapX, mapY = 136, 64
    PokedexChrome.drawMap("kanto", mapX, mapY)

    -- pokefirered/src/pokedex_screen.c:3129
    local drawn = 0
    for _, aKey in ipairs(PokedexData.getWildAreasForSpecies(sp)) do
      if PokedexData.getAreaMapKey(aKey) == "kanto" then
        local m = PokedexData.getAreaMarker(aKey)
        if m then
          PokedexChrome.drawAreaMarker(m.shape, mapX + (m.x - 32), mapY + m.y)
          drawn = drawn + 1
        end
      end
    end

    -- pokefirered/src/pokedex_screen.c:3130
    if drawn == 0 then
      -- Area Unknown Wide Ellipse
      local ellipseImg = PokedexChrome.getImage("blit_wide_ellipse")
      if ellipseImg then
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(ellipseImg, mapX + 4, mapY + 28)
      end
      local unkW = FrlgFont.measure(RomText.plain("gText_AreaUnknown"), { small = true })
      FrlgFont.draw(RomText.plain("gText_AreaUnknown"), mapX + math.floor((96 - unkW) / 2), mapY + 29, {
        small = true,
        colors = upperColors,
      })
    end

    -- 6. Bottom Bar Controls on Page 2
    PokedexChrome.drawControlInfoLeft(RomText.plain("gText_Cry"), 8, 146)
    PokedexChrome.drawControlInfo(RomText.plain("gText_CancelPreviousData"), 236, 146)
  end
end

--- 4. Habitat Category Screen (Pulsing Spotlight Disc & Mini Card)
local function draw_habitat_grid()
  local dex = Pokedex._dex

  -- Solid warm beige background (#E8E0CE)
  love.graphics.setColor(232/255, 224/255, 206/255, 1)
  love.graphics.rectangle("fill", 0, 0, 240, 160)

  PokedexChrome.drawBars()

  local catKey = Pokedex.currentCategory
  local title = category_title(catKey)
  local pages = PokedexData.getUnlockedCategoryPages(catKey, dex)
  local maxPages = math.max(1, #pages)
  Pokedex.categoryPage = math.max(1, math.min(Pokedex.categoryPage, maxPages))
  local curMons = (pages[Pokedex.categoryPage] and pages[Pokedex.categoryPage].mons) or {}
  local numMons = #curMons
  if numMons == 0 then numMons = 1 end
  Pokedex.categorySlot = math.max(1, math.min(Pokedex.categorySlot, numMons))

  -- Header Bar (y=2)
  PokedexChrome.drawHeader(title, 8, 2)
  PokedexChrome.drawHeader(page_label(Pokedex.categoryPage, maxPages), 176, 2)

  Pokedex.spotlightTimer = Pokedex.spotlightTimer + 0.05

  local layout = CATEGORY_PAGE_COORDS[numMons] or CATEGORY_PAGE_COORDS[1]

  for slot = 1, numMons do
    local sp = curMons[slot]
    local coords = layout[slot]
    if sp and coords then
      local isSelected = (slot == Pokedex.categorySlot)
      local seen = Dex.isSeen(dex, sp)
      local caught = Dex.isCaught(dex, sp)

      -- Pulsing Spotlight Disc behind mon sprite (selected pulses, unselected stays idle)
      PokedexChrome.drawHabitatSpotlight(coords.circle.x, coords.circle.y, 32, Pokedex.spotlightTimer, isSelected)

      -- Pokémon Front Sprite
      if seen then
        local pic = Pokemon.dexFrontPic(sp, Dex.defaultPersonality(Pokedex._dex, sp))
        if pic and pic.image then
          love.graphics.setColor(1, 1, 1, 1)
          love.graphics.draw(pic.image, coords.pic.x, coords.pic.y)
        end
      else
        FrlgFont.draw("?", coords.pic.x + 26, coords.pic.y + 24, { color = { 0.4, 0.4, 0.4, 1 } })
      end

      -- Mini Page Card
      PokedexChrome.drawMiniCard(sp, coords.card.x, coords.card.y, caught, seen, isSelected)
    end
  end

  -- Side Page Flip Arrows
  if Pokedex.categoryPage < maxPages then
    PokedexChrome.drawSideArrow("right", 222, 74)
  end
  if Pokedex.categoryPage > 1 then
    PokedexChrome.drawSideArrow("left", 10, 74)
  end

  -- src/pokedex_screen.c:2386
  PokedexChrome.drawControlInfo(RomText.plain("gText_PickFlipPageCheckCancel"), 236, 146)
end

function Pokedex.draw()
  if not Pokedex.open then return end

  if Pokedex.screen == "mode_select" then
    draw_mode_select()
  elseif Pokedex.screen == "category_grid" then
    draw_habitat_grid()
  elseif Pokedex.screen == "ordered_list" then
    draw_ordered_list()
  elseif Pokedex.screen == "data" or Pokedex.screen == "registration" then
    draw_data_screen()
  end
  if Pokedex._regPal then require("src.ui.game3.rse.scene_kit").drawFade(Pokedex._regPal, 0) end
  ScreenFade.draw(Pokedex)
end

return Pokedex
