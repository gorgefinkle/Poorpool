extends Node3D
## R41: original 17-bone skinned hand supplied by the user is the *Q-ball occupant*.
## Visualization only. The R40 physics body, collision sphere, cue impulse, and force
## transfer stay under StrokeTest.gd control. No proxy sphere / hand collider.
const HAND_SCENE: PackedScene = preload("res://Assets/Characters/QBallHand/QBallHandRig.glb")
const DESIRED_SIZE: float = 0.172
const CLIP_CLEARANCE: float = 0.00125
const AXIS_BEND: Vector3 = Vector3(0.0, 0.0, -1.0)
const AXIS_Y: Vector3 = Vector3.UP
const LIMB_NAMES: Array[String] = ["index", "ring", "pinky", "thumb"]
const LIMB_OFFSETS: Array[float] = [0.0, 0.5, 0.5, 0.0]
var inner_ball_radius: float = 0.0285
var model: Node3D
var skeleton: Skeleton3D
var skinned_mesh: MeshInstance3D
var indices: Dictionary = {}
var _source_vertices: PackedVector3Array
var _source_bones: PackedInt32Array
var _source_weights: PackedFloat32Array
var _unique_vertex_indices: PackedInt32Array = PackedInt32Array()
var _inverse_rest: Array[Transform3D] = []
var _phase: float = 0.0
var _run_mix: float = 0.0
var _last_velocity: Vector3 = Vector3.ZERO
var _heading: float = 0.0
var _impact: float = 0.0
var _smoothed_long_acc: float = 0.0
var _clip_limit: float = DESIRED_SIZE
var max_seen_radius: float = 0.0
var tested_frames: int = 0
var gait_speed_hz: float = 0.0
var last_speed: float = 0.0
var _legs: Array[Dictionary] = []
var max_foot_error_m: float = 0.0
var max_foot_error_limb: String = ""

