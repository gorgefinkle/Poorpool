# Poolgot R50 (built on R42F LEAN)

Verified in Godot 4.7.2 (headless physics tests + software-rendered screenshots).

## Fixed
- Stroke power: removed the R42F energy guard that cancelled the shot. Max power 1.9 -> 5 m/s.
- Black felt: SDFGI turned the felt black once converged; it is now off (both lighting scripts).
- Felt chessboard: restored the original seamless worsted felt (R41D) instead of the raw Fabric024 scan.
- Walls/bumpers: end walls now use the original end-rail model + collider (cushion face was 3cm inboard);
  corner colliders re-baked from the original whole-table collision (pocket irons were missing).
- Flat F01 felt is one polygon from the original felt outline (original jaw-shaped pocket cut-outs),
  not a 14,000-triangle grid. Collision == visible felt; PBR never touches physics.
- Pocket centres for the SE/NW corners were ~4cm off (play code used the wrong offset).

## Physics
- Jolt Physics, real 240 Hz tick (old `3d/physics_ticks_per_second` key did nothing -> was 60 Hz), interpolation on.
- Pure-roll strike, constant rolling resistance (ROLL_DECEL_BASE in StrokeTest.gd), no default damping stacking.
- Ball friction 0.06 (realistic throw); felt/cushions marked rough at 0.20.
- Bounce threshold 0.05 m/s so slow balls rebound off cushions.
- Hand/cue/shell are visual-only: physics nodes are stripped, they follow the interpolated ball one way.

## Tuning knobs
StrokeTest.gd: SHOT_MAX_IMPULSE, SHOT_POWER_CURVE, ROLL_DECEL_BASE, ROLL_DECEL_SPEED, BALL_FRICTION, BALL_BOUNCE.
