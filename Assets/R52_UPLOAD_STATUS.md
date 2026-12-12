# R52 asset import status

This branch is a staging branch for assets extracted from the user's `r52.zip` snapshot.

- Source baseline: Poorpool R52 archive uploaded in the conversation.
- Repository: `gorgefinkle/Poorpool`
- Staging branch: `assets/r52-asset-upload`
- `main` has not been modified by this transfer.
- Preserve paths and original bytes. Only treat an uploaded file as complete when its Git blob SHA matches the source archive's Git blob hash.

## Old Bar environment

- All 68 Godot import sidecars are present: `Assets/Environments/OldBar/old_bar_0.png.import` through `old_bar_67.png.import`.
- Verified raw PNG payloads currently transferred: `old_bar_3.png`, `old_bar_39.png`, `old_bar_46.png`, `old_bar_58.png`, and `old_bar_64.png`.
- The original `old_bar.glb` is not yet transferred. Its import sidecar is present, but this does not replace the GLB.
- Remaining embedded PNG payloads still need transfer and hash verification.

## Source shaders and metadata

- R35 triplanar depth shader and UID.
- R41O polished phenolic and translucent enamel shaders and UIDs.
- R41D felt provenance metadata.
- Q-ball hand rig/source metadata.

## R48 model buffers currently staged

Small rail and pocket buffer files have been added under `Assets/R48/Models/`. They should be retained only where the uploaded blob is byte-identical to R52. Refer to the Git tree for the exact current inventory.

## Important constraints

- Do not add `.godot/imported/` cache outputs as a substitute for source models or textures.
- Do not create placeholder files for assets that could not be transferred.
- Do not claim the project is complete or testable based only on import sidecars.
- Use this branch for staging; merge to `main` only after the asset set and project import state have been audited.