func _ready() -> void:
    model = HAND_SCENE.instantiate()
    model.name = "UserRiggedHand_InsideQBall"
    add_child(model)
    skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
    if skeleton == null:
        push_error("R41 hand: GLB missing Skeleton3D")
        return
    for i in range(skeleton.get_bone_count()):
        indices[skeleton.get_bone_name(i)] = i
    skinned_mesh = model.find_child("QBall_Skinned_Hand", true, false) as MeshInstance3D
    if skinned_mesh == null:
        push_error("R41 hand: GLB missing skinned mesh")
        return
    # R41D: the user-supplied photographic skin is the PRIMARY layer. Its
    # original albedo + normal are preserved; the three additional material maps
    # are extracted from the SAME supplied skin photographs. Avoid the former
    # waxy glow (emission) and global material_override which would overwrite
    # the separate flesh cross-section at the wrist.
    var source_mat: StandardMaterial3D = skinned_mesh.mesh.surface_get_material(0) as StandardMaterial3D
    if source_mat != null:
        var skin: StandardMaterial3D = source_mat.duplicate() as StandardMaterial3D
        skin.resource_name = "R41D_PhotographicSkin_MicroPBR_SSS"
        skin.albedo_texture = load("res://Assets/Characters/QBallHand/SkinDetail/R41D_SkinDelitColor.jpg")
        skin.albedo_color = Color(0.89, 0.86, 0.83)
        skin.metallic = 0.0
        skin.metallic_specular = 0.32
        skin.roughness = 1.0
        skin.roughness_texture = load("res://Assets/Characters/QBallHand/SkinDetail/R41D_SkinRoughness.png")
        skin.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
        skin.normal_enabled = true
        skin.normal_texture = load("res://Assets/Characters/QBallHand/SkinDetail/R41D_SkinCombinedNormal.png")
        skin.normal_scale = 0.35
        # The scanned microdetails are baked into the combined normal map at
        # the SAME original UVs; Godot's optional detail-albedo stage (which
        # made the compatibility render turn solid white) is never enabled.
        skin.detail_enabled = false
        skin.ao_enabled = true
        skin.ao_texture = load("res://Assets/Characters/QBallHand/SkinDetail/R41D_SkinCavity.png")
        skin.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
        skin.ao_light_affect = 0.15
        var forward_plus: bool = RenderingServer.get_current_rendering_method() == "forward_plus"
        skin.subsurf_scatter_enabled = forward_plus
        skin.subsurf_scatter_skin_mode = true
        skin.subsurf_scatter_strength = 0.16
        skin.subsurf_scatter_transmittance_enabled = forward_plus
        skin.subsurf_scatter_transmittance_color = Color(0.94, 0.37, 0.30)
        skin.subsurf_scatter_transmittance_depth = 0.012
        skin.subsurf_scatter_transmittance_boost = 0.05
        skin.emission_enabled = false
        skin.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
        skinned_mesh.material_override = null
        skinned_mesh.set_surface_override_material(0, skin)
        if skinned_mesh.mesh.get_surface_count() >= 3:
            var dermal: StandardMaterial3D = skin.duplicate() as StandardMaterial3D
            dermal.resource_name = "R41D_SoftPhotographicSkin_ToFleshRim"
            dermal.vertex_color_use_as_albedo = true
            dermal.metallic_specular = 0.21
            dermal.normal_scale = 0.22
            skinned_mesh.set_surface_override_material(2, dermal)
    else:
        push_error("R41D: the original photographed skin material is missing")
    if skinned_mesh.mesh.get_surface_count() != 3:
        push_error("R41D: expected skin, flesh interior, and dermal lip skinned surfaces")
    else:
        var original_flesh: StandardMaterial3D = skinned_mesh.mesh.surface_get_material(1) as StandardMaterial3D
        if original_flesh != null:
            var tissue: StandardMaterial3D = original_flesh.duplicate() as StandardMaterial3D
            tissue.resource_name = "R41D_PhotographicFlesh_CrossSection"
            tissue.metallic = 0.0
            tissue.roughness = 1.0
            tissue.metallic_specular = 0.22
            tissue.normal_enabled = true
            tissue.normal_scale = 0.42
            tissue.subsurf_scatter_enabled = RenderingServer.get_current_rendering_method() == "forward_plus"
            tissue.subsurf_scatter_strength = 0.19
            tissue.subsurf_scatter_skin_mode = true
            tissue.subsurf_scatter_transmittance_enabled = RenderingServer.get_current_rendering_method() == "forward_plus"
            tissue.subsurf_scatter_transmittance_color = Color(0.78, 0.19, 0.14)
            tissue.subsurf_scatter_transmittance_depth = 0.008
            tissue.emission_enabled = false
            tissue.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
            skinned_mesh.set_surface_override_material(1, tissue)
        else:
            push_error("R41D: photographed cut-end material missing")
    var arr: Array = skinned_mesh.mesh.surface_get_arrays(0)
    _source_vertices = arr[Mesh.ARRAY_VERTEX]
    _source_bones = arr[Mesh.ARRAY_BONES]
    _source_weights = arr[Mesh.ARRAY_WEIGHTS]
    # Critical R41D safety: include the *second* skinned flesh-cap surface in
    # the exact dynamic clipping check. Never rely on the skin body alone.
    for sid in range(1, skinned_mesh.mesh.get_surface_count()):
        var sub_arrays: Array = skinned_mesh.mesh.surface_get_arrays(sid)
        _source_vertices.append_array(sub_arrays[Mesh.ARRAY_VERTEX])
        _source_bones.append_array(sub_arrays[Mesh.ARRAY_BONES])
        _source_weights.append_array(sub_arrays[Mesh.ARRAY_WEIGHTS])
    # Imported UV seams duplicate many geometric vertices. An exact binary
    # signature keeps only genuinely distinct position+weights+joints in the
    # runtime fit (the original 2091 mesh vertices remain untouched).
    var seen: Dictionary = {}
    for i in range(_source_vertices.size()):
        var k: int = 4 * i
        var token: String = var_to_bytes([_source_vertices[i],_source_bones[k],_source_bones[k+1],_source_bones[k+2],_source_bones[k+3],_source_weights[k],_source_weights[k+1],_source_weights[k+2],_source_weights[k+3]]).hex_encode()
        if not seen.has(token):
            seen[token] = true
            _unique_vertex_indices.append(i)
    # Skeleton3D bone rests are parent-local. Build precise inverse *global* rests,
    # so the sample tests exactly the GPU skinning with the real deformed geometry.
    for i in range(skeleton.get_bone_count()):
        var rest: Transform3D = skeleton.get_bone_rest(i)
        var parent: int = skeleton.get_bone_parent(i)
        var global_rest: Transform3D = rest if parent < 0 else _inverse_rest[parent].affine_inverse() * rest
        _inverse_rest.append(global_rest.affine_inverse())
    model.scale = Vector3.ONE * DESIRED_SIZE
    _initialize_leg_ik()
    update_from_ball(Vector3.ZERO, Vector3.ZERO, 1.0 / 60.0)

func _bone(name: String, bend: float, yaw: float = 0.0) -> void:
    if not indices.has(name):
        return
    skeleton.set_bone_pose_rotation(int(indices[name]), Quaternion(AXIS_Y, yaw) * Quaternion(AXIS_BEND, bend))

