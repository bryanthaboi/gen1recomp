-- Text renderer using the real extracted font sheets and charmap.
-- Glyphs live on *pages*: font.png holds codes $80-$FF, font_extra.png
-- $60-$7F (borders etc), and a mod registers more (a kana block at $100,
-- a replacement sheet for an existing page) through the font registry,
-- which merges into data.font.pages.  A page may set its own `advance`
-- for variable-width text; the default is the GB's flat 8px.
-- The charmap is matched greedily (longest sequence first) so multi-byte
-- UTF-8 chars and ligature glyphs like 'd 'l 's map to single glyphs.
--
-- A translation may instead set data.font.ttf and render its text through a
-- real TTF (the bundled Plain Pixel by default), so a script that would need
-- hundreds of page tiles works out of the box.  Single characters then draw
-- from the TTF; multi-character charmap sequences (<PK>, the 'd ligatures)
-- and the sub-0x80 chrome glyphs (borders, arrows) keep their tiles, which
-- is why the box border never depends on the TTF's coverage.

local Assets = require("src.render.Assets")

local Font = {}

local GLYPH = 8

-- engine/gfx/load_font.asm:29 LoadFrame: TEXTBOX_FRAME_TILES tiles at $79, one
-- row of Frames per wTextboxFrame.
local FRAME_BASE = 0x79
local FRAME_TILES = 6

-- TTF glyph codes are the Unicode codepoint offset far above any page base,
-- so they flow through the same span/encode/drawCode pipeline as tiles.
local TTF_BASE = 0x400000
Font.TTF_BASE = TTF_BASE

-- The engine's bundled TTF (assets/fonts/plainpixel/README.md: CC-BY 4.0,
-- Douglas Vautour).  data.font.ttf.file overrides for a mod-shipped font.
-- 15 is the font's design em: its glyphs only rasterize at their true
-- pixel size (5x11 base, 11x11 double-width) at multiples of 15; at any
-- other size they downscale unevenly (at 11, M comes out 4px and A 5px).
Font.PLAINPIXEL = "assets/fonts/plainpixel/PlainPixel-Regular.ttf"
Font.PLAINPIXEL_SIZE = 15

local state
local loadedFrom
local currentFrame = 1

-- Optional HD TTF text overlay (opt-in via Font.setHD(true), off by default).
-- When enabled with a TTF font registered, glyphs drawn onto a low-res UI
-- canvas are queued instead of rasterized at 8x8, pruned when covered by a
-- later Font.drawBox, and rendered crisp at native display scale during
-- Renderer:endFrame().
local hdEnabled = false
local hdQueue = {}
local hdFontCache = {}

function Font.setHD(enabled)
  hdEnabled = not not enabled
  if not hdEnabled then
    hdQueue = {}
  end
end

function Font.hdActive()
  return hdEnabled and state ~= nil and state.ttf ~= nil
end

function Font.beginHD()
  hdQueue = {}
end

local function hdFontFor(px)
  local path = state and state.ttf and state.ttf.file
  if not path then return nil end
  local size = math.max(12, math.floor(px + 0.5))
  local key = path .. ":" .. size
  local hit = hdFontCache[key]
  if hit ~= nil then return hit or nil end
  local ok, f = pcall(love.graphics.newFont, path, size)
  if ok and f then
    if f.setFilter then pcall(f.setFilter, f, "linear", "linear") end
    hdFontCache[key] = f
    return f
  end
  hdFontCache[key] = false
  return nil
end

local function isWideCodepoint(cp)
  if not cp then return true end
  return cp >= 0x1100
end

local function asciiAdvanceUnits(ch)
  if ch == "i" or ch == "l" or ch == "I" or ch == "." or ch == ","
     or ch == ":" or ch == ";" or ch == "'" or ch == "!" or ch == "|" then
    return 2.6
  elseif ch == " " or ch == "t" or ch == "r" or ch == "f" or ch == "j"
     or ch == "[" or ch == "]" or ch == "(" or ch == ")" then
    return 3.4
  elseif ch == "m" or ch == "w" or ch == "M" or ch == "W" or ch == "%" then
    return 6.4
  else
    return 4.8
  end
end

