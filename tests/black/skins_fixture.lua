-- Two-color test images. No artwork or save data in this fixture.
local tile=string.rep(string.char(17),32)..string.rep(string.char(34),32)
local pal=string.rep("\0\0\31\0\224\3\0\124",4)
return {
  gear=tile:rep(127)..tile:sub(1,32)..pal..string.rep("\0\0\1\0",384),
  dex=tile:rep(384)..pal:rep(16),
}
