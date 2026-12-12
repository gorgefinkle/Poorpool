# Poolgot R42F-LEAN — modular tileset only

Open `project.godot` in Godot 4.7.2 and let the GLB/glTF assets import.
Contains R42E + the R42F patch (ball physics, aim line, baked hand), reduced to one consistent asset family.

## Tileset (the only table pieces in the library)
F01 floor · S01 rail · P01 corner pocket (4 orientations) · P02 side pocket · iC01 / oC01 R49 rounded corners · iP01 · R01 ramp · B01 bridge.
Source meshes: R48 South_WestStraight_LongRail, South_Center_SidePocket, 4 corner pockets; R49 InnerCorner/OuterCorner_Rounded90. Colliders: Assets/R42B/Physics.
A table is built from these; menu "NEW RESIZABLE BILLIARDS MAP" creates the standard 192.208 x 102.516 cm table from F01 + pocket + rail pieces.

## Materials (one full-PBR set, no atlases)
Wood060, Metal046A and Fabric024 felt, all full PBR at 4096 (displacement 2048), in Assets/Materials/R35_UserSuppliedPBR.
The felt now uses the full 4K Fabric024 maps instead of the 1024 R41D crop, at the same weave scale (UV scale 0.2109 / tiling 1.6875).
The R48/R49 glTFs have their baked atlas textures removed (the 768px walnut and 2K body/felt atlases); runtime already replaced every surface by mesh name, so a missed surface would now show untextured instead of the old atlas.

## Removed
- Prebuilt tables: R48_FullTable, formed one-piece table, 15-section editor table, TablePhysics collision, "start empty R48 table" snapping flow.
- Legacy 15-section PB48_* / PB49_* library entries and unused R48 models (Middle felt, end rails, North/East long rails) + R48/Collision.
- FiveLevelTest pack (built from the old PB48 sections) and its menu entry.
- Test/sandbox layouts R02, R07, R08, R10, R48 study, R49 bend; DesignReview; QA; Tools; R21-R41 READMEs.
- Old materials: R05, R16, R21 (both), R31, the R41D 1024 felt crop, the R48 SOURCE_TEXTURE atlases, unused ball shaders.

## Kept
Championship18 (all 273 pieces use only the tileset IDs above), R42A two-tier showcase + course, hand Q-ball (baked, with the old procedural hand as USE_BAKED_HAND=false fallback), Old Bar environment.

## Not verified
Godot was not available when this package was made. Paths and piece IDs were audited statically; please open and playtest.
Some now-unreachable legacy code remains in Main.gd / R48TableAssembly.gd (harmless; it only fires on PB48_* pieces).
