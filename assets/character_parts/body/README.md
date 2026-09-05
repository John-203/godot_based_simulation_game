# Body family assets

Six static body-family masks extracted from the supplied female and male reference sheets.

## Runtime contract

- Canvas: `1024 × 1536` RGBA PNG
- Horizontal center: `x = 512`
- Shared visible foot baseline: `y = 1480`
- Fill: opaque white, intended for Godot tint/modulate
- Background: true alpha; fully transparent pixels have black RGB to prevent color fringes
- Relative height and width differences are preserved with one shared source scale

Files:

- `body_female_small.png`
- `body_female_medium.png`
- `body_female_large.png`
- `body_male_small.png`
- `body_male_medium.png`
- `body_male_large.png`

The family names describe visual compatibility and silhouette only. They do not assign strength, personality, reputation, or any other gameplay value.

## Rebuild

Run `scripts/extract_body_families.py` with the two reference sheet paths. The script performs deterministic chroma-key extraction and does not redraw the supplied silhouettes.
