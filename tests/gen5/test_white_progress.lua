-- Run the same cartridge-driven campaign in a separate, in-memory profile.
-- WHITE_ROM=<IRAO> [WHITE_CHECKPOINT=<slot.lua>] luajit tests/gen5/test_white_progress.lua
return assert(loadfile("tests/gen5/test_black_progress.lua"))("white")
