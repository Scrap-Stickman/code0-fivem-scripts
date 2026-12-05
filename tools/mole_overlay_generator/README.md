# Beauty-mole overlay texture generator

`gen.py` generates replacement face-overlay textures (`mp_fm_faov_mole_XXX.dds`
plus a flat normal map) for GTA V / FiveM freemode peds. Each slot gets a single
solid near-black dot at a chosen UV position (above/below the mouth, cheek, under
the eye, chin), with an anti-aliased edge and a full mip chain, written as
DXT5 (diffuse) and DXT1 (normal) DDS files.

GTA overlays blend RGB rather than alpha, so the dot sits on an opaque mid-grey
background; tweak `BG`, `DOT` and the `SLOTS` table at the top to restyle.

```bash
pip install pillow
python gen.py          # writes ./dds/*.dds
```



Packing the DDS files into a `.ytd` for streaming is a separate step (e.g. with CodeWalker/OpenIV) and is not included.