func _animate_middle(mix: float, accel: float, spin: float) -> void:
    # Middle finger is a sensitive feeler, not a fifth leg. Its knuckle rises
    # slightly relative to the original HTML pose, but all three joints remain
    # gently curved to avoid an unnatural straight/stiff digit.
    var feel: float = sin(_phase * TAU * 0.43) * 0.028 + sin(_phase * TAU * 0.17) * 0.014
    _bone("middle1", -0.105 - 0.035 * mix + feel + clampf(-accel * 0.009, -0.045, 0.045), spin * 0.023)
    _bone("middle2", 0.13 + 0.04 * mix + sin(_phase * TAU + 0.8) * 0.012)
    _bone("middle3", 0.09 + 0.02 * mix)
    _bone("wrist", clampf(accel * 0.009, -0.045, 0.045))

func update_from_ball(v: Vector3, angular: Vector3, dt: float) -> void:
    if skeleton == null or skinned_mesh == null:
        return
    dt = clampf(dt, 0.00001, 0.055)
    var flat_velocity: Vector3 = Vector3(v.x, 0.0, v.z)
    var speed: float = flat_velocity.length()
    last_speed = speed
    var mix: float = clampf(speed / 1.85, 0.0, 1.0)
    _run_mix = lerpf(_run_mix, mix, 1.0 - exp(-dt * 8.0))
    # Pace responds to actual measured speed, never to key presses or fake movement.
    gait_speed_hz = lerpf(0.45, 6.0, pow(_run_mix, 0.78))
    _phase = fposmod(_phase + dt * gait_speed_hz, 1.0)
    var acceleration: Vector3 = (flat_velocity - _last_velocity) / dt
    _last_velocity = flat_velocity
    var dv: float = acceleration.length() * dt
    if dv > 0.12:
        _impact = maxf(_impact, clampf(dv * 1.25, 0.0, 1.0))
    _impact *= exp(-dt * 9.0)
    if speed > 0.11:
        var desired_yaw: float = atan2(-flat_velocity.z, flat_velocity.x)
        _heading = lerp_angle(_heading, desired_yaw, 1.0 - exp(-dt * 5.0))
    var forward: Vector3 = Vector3(cos(_heading), 0.0, -sin(_heading))
    var longitudinal: float = clampf(acceleration.dot(forward), -13.0, 13.0)
    _smoothed_long_acc = lerpf(_smoothed_long_acc, longitudinal, 1.0 - exp(-dt * 11.0))
    _animate_middle(_run_mix, _smoothed_long_acc, clampf(angular.y, -6.0, 6.0))
    rotation.y = _heading
    # Pitch the wrist slightly forward so the walking fingertips approach the
    # inner rolling surface while the forearm lifts clear of the back shell.
    rotation.z = -0.155 + clampf(-_smoothed_long_acc * 0.007, -0.09, 0.09) + sin(_phase * TAU * 2.0) * 0.017 * _run_mix
    rotation.x = clampf(angular.x * 0.012, -0.055, 0.055) + sin(_phase * TAU) * 0.025 * _run_mix
    var bob: float = (maxf(0.0, sin(_phase * TAU * 2.0)) * 0.0006 + sin(_phase * TAU) * 0.00025) * _run_mix
    position = forward * (0.0009 * _run_mix - 0.0005 * _impact) + Vector3(0, -0.0117 + bob + 0.0006 * _impact, 0)
    _animate_leg_ik(_run_mix, dt)
    # Exact collision-safe visual fit: use both photographed skinned surfaces,
    # with their current 17-bone pose, not a loose skeleton or static AABB.
    _fit_entire_skinned_mesh_inside_ball()

# Gait targets and Jacobian IK adapted from the user's hand-in-ball.html:
# four walking fingers plant / swing on the TRUE inner spherical surface.
# Unlike procedural finger waving, support targets follow the ball's interior.
func _initialize_leg_ik() -> void:
    var homes := [Vector2(0.060,0.052), Vector2(0.062,-0.055), Vector2(0.025,-0.061), Vector2(0.012,0.069)]
    var tips := [Vector3(0.107,0.0,0.036), Vector3(0.101,0.0,-0.023), Vector3(0.073,0.0,-0.056), Vector3(0.030,-0.0065,0.079)]
    var initial := [[0.0,0.5,0.65],[0.0,0.5,0.65],[0.15,0.5,0.75],[-0.3,0.45,0.65]]
    for i in range(4):
        var n: String = LIMB_NAMES[i]
        var p0: Vector3 = _inverse_rest[int(indices[n+"1"])].affine_inverse().origin
        var p1: Vector3 = _inverse_rest[int(indices[n+"2"])].affine_inverse().origin
        var p2: Vector3 = _inverse_rest[int(indices[n+"3"])].affine_inverse().origin
        _legs.append({"name":n,"p0":p0,"p1":p1,"p2":p2,"pt":tips[i],"home":homes[i],"x":initial[i],"thumb":n=="thumb","offset":LIMB_OFFSETS[i]})

