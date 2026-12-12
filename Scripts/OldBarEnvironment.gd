extends Node3D
## R39 visual-only installation of the user-supplied Old Bar GLB.
## The model is not course collision, does not participate in aiming/ball physics,
## and is preserved as submitted. Materials and geometry are not reconstructed.
const GLB_PATH := "res://Assets/Environments/OldBar/old_bar.glb"
const STAGE_OFFSET := Vector3(-2.65, -5.157, -1.81)

var stage: Node3D
var parts_count := 0
var material_count := 0
var last_error := OK

func _ready() -> void:
    name = "R39_OldBar_VisualOnly"
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    last_error = doc.append_from_file(GLB_PATH, state)
    if last_error != OK:
        push_error("R39: could not read supplied old_bar.glb (%d)" % last_error)
        return
    stage = doc.generate_scene(state)
    if stage == null:
        push_error("R39: GLB parse completed but no bar scene was generated")
        last_error = ERR_FILE_CORRUPT
        return
    stage.name = "SuppliedOldBar_SketchfabScene"
    stage.position = STAGE_OFFSET
    add_child(stage)
    parts_count = 0
    material_count = state.materials.size()
    for candidate in stage.find_children("*", "MeshInstance3D", true, false):
        var part := candidate as MeshInstance3D
        part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
        part.gi_mode = GeometryInstance3D.GI_MODE_STATIC
        parts_count += 1
    # Keep the bar entirely visual. Do not create StaticBody3D or collision meshes.
    # No reflection probe is enabled here: the earlier probe introduced dark
    # pocket contours. The room's meshes are available to Forward+ GI; its
    # actual bounced light/reflection quality requires a GPU review.
