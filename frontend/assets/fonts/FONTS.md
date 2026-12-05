# Bundled fonts (RP1, D-043)

| File | Family | Source | Licence | Modification |
|---|---|---|---|---|
| `Outfit-Variable.ttf` | `Outfit` | google/fonts `ofl/outfit/Outfit[wght].ttf` (Version 1.100, upstream Outfitio/Outfit-Fonts), fetched 2026-10-23 | SIL OFL 1.1 (`Outfit-OFL.txt`), no Reserved Font Name | None. SHA-256 `fc7287273e66929776e2ba54f144fe699080bec29f61bf649d70d871468aeade` |
| `NotoNaskhArabic-Variable.ttf` | `NotoNaskhArabic` | google/fonts `ofl/notonaskharabic/NotoNaskhArabic[wght].ttf` (Version 2.021), fetched 2026-10-23, source SHA-256 `67b5a525a661b607971fbd3f96a81b89d3a768e74534fca84f18ac97e6fab72f` | SIL OFL 1.1 (`NotoNaskhArabic-OFL.txt`), no Reserved Font Name | Subset with fontTools: dropped U+0021–007E, U+00A1–024F and U+1E00–1EFF (280 code points, all present in Outfit), every layout feature, name record and the `wght` axis kept. So the Arabic theme draws Latin letters, digits and ASCII punctuation through its `Outfit` fallback, as Android draws the reference's. Result SHA-256 `fe7eed057fd6785c4c06bb6951feabaeeb0bd707be097338be9fe87de0d59d48`. |

Regenerate the subset (from the source file):

```python
from fontTools import subset
from fontTools.ttLib import TTFont
src = 'NotoNaskhArabic[wght].ttf'
drop = set(range(0x21, 0x7F)) | set(range(0xA1, 0x250)) | set(range(0x1E00, 0x1F00))
keep = sorted(u for u in TTFont(src).getBestCmap() if u not in drop)
opts = subset.Options()
opts.layout_features = ['*']; opts.name_IDs = ['*']; opts.name_languages = ['*']
opts.name_legacy = True; opts.notdef_outline = True; opts.hinting = True
opts.legacy_kern = True; opts.symbol_cmap = True; opts.recalc_bounds = False
font = subset.load_font(src, opts)
s = subset.Subsetter(opts); s.populate(unicodes=keep); s.subset(font)
subset.save_font(font, 'NotoNaskhArabic-Variable.ttf', opts)
```