func _fk_leg(leg: Dictionary, x: Array) -> Vector3:
    var q1: Quaternion = Quaternion(AXIS_Y,float(x[0]))
    var axis: Vector3 = AXIS_BEND
    if bool(leg["thumb"]):
        axis = Vector3(0.72,0.0,-0.69).normalized()
        q1 = q1 * Quaternion(axis,float(x[1])) * Quaternion(Vector3(0.69,0,0.72).normalized(),0.20)
    else:
        q1 = q1 * Quaternion(axis,float(x[1]))
    var p0: Vector3 = leg["p0"]
    var p1: Vector3 = leg["p1"]
    var p2: Vector3 = leg["p2"]
    var j2: Vector3 = p0 + q1 * (p1-p0)
    var q2: Quaternion = q1 * Quaternion(axis,float(x[2]))
    var j3: Vector3 = j2 + q2 * (p2-p1)
    var q3: Quaternion = q2 * Quaternion(axis,float(x[2])*(0.5 if bool(leg["thumb"]) else 0.66))
    return j3 + q3 * (Vector3(leg["pt"])-p2)

func _solve_3(a: Array, b: Array) -> Array[float]:
    var rows: Array = [
        [float(a[0]),float(a[1]),float(a[2]),float(b[0])],
        [float(a[3]),float(a[4]),float(a[5]),float(b[1])],
        [float(a[6]),float(a[7]),float(a[8]),float(b[2])]
    ]
    for c in range(3):
        var pivot: int = c
        for r in range(c+1,3):
            if absf(rows[r][c])>absf(rows[pivot][c]):pivot=r
        if absf(rows[pivot][c])<0.0000001:return [0.0,0.0,0.0]
        if pivot != c:
            var saved = rows[c]
            rows[c] = rows[pivot]
            rows[pivot] = saved
        for r in range(c+1,3):
            var f:float=rows[r][c]/rows[c][c]
            for j in range(c,4):rows[r][j]-=f*rows[c][j]
    var result: Array[float] = [0.0,0.0,0.0]
    for r in range(2,-1,-1):
        var val:float=rows[r][3]
        for j in range(r+1,3):val-=rows[r][j]*result[j]
        result[r]=val/rows[r][r]
    return result

func _solve_leg(leg:Dictionary,target:Vector3) -> void:
    var x:Array = leg["x"]
    var lo: Array = [-0.6,-0.3,0.0] if bool(leg["thumb"]) else [-0.9,-0.4,0.0]
    var hi: Array = [1.4,1.3,1.3] if bool(leg["thumb"]) else [0.9,1.8,1.9]
    for iteration in range(6):
        var current: Vector3 = _fk_leg(leg,x)
        var error: Vector3 = target-current
        if error.length()<0.00045:break
        var j: Array[Vector3] = []
        for k in range(3):
            x[k] += 0.002
            var ahead: Vector3 = _fk_leg(leg,x)
            x[k] -= 0.002
            j.append((ahead-current)/0.002)
        var a:Array=[]
        var b:Array=[]
        for r in range(3):
            b.append(j[r].dot(error))
            for c in range(3):
                a.append(j[r].dot(j[c])+(0.000035 if r==c else 0.0))
        var dx: Array[float] = _solve_3(a,b)
        for k in range(3):
            x[k] = clampf(float(x[k])+clampf(dx[k],-0.4,0.4),float(lo[k]),float(hi[k]))
    leg["x"] = x
    var foot_err: float = (_fk_leg(leg,x)-target).length()*model.scale.x
    if foot_err > max_foot_error_m:
        max_foot_error_m = foot_err
        max_foot_error_limb = str(leg["name"])
    var n: String=leg["name"]
    var axis: Vector3 = AXIS_BEND
    if bool(leg["thumb"]):
        axis=Vector3(0.72,0.0,-0.69).normalized()
        skeleton.set_bone_pose_rotation(int(indices[n+"1"]), Quaternion(AXIS_Y,float(x[0])) * Quaternion(axis,float(x[1])) * Quaternion(Vector3(0.69,0,0.72).normalized(),0.2))
    else:
        _bone(n+"1",float(x[1]),float(x[0]))
    skeleton.set_bone_pose_rotation(int(indices[n+"2"]),Quaternion(axis,float(x[2])))
    skeleton.set_bone_pose_rotation(int(indices[n+"3"]),Quaternion(axis,float(x[2])*(0.5 if bool(leg["thumb"]) else 0.66)))

