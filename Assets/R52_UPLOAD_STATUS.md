# R52 asset import status

This branch is a staging branch for assets extracted from the user's `r52.zip` snapshot.

- Source baseline: `r52.zip` uploaded in the conversation.
- Archive validation: 989 ZIP entries; `ZipFile.testzip()` reports no corrupt entry.
- Archive contains 500 non-`.godot/` files totaling 165,135,710 bytes.
- Repository: `gorgefinkle/Poorpool`
- Staging branch: `assets/r52-asset-upload`
- `main` has not been modified by this transfer.
- Preserve paths and original bytes. Treat a transferred file as complete only when its Git blob SHA matches the source archive's Git blob hash.

## Current staging inventory

- 119 files under `Assets/`, totaling 171,721 bytes, currently present in the branch.
- This is only a small fraction of the 500 non-cache project files in R52.
- The inventory is mostly import metadata and small source/descriptor files; it is not a complete asset import.

## Old Bar environment

- The 68 Godot import sidecars (`old_bar_0.png.import` through `old_bar_67.png.import`) are present.
- Exact-hash-verified raw PNG payloads transferred: `old_bar_3.png`, `old_bar_39.png`, `old_bar_46.png`, `old_bar_58.png`, `old_bar_64.png`, and `old_bar_67.png`.
- The original `old_bar.glb` (7,922,984 bytes in R52) is not yet transferred. Its import sidecar is present, but does not replace the GLB.
- The other embedded PNG payloads still need transfer and hash verification.

## R48 table and model assets

- `Assets/R48/TablePhysics/R48_OriginalFeltFootprint.geojson` is transferred and exact-hash verified.
- Small rail and pocket buffer files are staged under `Assets/R48/Models/`; retain them only where their Git blob SHA matches the source archive. Do not infer completeness from import sidecars.

## Source shaders and metadata

- R35 triplanar depth shader and UID.
- R41O polished phenolic and translucent enamel shaders and UIDs.
- R41D felt provenance metadata.
- Q-ball hand rig/source metadata.

## Transfer rules

- Do not add `.godot/imported/` cache outputs as a substitute for source models or textures.
- Do not create placeholder files for assets that could not be transferred.
- Do not claim the project is complete or testable based only on import sidecars.
- Use this branch for staging; merge to `main` only after the asset set and project import state have been audited.
