# Poolgot R42F patch (drop-in over R42E)

Copy these over the matching paths in the project (Godot will re-import the new .glb on first open):

- project.godot                                   (physics solver settings)
- Scripts/StrokeTest.gd                           (ball physics fixes, aim line, hand hookup)
- Scripts/QBallBakedHand.gd                       (NEW - animated hand from godot_hand_in_ball.zip)
- Assets/Characters/QBallHandBaked/hand_rigged.glb (NEW - hand with 16 baked clips)

NOT run in Godot (none was available while writing this). Please playtest.

## Switches (top of StrokeTest.gd)
- USE_BAKED_HAND = false      -> go back to the old procedural-IK hand
- DEBUG_ENERGY_GUARD = true   -> prints position/size of every solver-added energy gain,
                                 so any remaining bad spot on the table can be located
- ENERGY_*_TOLERANCE, STOP_SPEED, AIM_DOT_COUNT, AIM_DOT_SPACING, AIM_MIN_DOTS -> tuning
- QBallBakedHand.anim_time_scale (export) -> speed of the hand clips

Old QA scripts that call occupant.get_clip_limit()/max_seen_radius (R41_HandMotionAndClippingAudit)
only work with USE_BAKED_HAND = false.