func _animate_leg_ik(mix:float,dt:float) -> void:
    var stance: float = lerpf(0.78,0.41,mix)
    var stride: float = lerpf(0.007,0.042,mix)
    var lift: float = lerpf(0.001,0.017,mix)
    var radius: float = inner_ball_radius-CLIP_CLEARANCE-0.00015
    var model_s:float=model.scale.x
    var yaw_basis: Basis = Basis(Quaternion(AXIS_Y,_heading))
    for leg in _legs:
        var p: float = fposmod(_phase+float(leg["offset"]),1.0)
        var dx: float=0.0
        var up: float=0.0
        if p < stance:
            dx = stride*(0.5-p/stance)
        else:
            var phase:float=(p-stance)/(1.0-stance)
            dx = lerpf(-stride*0.5,stride*0.5,smoothstep(0.0,1.0,phase))
            up = lift*pow(maxf(0.0,sin(phase*PI)),1.3)
        var home:Vector2=leg["home"]
        var xz:Vector3 = yaw_basis * Vector3((home.x+dx)*model_s,0,home.y*model_s) + Vector3(position.x,0,position.z)
        var y:float = -sqrt(maxf(0.000001,radius*radius-xz.x*xz.x-xz.z*xz.z)) + 0.00025 + up*model_s
        var target_world:Vector3 = Vector3(xz.x,y,xz.z)
        var target_local: Vector3 = Basis(Quaternion.from_euler(rotation)).inverse()*(target_world-position)/model_s
        _solve_leg(leg,target_local)

func _fit_entire_skinned_mesh_inside_ball() -> void:
    var poses: Array[Transform3D] = []
    for i in range(skeleton.get_bone_count()):
        poses.append(skeleton.get_bone_global_pose(i) * _inverse_rest[i])
    var orientations: Basis = Basis(Quaternion.from_euler(rotation))
    var max_range: float = 0.0
    var upper: float = inner_ball_radius - CLIP_CLEARANCE
    var desired: float = DESIRED_SIZE
    var deformed: PackedVector3Array = PackedVector3Array()
    var total: int = _unique_vertex_indices.size()
    deformed.resize(total)
    for u in range(total):
        var i: int = _unique_vertex_indices[u]
        var original: Vector3 = _source_vertices[i]
        var posed: Vector3 = Vector3.ZERO
        for j in range(4):
            var k: int = 4 * i + j
            var w: float = _source_weights[k]
            if w > 0.000001:
                posed += (poses[_source_bones[k]] * original) * w
        var transformed: Vector3 = orientations * posed
        deformed[u] = transformed
        # Project exactly against the Q-ball center, after movement and tilt.
        var dist: float = (transformed * desired + position).length()
        max_range = maxf(max_range, dist)
    # For absolute safety, if the desired enlarged size would touch the wall,
    # shrink immediately. No delayed lerp while the hand clips through glass.
    var permitted: float = desired
    if max_range > upper:
        # Find the LARGEST scale that fits the exact deformed pose. Unlike a
        # loose bounding box, this never unnecessarily makes the hand tiny.
        var low: float = 0.0
        var high: float = desired
        for iteration in range(11):
            var mid: float = (low + high) * 0.5
            var radius: float = 0.0
            for point in deformed:
                radius = maxf(radius, (point * mid + position).length())
            if radius > upper:
                high = mid
            else:
                low = mid
        permitted = maxf(0.0, low - 0.00003)
    _clip_limit = minf(desired, permitted)
    model.scale = Vector3.ONE * _clip_limit
    max_seen_radius = maxf(max_seen_radius, minf(max_range, upper))
    tested_frames += 1

func get_clip_limit() -> float:
    return _clip_limit

func get_current_max_occupied_radius() -> float:
    # Exact maximum at the *current clamped scale*, used by native Godot QA.
    var poses: Array[Transform3D] = []
    for i in range(skeleton.get_bone_count()):
        poses.append(skeleton.get_bone_global_pose(i) * _inverse_rest[i])
    var orient: Basis = Basis(Quaternion.from_euler(rotation))
    var occupied: float = 0.0
    for i in range(_source_vertices.size()):
        var p: Vector3 = Vector3.ZERO
        for j in range(4):
            var k: int = i * 4 + j
            if _source_weights[k] > 0.000001:
                p += poses[_source_bones[k]] * _source_vertices[i] * _source_weights[k]
        occupied = maxf(occupied, (orient * p * _clip_limit + position).length())
    return occupied