local function pruneHDQueueRect(x0, y0, x1, y1)
  local out = {}
  local curCanvas = love.graphics and love.graphics.getCanvas
    and love.graphics.getCanvas() or nil
  for i = 1, #hdQueue do
    local item = hdQueue[i]
    if item.canvas == curCanvas and item.x >= x0 and item.x < x1
       and item.y >= y0 and item.y < y1 then
      -- covered by newly drawn box background
    else
      out[#out + 1] = item
    end
  end
  hdQueue = out
end

function Font.flushHD(uox, uoy, Ux, Uy, veil, placed, mainCanvas, splitInfo)
  if not hdEnabled or #hdQueue == 0 then
    hdQueue = {}
    return
  end
  local alphaMul = 1
  if type(veil) == "table" then
    local va = (#veil >= 4 and veil[4]) or veil[2] or 0
    if type(va) == "number" and va > 0 then
      alphaMul = math.max(0, 1 - va)
    end
  end
  if alphaMul <= 0.01 then
    hdQueue = {}
    return
  end
  local scaleY = Uy or 1
  local scaleX = Ux or scaleY
  local pxSize = math.max(12, math.floor(GLYPH * scaleY * 1.05 + 0.5))
  local font = hdFontFor(pxSize)
  if not font then
    hdQueue = {}
    return
  end
  local prevFont = love.graphics.getFont()
  local pr, pg, pb, pa = love.graphics.getColor()
  love.graphics.setFont(font)
  local fh = font:getHeight()
  local vPad = (GLYPH * scaleY - fh) * 0.5
  local hasPlaced = placed and #placed > 0
  local splitY = splitInfo and splitInfo.splitRow and (splitInfo.splitRow * GLYPH) or nil
  for i = 1, #hdQueue do
    local item = hdQueue[i]
    local a = item.a * alphaMul
    if a > 0.01 then
      -- Follow dynamic UI anchors (uiLayout="dynamic", extended battle HUD)
      -- and split-screen row shifts so HD text stays aligned with its box.
      local baseX, baseY = uox, uoy
      local clipX1, clipY1, clipX2, clipY2 = nil, nil, nil, nil
      if hasPlaced then
        for k = #placed, 1, -1 do
          local p = placed[k]
          local anc = p.a
          local aCanvas = anc.canvas or mainCanvas
          if (item.canvas == nil or aCanvas == nil or item.canvas == aCanvas)
             and item.x >= anc.x and item.x < anc.x + anc.w
             and item.y >= anc.y and item.y < anc.y + anc.h then
            baseX = p.dx - anc.x * scaleX
            baseY = p.dy - anc.y * scaleY
            clipX1, clipY1 = p.dx, p.dy
            clipX2, clipY2 = p.dx + p.dw, p.dy + p.dh
            break
          end
        end
      elseif splitY and item.y < splitY then
        baseX = splitInfo.splitUox
      end
      love.graphics.setColor(item.r, item.g, item.b, a)
      local drawX = baseX + item.x * scaleX
      local drawY = baseY + item.y * scaleY + vPad
      local slotUnits = item.wide and GLYPH or asciiAdvanceUnits(item.ch)
      local slotW = slotUnits * scaleX
      local gw = font:getWidth(item.ch)
      drawX = drawX + (slotW - gw) * 0.5
      if item.sc then
        local sx1 = baseX + item.sc[1] * scaleX
        local sy1 = baseY + item.sc[2] * scaleY
        local sx2 = sx1 + item.sc[3] * scaleX
        local sy2 = sy1 + item.sc[4] * scaleY
        if clipX1 then
          sx1 = math.max(sx1, clipX1)
          sy1 = math.max(sy1, clipY1)
          sx2 = math.min(sx2, clipX2)
          sy2 = math.min(sy2, clipY2)
        end
        love.graphics.setScissor(sx1, sy1, math.max(0, sx2 - sx1), math.max(0, sy2 - sy1))
      elseif clipX1 then
        love.graphics.setScissor(clipX1, clipY1, math.max(0, clipX2 - clipX1), math.max(0, clipY2 - clipY1))
      else
        love.graphics.setScissor()
      end
      love.graphics.print(item.ch, math.floor(drawX + 0.5), math.floor(drawY + 0.5))
      if item.bold then
        love.graphics.print(item.ch, math.floor(drawX + 1.5), math.floor(drawY + 0.5))
      end
    end
  end
  love.graphics.setScissor()
  love.graphics.setColor(pr, pg, pb, pa)
  if prevFont then love.graphics.setFont(prevFont) end
  hdQueue = {}
end

-- the two vanilla pages as the legacy def spells them, so a cache that
-- predates the pages table still loads and a mod that registers only one
-- page replaces just that one
local function pagesOf(def)
  local pages = {}
  if def.image then
    pages.main = { image = def.image, base = def.mainBase or 0x80,
                   glyphsPerRow = def.glyphsPerRow or 16 }
  end
  if def.imageExtra then
    pages.extra = { image = def.imageExtra, base = def.extraBase or 0x60,
                    glyphsPerRow = def.glyphsPerRow or 16 }
  end
  -- Gen 2 keeps two sheets for the same VRAM slot: LoadFontsExtra puts
  -- FontExtra at $60 and LoadFontsBattleExtra puts FontBattleExtra there
  -- instead.  They are genuinely different glyphs -- $6e is "Lv" in one and
  -- the bold ":L" in the other -- so the battle sheet is loaded as its own
  -- page and Font.useBattleExtra swaps which one $60 resolves to.
  if def.imageBattleExtra then
    pages.battleExtra = { image = def.imageBattleExtra,
                          base = def.extraBase or 0x60,
                          glyphsPerRow = def.glyphsPerRow or 16,
                          inactive = true }
  end
  for id, page in pairs(def.pages or {}) do
    if type(page) == "table" and page.image then pages[id] = page end
  end
  return pages
end

-- ttf.tiles as a lookup keyed by charmap sequence.  Accepts a plain string
-- ("0123456789"), which is split into UTF-8 characters, or a list of
-- sequences ({ "0", "1", "<PK>" }) when a multi-character macro is meant.
local function tileSet(spec)
  local set = {}
  if type(spec) == "table" then
    for _, seq in ipairs(spec) do set[tostring(seq)] = true end
  elseif type(spec) == "string" then
    -- split on UTF-8 lead bytes rather than utf8Decode, which this file
    -- declares further down and would be nil here
    local i, n = 1, #spec
    while i <= n do
      local last = i
      if spec:byte(i) >= 0xC0 then
        local k = i + 1
        while k <= n do
          local b = spec:byte(k)
          if b < 0x80 or b > 0xBF then break end
          last, k = k, k + 1
        end
      end
      set[spec:sub(i, last)] = true
      i = last + 1
    end
  end
  return set
end

local resetTextCaches, resetWidthCache

function Font.load(data)
  loadedFrom = data
  hdFontCache = {}
  hdQueue = {}
  -- a new charmap / page set / TTF: every cached encode and width is stale
  if resetTextCaches then resetTextCaches() end
  local def = data.font
  state = { def = def, pages = {}, order = {}, byFirstByte = {} }
  for id, page in pairs(pagesOf(def)) do
    local ok, img = pcall(Assets.image, page.image)
    if ok then
      local iw, ih = img:getDimensions()
      local perRow = page.glyphsPerRow or math.floor(iw / GLYPH)
      local quads = {}
      for i = 0, perRow * math.floor(ih / GLYPH) - 1 do
        quads[i] = love.graphics.newQuad((i % perRow) * GLYPH,
          math.floor(i / perRow) * GLYPH, GLYPH, GLYPH, iw, ih)
      end
      local entry = { id = id, image = img, quads = quads,
                      base = page.base, advance = page.advance or GLYPH }
      state.pages[id] = entry
      -- An inactive page is loaded but not in the resolution order until
      -- something swaps it in; see Font.useBattleExtra.
      if not page.inactive then
        state.order[#state.order + 1] = entry
      end
    end
  end
  -- Frames as its own sheet, one row per style (gfx/font.asm:10).  Without it
  -- the extra page's baked-in row 0 answers $79-$7e, which is frame 1.
  state.frameBase = def.frameBase or FRAME_BASE
  state.frameTiles = def.frameTiles or FRAME_TILES
  if def.imageFrames then
    local ok, img = pcall(Assets.image, def.imageFrames)
    if ok and img then
      local iw, ih = img:getDimensions()
      state.framePages = {}
      for row = 0, math.floor(ih / GLYPH) - 1 do
        local quads = {}
        for t = 0, state.frameTiles - 1 do
          quads[t] = love.graphics.newQuad(t * GLYPH, row * GLYPH,
            GLYPH, GLYPH, iw, ih)
        end
        state.framePages[row + 1] = { id = "frames", image = img,
          quads = quads, base = state.frameBase, advance = GLYPH }
      end
    end
  end

  -- highest base first: a code resolves against the last page that starts
  -- at or below it, which is exactly what the old main/extra chain did
  table.sort(state.order, function(a, b) return a.base > b.base end)

  -- Bucket the charmap by first byte for fast greedy matching, longest
  -- sequence first *within* each bucket.  The sort is ours rather than
  -- the extractor's: a mod's page ships its own entries and nothing has
  -- put them in length order.
  local function bucket(entry)
    if type(entry) ~= "table" or type(entry.seq) ~= "string"
        or entry.seq == "" then return end
    local b = entry.seq:byte(1)
    state.byFirstByte[b] = state.byFirstByte[b] or {}
    table.insert(state.byFirstByte[b], entry)
  end
  for _, entry in ipairs(def.charmap or {}) do bucket(entry) end
  for _, page in pairs(def.pages or {}) do
    for _, entry in ipairs(type(page) == "table" and page.charmap or {}) do
      bucket(entry)
    end
  end
  for _, entries in pairs(state.byFirstByte) do
    table.sort(entries, function(a, b) return #a.seq > #b.seq end)
  end

  Font.BORDER = {}
  for key, code in pairs(Font.DEFAULT_BORDER) do Font.BORDER[key] = code end
  for key, code in pairs(def.border or {}) do Font.BORDER[key] = code end

  -- TTF mode.  All fields optional: {} means "the bundled Plain Pixel at
  -- its native 11px".  A failed load logs and falls back to tiles, so a
  -- typo'd path degrades exactly like a missing page image does above.
  if type(def.ttf) == "table" then
    local file = def.ttf.file or Font.PLAINPIXEL
    local size = def.ttf.size or Font.PLAINPIXEL_SIZE
    -- The game renders into a pixel-exact canvas, so keep the TTF rasterizer
    -- on that same 1x grid instead of inheriting the window DPI on mobile.
    local ok, obj = pcall(love.graphics.newFont, file, size, "mono", 1)
    if ok and obj then
      -- nearest keeps the pixel font crisp under the integer UI scale
      if obj.setFilter then pcall(obj.setFilter, obj, "nearest", "nearest") end
      state.ttf = {
        font = obj, file = file,
        -- the font's own advances already carry a 1px gap at its design
        -- size; spacing adds to (or, negative, takes from) every advance
        spacing = def.ttf.spacing or 0,
        -- bold double-prints each glyph at a 1px offset, for fonts whose
        -- single-pixel strokes read too light against the tile art
        bold = def.ttf.bold == true,
        -- glyphs are taller than the 8px cell (11px base, and the em box
        -- reserves even more for vertical extension); anchor the font's
        -- baseline to the tile font's, which sits on row 7 of the cell, so
        -- caps line up and descenders hang below as the GB font's own do
        yOffset = def.ttf.yOffset or (obj.getBaseline
          and (GLYPH - 1 - obj:getBaseline()) or (GLYPH - obj:getHeight())),
        -- Single characters that keep their ROM tile instead of coming from
        -- the TTF.  A CJK translation sizes the font so a kana fills the 8px
        -- cell, which leaves Latin narrower than the tile font it replaces:
        -- the numbers in a right-aligned column (the party menu's ":L12" over
        -- "34/ 34") then no longer land where the 8px-per-character layout put
        -- them.  Naming "0123456789" here keeps digits on the vanilla tiles --
        -- identical to the English build -- while kana still come from the
        -- font.  Sequence keys, so "é" or a "<PK>" macro can be listed too.
        tiles = tileSet(def.ttf.tiles),
        widths = {}, chars = {},
      }
    else
      require("src.core.Logger").warn("font: could not load ttf %q (%s)",
        tostring(file), tostring(obj))
    end
  end
end

function Font.ttfActive()
  return state ~= nil and state.ttf ~= nil
end

-- re-run load against the data it last saw, so hot reload picks up an
-- edited sheet or a newly merged page
function Font.invalidate()
  if loadedFrom then Font.load(loadedFrom) end
end

Assets.register(Font.invalidate)

-- How many tiles LoadFontsBattleExtra actually swaps: `lb bc, BANK(...), 25`
-- covers $60-$78 and then `jr LoadFrame` puts the textbox frame back at
-- $79-$7e and the blank at $7f (engine/gfx/load_font.asm).  The border glyphs
-- are therefore the SAME tiles on a battle-sheet screen as everywhere else,
-- which is why the swap stops short of them.
local BATTLE_EXTRA_TILES = 25

-- the page a glyph code draws from, or nil when nothing covers it
local function pageFor(code)
  if not state then return nil end
  -- LoadFrame runs after both extra sheets, so $79-$7e is the selected frame
  -- whatever else holds the $60 slot (load_font.asm:20, :27).
  local frames = state.framePages
  if frames and code >= state.frameBase
      and code < state.frameBase + state.frameTiles then
    local page = frames[currentFrame]
    if page then return page end
  end
  if state.battleExtra and state.pages.battleExtra then
    local swap = state.pages.battleExtra
    if code >= swap.base and code < swap.base + BATTLE_EXTRA_TILES then
      return swap
    end
  end
  for _, page in ipairs(state.order) do
    if code >= page.base then return page end
  end
  return nil
end

-- LoadFontsBattleExtra / LoadFontsExtra: which sheet the $60-$7f slot holds.
-- The battle screen and the party menu load the battle sheet, everything else
-- the normal one.  Returns the previous setting so a caller can restore it.
function Font.useBattleExtra(on)
  if not state then return false end
  local was = state.battleExtra or false
  state.battleExtra = on and true or false
  -- the swapped page may carry its own advance
  if state.battleExtra ~= was and resetWidthCache then resetWidthCache() end
  return was
end

function Font.battleExtraActive()
  return state ~= nil and state.battleExtra == true
end

-- engine/menus/options_menu.asm:475 UpdateFrame -> LoadFontsExtra -> LoadFrame.
-- Module state, not `state`: applyOptions runs before Font.load on boot
-- (src/core/Game2.lua Game2:load).
function Font.setFrame(index)
  local frame = math.floor(tonumber(index) or 1)
  if frame ~= currentFrame and resetWidthCache then resetWidthCache() end
  currentFrame = frame
end

function Font.frameIndex()
  return currentFrame
end

local SPACE = 0x7F

-- Decode one UTF-8 sequence: codepoint and the index of its last byte, or
-- nil on a malformed lead/continuation (the caller falls back to bytes).
local function utf8Decode(text, i)
  local b = text:byte(i)
  if not b then return nil, i end
  if b < 0x80 then return b, i end
  local cont, cp
  if b >= 0xF0 then cont, cp = 3, b - 0xF0
  elseif b >= 0xE0 then cont, cp = 2, b - 0xE0
  elseif b >= 0xC0 then cont, cp = 1, b - 0xC0
  else return nil, i end
  for k = i + 1, i + cont do
    local c = text:byte(k)
    if not c or c < 0x80 or c > 0xBF then return nil, i end
    cp = cp * 64 + (c - 0x80)
  end
  return cp, i + cont
end

local function utf8Encode(cp)
  if cp < 0x80 then return string.char(cp) end
  if cp < 0x800 then
    return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64)
  end
  if cp < 0x10000 then
    return string.char(0xE0 + math.floor(cp / 4096),
                       0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
  end
  return string.char(0xF0 + math.floor(cp / 262144),
                     0x80 + math.floor(cp / 4096) % 64,
                     0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

-- the character a TTF code draws, cached per code
local function ttfChar(ttf, code)
  local ch = ttf.chars[code]
  if not ch then
    ch = utf8Encode(code - TTF_BASE)
    ttf.chars[code] = ch
  end
  return ch
end

-- Text commands that place a fixed string rather than one tile.  '#' is
-- charmap.asm $54, and home/text.asm's handler for it writes the four
-- characters "POKé" -- which is why the cart's own strings spell POKéMON as
-- `db "      #MON"` (data/credits_strings.asm Credits_Staff) and why a
-- hand-ported string in this port may too.  One glyph per replacement
-- character comes back out of Font.split, all of them pinned to the byte the
-- command sits on so a cut never lands inside the expansion.
local MACRO_TEXT = { ["#"] = "POK\xc3\xa9" }

-- Segment text into glyph spans: `{ from, to, code }` byte ranges, one per
-- drawn glyph, code nil when the charmap has nothing.  A span is a whole
-- charmap sequence, so a multi-byte char ("é", "♂") and an ASCII ligature
-- ("<PK>", "'d") are each one glyph.
--
-- Every caller that *measures* or *cuts* text walks these instead of bytes.
-- "POKéMON" is 8 bytes and 7 glyphs: measuring it as 8 wraps lines that fit
-- (25 vanilla lines did), and cutting at byte 8 splits the é into two
-- invalid bytes that both draw as spaces.  That distinction is the whole
-- reason a non-English font can be shipped as a mod (#186, #245).
--
-- Safe before Font.load: with no charmap it falls back to UTF-8 lead-byte
-- boundaries, which is all a headless paginate needs.
function Font.split(text)
  local spans = {}
  local ttf = state and state.ttf
  local i, n = 1, #text
  while i <= n do
    -- A charmap entry for the same byte wins: a font that ships '#' as a real
    -- glyph is describing its own sheet, and the macro is only the fallback
    -- the vanilla charmap leaves room for.
    local macro = not (state and state.byFirstByte[text:byte(i)])
      and MACRO_TEXT[text:sub(i, i)]
    if macro then
      for _, sub in ipairs(Font.split(macro)) do
        spans[#spans + 1] = { from = i, to = i, code = sub.code }
      end
      i = i + 1
    else
      local span
      local candidates = state and state.byFirstByte[text:byte(i)]
      if candidates then
        for _, entry in ipairs(candidates) do
          local len = #entry.seq
          if text:sub(i, i + len - 1) == entry.seq then
            if ttf and not ttf.tiles[entry.seq] then
              -- single characters belong to the TTF; only multi-character
              -- sequences (ligatures, <PK> macros) keep their tile mapping,
              -- plus anything the mod named in ttf.tiles (see Font.load)
              local cp, last = utf8Decode(entry.seq, 1)
              if cp and last == len then break end
            end
            span = { from = i, to = i + len - 1, code = entry.code }
            break
          end
        end
      end
      if not span and ttf then
        local cp, last = utf8Decode(text, i)
        if cp and cp >= 0x20 then
          span = { from = i, to = last, code = TTF_BASE + cp }
        end
      end
      if not span then
        -- Nothing matched.  Still keep a UTF-8 sequence whole, so a cut never
        -- lands mid-character even for a glyph we cannot draw.
        local last = i
        if text:byte(i) >= 0xC0 then
          local k = i + 1
          while k <= n do
            local b = text:byte(k)
            if b < 0x80 or b > 0xBF then break end
            last, k = k, k + 1
          end
        end
        span = { from = i, to = last }
      end
      spans[#spans + 1] = span
      i = span.to + 1
    end
  end
  return spans
end

-- How many leading spans fit in `budget` pixels.  Advances come from each
-- glyph's own page, so a variable-width page measures correctly.
function Font.spansFitting(spans, budget)
  local used, fit = 0, 0
  for _, span in ipairs(spans) do
    used = used + Font.advanceOf(span.code or SPACE)
    if used > budget then break end
    fit = fit + 1
  end
  return fit
end

-- Convert a text string into a list of glyph codes.  Unknown characters
-- render as space (and are reported once).
local reported = {}
local function encodeUncached(text)
  local codes = {}
  for _, span in ipairs(Font.split(text)) do
    local code = span.code
    if not code then
      local ch = text:sub(span.from, span.to)
      if not reported[ch] and text:byte(span.from) >= 32 then
        reported[ch] = true
        require("src.core.Logger").warn("font: no glyph for %q", ch)
      end
      code = SPACE
    end
    codes[#codes + 1] = code
  end
  return codes
end

-- Font.width/Font.draw run for the same few strings every frame, and
-- Font.split allocates a table per glyph.  The codes only depend on the
-- charmap and TTF that Font.load builds, so cache them per string until the
-- next load.  Widths also depend on which page answers a code (the frame
-- row, the battle-extra swap), so that cache is also dropped when either of
-- those changes.  Both are bounded: a cache past ENCODE_CACHE_MAX entries is
-- thrown away whole rather than tracked LRU.
local ENCODE_CACHE_MAX = 4096
-- Bumped whenever a cached encode or width may have changed (Font.load, a
-- frame or battle-sheet swap), for callers that keep their own copies.
Font.revision = 0
local encodeCache, encodeCount = {}, 0
local stockSplit = Font.split
local widthCache, widthCount = {}, 0

function resetWidthCache()
  widthCache, widthCount = {}, 0
  -- anything a caller derived from encode/width is stale too
  Font.revision = Font.revision + 1
end

function resetTextCaches()
  encodeCache, encodeCount = {}, 0
  resetWidthCache()
end

-- Returns the SHARED cached array: read it, never modify or keep it.
local function cachedCodes(text)
  -- a replaced split (a test double) is honoured and nothing is cached
  if Font.split ~= stockSplit then return encodeUncached(text) end
  local codes = encodeCache[text]
  if codes then return codes end
  codes = encodeUncached(text)
  if type(text) == "string" then
    if encodeCount >= ENCODE_CACHE_MAX then
      encodeCache, encodeCount = {}, 0
    end
    encodeCache[text] = codes
    encodeCount = encodeCount + 1
  end
  return codes
end

-- Returns a fresh array: callers (TextBox's typewriter lines) append to
-- and keep the list, so they must never be handed the cached one.
function Font.encode(text)
  local src = cachedCodes(text)
  local codes = {}
  for i = 1, #src do codes[i] = src[i] end
  return codes
end

local stockEncode = Font.encode

-- Number of glyphs `text` draws as (#Font.split(text), without the spans).
function Font.glyphCount(text)
  return #cachedCodes(text)
end

function Font.drawCode(code, x, y)
  local ttf = state and state.ttf
  if ttf and code >= TTF_BASE then
    local ch = ttfChar(ttf, code)
    if hdEnabled and love.graphics.getCanvas and love.graphics.getCanvas() ~= nil then
      local r, g, b, a = love.graphics.getColor()
      local sc = nil
      if love.graphics.getScissor then
        local sx, sy, sw, sh = love.graphics.getScissor()
        if sx and sy and sw and sh then sc = { sx, sy, sw, sh } end
      end
      -- Capture translated coordinates (e.g. classic overlays over wide battle).
      local gx, gy = x, y
      if love.graphics.transformPoint then
        gx, gy = love.graphics.transformPoint(x, y)
      end
      hdQueue[#hdQueue + 1] = {
        ch = ch,
        x = gx,
        y = gy,
        r = r, g = g, b = b, a = a,
        bold = ttf.bold,
        wide = isWideCodepoint(code - TTF_BASE),
        sc = sc,
        canvas = love.graphics.getCanvas(),
      }
      return
    end
    local prev = love.graphics.getFont()
    love.graphics.setFont(ttf.font)
    love.graphics.print(ch, x, y + ttf.yOffset)
    if ttf.bold then love.graphics.print(ch, x + 1, y + ttf.yOffset) end
    if prev then love.graphics.setFont(prev) end
    return
  end
  local page = pageFor(code)
  if not page then return end
  local quad = page.quads[code - page.base]
  if quad then love.graphics.draw(page.image, quad, x, y) end
end

-- how far the pen moves past a glyph; 8 unless its page says otherwise.
-- TTF glyphs answer with the font's own metrics (5px base, 11px for
-- double-width kana/CJK in Plain Pixel), which is what makes TextBox's
-- pixel-budget pagination fit more of a narrow script per line.
function Font.advanceOf(code)
  local ttf = state and state.ttf
  if ttf and code >= TTF_BASE then
    local w = ttf.widths[code]
    if not w then
      w = ttf.font:getWidth(ttfChar(ttf, code)) + ttf.spacing
        + (ttf.bold and 1 or 0)
      ttf.widths[code] = w
    end
    return w
  end
  local page = pageFor(code)
  return page and page.advance or GLYPH
end

local stockAdvanceOf = Font.advanceOf

-- Pixel width of a string (glyph advances, not UTF-8 byte length).
-- Multi-byte charmap entries like "¥" are one glyph; callers that
-- right-align with `#text * 8` mis-place them.
function Font.width(text)
  if Font.encode ~= stockEncode or Font.advanceOf ~= stockAdvanceOf
      or Font.split ~= stockSplit then
    -- a replaced encode/advanceOf/split (a test double, a mod) is still
    -- what gets measured, uncached
    local w = 0
    for _, code in ipairs(Font.encode(text)) do w = w + Font.advanceOf(code) end
    return w
  end
  local w = widthCache[text]
  if w then return w end
  w = 0
  local codes = cachedCodes(text)
  for i = 1, #codes do
    w = w + Font.advanceOf(codes[i])
  end
  if type(text) == "string" then
    if widthCount >= ENCODE_CACHE_MAX then resetWidthCache() end
    widthCache[text] = w
    widthCount = widthCount + 1
  end
  return w
end

-- Draw a plain single-line string at pixel (x, y).  Returns the width
-- drawn, which is #codes * 8 for every fixed-width page.
function Font.draw(text, x, y)
  local codes = Font.encode == stockEncode and cachedCodes(text)
    or Font.encode(text)
  local pen = x
  for i = 1, #codes do
    local code = codes[i]
    Font.drawCode(code, pen, y)
    pen = pen + Font.advanceOf(code)
  end
  return pen - x
end

-- Border glyph codes (font_extra.png, from charmap.asm $79-$7E).  A font
-- that draws its boxes from different glyphs sets data.font.border and
-- Font.load folds it over these; the table itself stays writable so a mod
-- can retheme one corner without shipping a whole page.
Font.DEFAULT_BORDER = {
  tl = 0x79, h = 0x7A, tr = 0x7B, v = 0x7C, bl = 0x7D, br = 0x7E,
}
Font.BORDER = {}
for key, code in pairs(Font.DEFAULT_BORDER) do Font.BORDER[key] = code end

-- Draw a Game Boy style bordered box in tile coordinates.
--
-- `fill` is an optional {r,g,b} in 0..255 for the interior.  White is the
-- right answer everywhere in Gen 1 and on nearly every Gold screen, because
-- the box is drawn from font-page tiles ($79-$7e plus the ' ' $7f interior,
-- all >= $60) and those take BG palette 0, whose colour 0 is white there.  A
-- host screen whose palette 0 colour 0 is NOT white has to say so: the
-- Pokegear's is `RGB 28, 31, 20` and its tile-attribute map sends everything
-- >= $60 to palette 0 (pokegold engine/pokegear/pokegear.asm TownMapPals,
-- gfx/pokegear/pokegear.pal), so a box pushed over the gear must come out on
-- the gear's cream paper, not as a white band.  Default stays white so no
-- existing call site changes.
function Font.drawBox(tx, ty, tw, th, fill)
  -- The interior is a fill, so it needs the color; everything after it
  -- is a glyph and needs the caller's.  Restoring is not cosmetic: the tile
  -- pages are black glyphs on transparent, so they come out black whatever
  -- the color is, and leaking white here was invisible for as long as every
  -- glyph was a tile.  TTF text is not immune -- it draws in the current
  -- color -- so a leaked white left every label printed after a box white on
  -- white.  On the summary screen that erased ATTACK/DEFENSE/SPEED/SPECIAL
  -- and TYPE1/TYPE2 while the numbers beside them, still tiles, stayed put.
  local r, g, b, a = love.graphics.getColor()
  if type(fill) == "table" and fill[1] and fill[2] and fill[3] then
    love.graphics.setColor(fill[1] / 255, fill[2] / 255, fill[3] / 255, 1)
  else
    love.graphics.setColor(1, 1, 1, 1)
  end
  love.graphics.rectangle("fill", tx * 8, ty * 8, tw * 8, th * 8)
  if hdEnabled and #hdQueue > 0 then
    local px0, py0, px1, py1 = tx * 8, ty * 8, (tx + tw) * 8, (ty + th) * 8
    if love.graphics.transformPoint then
      px0, py0 = love.graphics.transformPoint(px0, py0)
      px1, py1 = love.graphics.transformPoint(px1, py1)
    end
    pruneHDQueueRect(px0, py0, px1, py1)
  end
  love.graphics.setColor(r, g, b, a)
  local B = Font.BORDER
  Font.drawCode(B.tl, tx * 8, ty * 8)
  Font.drawCode(B.tr, (tx + tw - 1) * 8, ty * 8)
  Font.drawCode(B.bl, tx * 8, (ty + th - 1) * 8)
  Font.drawCode(B.br, (tx + tw - 1) * 8, (ty + th - 1) * 8)
  for i = 1, tw - 2 do
    Font.drawCode(B.h, (tx + i) * 8, ty * 8)
    Font.drawCode(B.h, (tx + i) * 8, (ty + th - 1) * 8)
  end
  for j = 1, th - 2 do
    Font.drawCode(B.v, tx * 8, (ty + j) * 8)
    Font.drawCode(B.v, (tx + tw - 1) * 8, (ty + j) * 8)
  end
end

return Font
