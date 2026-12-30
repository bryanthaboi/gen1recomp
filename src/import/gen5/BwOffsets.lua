-- Lookup table locations in the two supported English cartridges. Offsets
-- are relative to the unpacked program or overlay, not the cartridge file.
local layouts = {
  IRBO = {
    -- ARM9
    palettes=0x9a474, machines=0x9aaa0, itemArt=0x9ab6c, wordSets=0x9b7c8,
    -- Overlay 21
    fieldBase=0x2187f00, outbreaks=0x50ee8, normals=0x53aa0, planes=0x54258, quiz=0x557d0,
    badges=0x5156c, shopCounts=0x516de, pointCounts=0x51530,
    -- Overlays 110 and 181 share a base. The camera and colors are in 181.
    sceneBase=0x21b95a0, poses=0x1744, colors=0x15a0,
  },
  IRAO = {
    palettes=0x9a48c, machines=0x9aab8, itemArt=0x9ab84, wordSets=0x9b7e0,
    fieldBase=0x2187f20, outbreaks=0x50ee0, normals=0x53a98, planes=0x54250, quiz=0x557c8,
    badges=0x51564, shopCounts=0x516d6, pointCounts=0x51528,
    sceneBase=0x21b95c0, poses=0x1750, colors=0x15ac,
  },
}

return function(data)
  return assert(layouts[data:sub(13,16)], "Expected English Black or White")
end
