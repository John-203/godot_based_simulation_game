# Hair layer assets

Reusable front- and back-hair masks plus data-driven body-family fitting profiles.

## Runtime contract

- Portrait canvas: `1024 × 1536`
- Hair textures: tightly cropped RGBA PNG, one file per style
- Hair anchor: top-center of the cropped texture
- Fill: opaque white, intended for Godot `self_modulate`
- Background: true alpha; fully transparent pixels have black RGB
- Aspect ratio: source silhouette proportions are preserved
- Body-family fitting: position and X/Y scale in `fit_profiles.json`
- Draw order: `hair_back → body → eyes / brow / nose / mouth → hair_front`

`canonical/front/` contains the front-hair textures and `canonical/back/` contains the back-hair textures. The current catalog has 7 front styles and 8 back styles. `catalog.json` is the machine-readable style index; `fit_profiles.json` stores every style's transform for each of the six body families.

Front and back styles are independent choices. Pairing restrictions can be added later as catalog tags without changing the image or fit-profile format.

The family names express visual compatibility only. Hair selection and color do not imply gender, personality, status, or gameplay attributes.

## Character-parts workbench

Open `res://scenes/character_part_workbench.tscn` and run the current scene with `F6`. The original `res://scenes/hair_fit_workbench.tscn` remains as a compatibility entry and opens the same implementation.

- Select the **头发** group, then choose front hair, back hair, visibility, color, and the current edited slot.
- Move, scale uniformly or non-uniformly, and rotate the current hair slot with the shared numeric controls.
- Switch between upper-body and full-body views without changing the saved values.
- Copy the current JSON block or save all profiles to `fit_profiles.json`.
- Select `hair_front` or `hair_back` as **当前编辑**, then use the shared **导入当前** button to import one transparent PNG.
- Use **删除当前配件** and confirm to remove the selected catalog entry, all six fitting profiles, its canonical PNG, and its adjacent `.png.import` file.

An imported PNG is processed immediately:

1. verify that it contains transparency and visible pixels;
2. crop transparent margins with a small edge pad;
3. normalize visible RGB to a white tintable mask and transparent RGB to black;
4. save one canonical file with a stable unique ID;
5. append the style to `catalog.json`;
6. create default transforms for all six body families in `fit_profiles.json`;
7. select the new style for immediate manual fitting.

The importer expects one already-separated hairstyle per transparent PNG. Green-screen sheets and multi-style sheets must first go through the offline extraction pipeline.

The saved coordinates are portrait-canvas coordinates. Runtime draw order keeps back hair behind the body, face slots above the body, and front hair above the face.

The workbench is slot-driven. `hair_back`, `hair_front`, `eye_white`, `eye_pupil`, `eye_frame`, `eye_brow`, `nose`, and `mouth` are enabled and importable through the same current-slot workflow. `outfit` and `accessory` remain registered but disabled until their asset contracts are finalized. See [`../WORKBENCH.md`](../WORKBENCH.md).

## Rebuild

Run `scripts/extract_hair_parts.py` with the front sheet, back sheet, body asset directory, output directory, and preview directory. The process is deterministic, does not redraw the supplied silhouettes, and now writes only canonical textures plus data files. Existing workbench-imported catalog entries and manually adjusted profile entries are preserved.

## Legacy boundary

The former full-canvas `front/` and `back/` runtime variants are no longer present in the current asset tree. Current scenes and scripts read only the canonical textures plus catalog and fitting-profile data; Godot's `.godot/imported` cache remains generated data and should not be managed file-by-file.
