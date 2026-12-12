# Q-ball hand source and runtime mapping

The Q-ball uses the original user-supplied skinned hand asset already present in this project. Do not replace it with a generic character, proxy hand, or generated image.

- Imported runtime rig: `QBallHandRig.glb`
- Runtime character wrapper: `Scripts/QBallHandCharacter.gd`
- Gameplay owner/attachment: `Scripts/StrokeTest.gd`
- Original HTML hand source: `QA/R41_HandSources/hand-in-ball.html`
- Original rigged X3D source archive: `QA/R41_HandSources/24-rigged_hand_x3d.zip`
- Additional original source/texture evidence: `QA/R41_HandSources/`

`QBallHandCharacter.gd` loads the skinned rig, preserves its 17-bone skeleton, and updates the hand pose from the Q-ball motion. `StrokeTest.gd` attaches it under `LivingHand_InsideQBall`; the transparent sphere shell and rigid collision sphere remain separate from the hand mesh.

The R41D hand QA verifies 2,325 skinned vertices across body/flesh/dermal surfaces, 17 joints, and the hand's maximum radial envelope against the Q-ball. The R42E release reruns both the motion/clipping audit and the actual gameplay capture.
