-- WHITE_ROM runs the same capture, party replacement and loss cases in White.
return assert(loadfile("tests/gen5/test_black_final_battle.lua"))("white")
