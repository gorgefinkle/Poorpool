extends Node3D
const QBallHandCharacter = preload("res://Scripts/QBallHandCharacter.gd")
## Poolgot R32: two-ball golf/pool controller. The cue is a visible stick, never a third ball.
## Physical strokes launch the Q ball, which alone transfers momentum to the scoring ball.
signal status_changed(message: String)
signal stroke_completed(strokes: int)
signal goal_scored(strokes: int)

const RADIUS: float = 0.0285
const MIN_MOVING_SPEED: float = 0.075
# R50: 0.05..0.85 N*s on a 0.17kg ball = 0.3..5 m/s. (R42F had 0.32 max = 1.9 m/s.)
const SHOT_MIN_IMPULSE: float = 0.05
const SHOT_MAX_IMPULSE: float = 0.85
const LOOP_TEST_MAX_IMPULSE: float = 1.35
const SHOT_POWER_CURVE: float = 1.5
const SETTLE_SECONDS: float = 0.42
const SETTLED_LINEAR_SPEED: float = 0.035
const SETTLED_ANGULAR_SPEED: float = 1.5
const MAX_DRAG_PIXELS: float = 260.0
# R42F: set false to fall back to the old procedural-IK hand (QBallHandCharacter.gd).
const USE_BAKED_HAND: bool = true
const BakedHand = preload("res://Scripts/QBallBakedHand.gd")
# R50 rolling model. The felt resists a rolling ball with a constant deceleration
# plus a small speed term (so a ball always stops in a finite distance and never
# creeps). Linear and angular velocity are scaled together so the ball keeps
# rolling without slipping. Nothing here can ever ADD energy.
const ROLL_DECEL_BASE: float = 0.28        # m/s^2
const ROLL_DECEL_SPEED: float = 0.06       # 1/s
const STOP_SPEED: float = 0.03
# The strike lands 2/5 of a radius above the ball's centre: that height gives pure
# rolling immediately (no slide phase), so the ball starts smooth.
const STRIKE_HEIGHT_FACTOR: float = 0.4
const BALL_BOUNCE: float = 0.93
# Real phenolic ball-on-ball friction is ~0.05-0.06 (this is what sets the "throw" on a cut
# shot). Felt and cushions are marked rough so their own 0.20 applies to the ball.
const BALL_FRICTION: float = 0.06
const AIM_DOT_COUNT: int = 30
const AIM_DOT_SPACING: float = 0.024
const AIM_MIN_DOTS: int = 3

var q_ball: RigidBody3D
var score_ball: RigidBody3D
var q_visual: Node3D
var q_glass: MeshInstance3D
var score_visual: MeshInstance3D
var occupant: Node3D
var cue: Node3D
var shot_power: float = 0.0
var charging: bool = false
var active: bool = false
var has_goal: bool = false
var goal_position: Vector3 = Vector3.ZERO
var all_pockets: Array[Vector3] = []
var shot_count: int = 0
var max_cue_impulse: float = SHOT_MAX_IMPULSE
var camera_yaw: float = 0.0
var boost_remaining: float = 1.0
var last_q_position: Vector3 = Vector3.ZERO
var start_position: Vector3 = Vector3.ZERO
var cue_direction: Vector3 = Vector3.FORWARD
var cue_strike_time: float = 0.0
var cue_strike_impulse: float = 0.0
var cue_strike_pending: bool = false
var sunk: bool = false
var aim_ready: bool = false
var settle_elapsed: float = 0.0
var _lean: float = 0.0
var aim_line: Node3D
var aim_dots: Array[MeshInstance3D] = []
var aim_material: StandardMaterial3D
var visual_initial_yaw: float = 0.0

# R50: everything the player SEES (shell, hand, cue, aim line, camera) follows the
# ball's interpolated render transform. The ball's physics never reads any of it.
func render_position(body: Node3D) -> Vector3:
	return body.get_global_transform_interpolated().origin

# R50: the hand, shell and cue are purely visual and driven one way by the ball.
# Strip anything that could ever collide, push, or be simulated.
func _strip_physics(node: Node) -> int:
	var removed: int = 0
	for child in node.get_children():
		if child is CollisionObject3D or child is CollisionShape3D or child is CollisionPolygon3D or child is Joint3D:
			node.remove_child(child)
			child.free()
			removed += 1
		else:
			removed += _strip_physics(child)
	return removed

func visual_layer_is_inert() -> bool:
	for root in [q_visual, cue]:
		if root == null:
			continue
		if root is CollisionObject3D:
			return false
		if _count_physics_nodes(root) > 0:
			return false
	return true

func _count_physics_nodes(node: Node) -> int:
	var n: int = 0
	for child in node.get_children():
		if child is CollisionObject3D or child is CollisionShape3D or child is CollisionPolygon3D or child is Joint3D:
			n += 1
		n += _count_physics_nodes(child)
	return n

func _ready() -> void:
	# Only the two balls are interpolated bodies; the visual layer is placed from
	# their interpolated transforms each rendered frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func begin(start_at: Vector3, score_at: Vector3, pocket_at: Vector3, goal_valid: bool, loop_test: bool = false) -> void:
	clear()
	max_cue_impulse = LOOP_TEST_MAX_IMPULSE if loop_test else SHOT_MAX_IMPULSE
	goal_position = pocket_at
	has_goal = goal_valid
	if goal_valid:
		all_pockets.append(pocket_at)
	active = true
	sunk = false
	aim_ready = false
	settle_elapsed = 0.0
	start_position = start_at + Vector3.UP * 0.045
	q_ball = _ball("Q_Ball", start_position, true)
	score_ball = _ball("Scoring_Ball", score_at + Vector3.UP * 0.045, false)
	last_q_position = q_ball.global_position
	_make_q_visual()
	_make_cue()
	_make_aim_line()
	shot_count = 0
	boost_remaining = 1.0
	status_changed.emit("AIM: mouse | HOLD LEFT + PULL DOWN to charge | RELEASE to strike | A/D steer, S brake, W short boost")

func _ball(label: String, at: Vector3, is_q: bool) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = label
	body.position = at
	body.mass = 0.17
	# Rolling resistance is applied explicitly (see _roll_resistance). REPLACE mode so the
	# project's default damping (0.1/s) is NOT silently added on top of it.
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.continuous_cd = true
	body.can_sleep = false
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	body.contact_monitor = true
	body.max_contacts_reported = 6
	body.collision_layer = 2
	body.collision_mask = 3
	var physics_mat := PhysicsMaterial.new()
	physics_mat.bounce = BALL_BOUNCE
	physics_mat.friction = BALL_FRICTION
	body.physics_material_override = physics_mat
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	shape.shape = sphere
	body.add_child(shape)
	if not is_q:
		# R41O: opaque micro-polished red phenolic, plus exactly ONE separate
		# semitranslucent enamel cap pass. No transparent red / outer glass shell.
		# Both are visual only; the collision sphere stays completely untouched.
		var visual_root := MeshInstance3D.new()
		visual_root.name = "Porcelain_Scoring_Ball_Visual"

		var red := MeshInstance3D.new()
		red.name = "Deep_Red_Resin_Body"
		red.mesh = _number_full_sphere(RADIUS - 0.00018, 96, 48)
		var red_mat := _number_material("res://Assets/R41O_PolishedPhenolic.gdshader")
		red_mat.set_shader_parameter("finish_packed",load("res://Assets/R41N_ScoringBall/R41N_PhenolicFinishPacked.png"))
		red_mat.set_shader_parameter("finish_normal",load("res://Assets/R41N_ScoringBall/R41N_PhenolicMicroNormal.png"))
		red.material_override = red_mat
		visual_root.add_child(red)

		var enamel := MeshInstance3D.new()
		enamel.name = "Ivory_Enamel_CurvedInlay"
		# Optical spot sits 90 microns inside the perfectly round collision
		# surface, but outside the red body: no blend overlap, hole, or z-fight.
		enamel.mesh = _number_caps(RADIUS - 0.00009, 0.309, 128, 32, 0.0)
		var enamel_mat := _number_material("res://Assets/R41O_TranslucentEnamel.gdshader")
		enamel_mat.set_shader_parameter("numeral_mask",load("res://Assets/R41E_NumberThreeMask.png"))
		enamel.material_override = enamel_mat
		enamel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual_root.add_child(enamel)

		body.add_child(visual_root)
		score_visual = visual_root
	add_child(body)
	return body

func _number_material(path: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(path)
	return mat

func _number_full_sphere(r: float, slices: int, stacks: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = slices
	mesh.rings = stacks
	return mesh

func _number_caps(radius: float, theta_max: float, slices: int, rings: int, center_bulge: float) -> ArrayMesh:
	# Two curved enamel spots built only where the numerals actually live.
	# This avoids full translucent spheres and gives each pigment material its
	# own independent micro-curvature for highlights, all INSIDE the collider.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for sign_z in [1.0, -1.0]:
		var start_index := vertices.size()
		for i in range(rings + 1):
			var u: float = float(i) / float(rings)
			var theta: float = theta_max * u
			var rr: float = radius + center_bulge * (1.0 - u * u)
			for j in range(slices + 1):
				var angle: float = TAU * float(j) / float(slices)
				var dir := Vector3(sin(theta) * cos(angle), sin(theta) * sin(angle), sign_z * cos(theta))
				vertices.append(dir * rr)
				normals.append(dir)
		for i in range(rings):
			for j in range(slices):
				var a: int = start_index + i * (slices + 1) + j
				var b: int = a + slices + 1
				var c: int = a + 1
				var d: int = b + 1
				if sign_z > 0.0:
					indices.append_array(PackedInt32Array([a,c,b,c,d,b]))
				else:
					indices.append_array(PackedInt32Array([a,b,c,c,b,d]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _material(color: Color, roughness: float = 0.62, metallic: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat

func _ellipsoid(parent: Node3D, name: String, center: Vector3, scale_vec: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = name
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 12
	mesh.rings = 8
	node.mesh = mesh
	node.position = center
	node.scale = scale_vec
	node.material_override = mat
	parent.add_child(node)
	return node

func _make_q_visual() -> void:
	q_visual = Node3D.new()
	q_visual.name = "Clear_QBall_Shell_And_LivingHand"
	add_child(q_visual)
	q_visual.global_position = q_ball.global_position
	q_visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# R41: actual skinned hand inside the Q ball, supplied by the player.
	# The external rigid collision body remains identical to R40.
	occupant = BakedHand.new() if USE_BAKED_HAND else QBallHandCharacter.new()
	occupant.name = "LivingHand_InsideQBall"
	q_visual.add_child(occupant)
	# Shell is separate from the occupant: the ball rolls while the rider remains upright.
	var glass_mesh := SphereMesh.new()
	glass_mesh.radius = RADIUS
	glass_mesh.height = 2.0 * RADIUS
	glass_mesh.radial_segments = 64
	glass_mesh.rings = 32
	q_glass = MeshInstance3D.new()
	q_glass.name = "Translucent_QBall_OuterShell"
	q_glass.mesh = glass_mesh
	var shell_mat := _material(Color(0.39, 0.60, 0.68, 0.19), 0.095)
	shell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell_mat.cull_mode = BaseMaterial3D.CULL_BACK
	shell_mat.metallic = 0.04
	q_glass.material_override = shell_mat
	q_visual.add_child(q_glass)
	# R41B: deliberately leave the entire Q-ball shell unmarked.  The former
	# ivory disc AND Label3D letter were separate nodes, not part of the glass.
	# Do not restore them in any shot, reset, or restart path.
	_strip_physics(q_visual)

func _cue_part(name: String, from_tip: float, length: float, tip_radius: float, butt_radius: float, mat: Material) -> void:
	var part := MeshInstance3D.new()
	part.name = name
	var mesh := CylinderMesh.new()
	mesh.top_radius = tip_radius
	mesh.bottom_radius = butt_radius
	mesh.height = length
	mesh.radial_segments = 16
	part.mesh = mesh
	part.position = Vector3(0.0, -from_tip - length * 0.5, 0.0)
	part.material_override = mat
	cue.add_child(part)

func _make_cue() -> void:
	cue = Node3D.new()
	cue.name = "Real_Wooden_Cue_Stick_Not_A_Third_Ball"
	add_child(cue)
	_cue_part("Chalked_Tip", 0, 0.006, 0.0027, 0.0027, _material(Color(0.22, 0.42, 0.61), 0.78))
	_cue_part("Ivory_Ferrule", 0.006, 0.010, 0.0027, 0.0031, _material(Color(0.88, 0.82, 0.70), 0.35))
	_cue_part("Maple_Shank", 0.016, 0.160, 0.0031, 0.0050, _material(Color(0.59, 0.36, 0.15), 0.47))
	_cue_part("Brass_Inlay_Ring", 0.176, 0.004, 0.0052, 0.0052, _material(Color(0.48, 0.38, 0.17), 0.23, 0.78))
	_cue_part("Dark_Walnut_Butt", 0.180, 0.120, 0.0052, 0.0068, _material(Color(0.16, 0.065, 0.035), 0.47))
	_cue_part("Rubber_Butt_Cap", 0.300, 0.009, 0.0068, 0.0068, _material(Color(0.025, 0.024, 0.023), 0.8))
	_strip_physics(cue)
	_update_cue()

func _aim_vector() -> Vector3:
	return Vector3(-sin(camera_yaw), 0.0, -cos(camera_yaw)).normalized()

func _update_cue() -> void:
	if cue == null or q_ball == null or not is_instance_valid(q_ball):
		return
	cue.visible = active and not sunk and (aim_ready or charging or cue_strike_pending)
	var direction: Vector3 = cue_direction if cue_strike_pending or cue_strike_time > 0.0 else _aim_vector()
	var back: float = (0.014 + 0.17 * shot_power) if charging else 0.014
	if cue_strike_pending:
		back = maxf(0.0, 0.17 * (cue_strike_time / 0.09))
	elif cue_strike_time > 0.0:
		back = 0.040 + (0.08 - cue_strike_time) * 0.7
	cue.global_position = render_position(q_ball) - direction * (RADIUS + back)
	cue.global_basis = Basis(Quaternion(Vector3.UP, direction))

func _process(delta: float) -> void:
	if q_ball != null and is_instance_valid(q_ball) and q_visual != null:
		var q_render: Transform3D = q_ball.get_global_transform_interpolated()
		q_visual.global_position = q_render.origin
		q_glass.global_basis = q_render.basis * Basis(Vector3.UP, visual_initial_yaw)
		if occupant != null and not USE_BAKED_HAND:
			occupant.update_from_ball(q_ball.linear_velocity, q_ball.angular_velocity, delta)
	_update_cue()
	_update_aim_line()

func _physics_process(delta: float) -> void:
	if not active or q_ball == null or not is_instance_valid(q_ball) or not is_instance_valid(score_ball):
		return
	# Physical cue tip reaches the Q ball and directly launches it; no hidden third sphere.
	var driver_touched := false
	if cue_strike_pending:
		cue_strike_time -= delta
		if cue_strike_time <= 0.0:
			cue_strike_pending = false
			cue_strike_time = 0.08
			q_ball.apply_impulse(cue_direction * cue_strike_impulse, Vector3.UP * (RADIUS * STRIKE_HEIGHT_FACTOR))
			driver_touched = true
			aim_ready = false
			settle_elapsed = 0.0
	elif cue_strike_time > 0.0:
		cue_strike_time = maxf(0.0, cue_strike_time - delta)
	var velocity: Vector3 = q_ball.linear_velocity
	var horizontal := Vector2(velocity.x, velocity.z)
	var speed := horizontal.length()
	var steer := Input.get_axis("move_left", "move_right")
	_lean = steer
	if not charging and not cue_strike_pending and speed > MIN_MOVING_SPEED:
		# Rotate momentum only: A/D cannot inject speed or kinetic energy.
		# R42F: spin must be rotated/scaled together with the velocity. Before,
		# only linear_velocity was edited, so after S (brake) or A/D the leftover
		# spin was turned back into forward speed by felt friction: the ball
		# "randomly picked up speed" and curved sideways.
		var spin: Vector3 = q_ball.angular_velocity
		var steering: bool = absf(steer) > 0.05
		var braking: bool = Input.is_action_pressed("move_back")
		if steering:
			var turn: float = steer * delta * 0.88
			horizontal = horizontal.rotated(turn)
			spin = spin.rotated(Vector3.UP, -turn)   # Vector2.rotated(t) == rotation about +Y by -t
		if braking:
			var decay: float = exp(-2.6 * delta)
			horizontal *= decay
			spin *= decay
		# Leave Godot's post-impact velocity untouched without steering/braking.
		if steering or braking:
			q_ball.linear_velocity = Vector3(horizontal.x, velocity.y, horizontal.y)
			q_ball.angular_velocity = spin
			driver_touched = true
		if Input.is_action_pressed("move_forward") and boost_remaining > 0.0:
			var use: float = minf(boost_remaining, delta * 1.4)
			boost_remaining -= use
			var along := Vector3(horizontal.x, 0, horizontal.y).normalized()
			q_ball.apply_central_impulse(along * q_ball.mass * use * 0.38)
			driver_touched = true
	_roll_resistance(q_ball, delta, driver_touched)
	_roll_resistance(score_ball, delta, false)
	# Winning means the *scoring* ball physically enters a pocket, not the Q ball.
	for pocket in all_pockets:
		var distance := Vector2(score_ball.global_position.x - pocket.x, score_ball.global_position.z - pocket.z).length()
		if distance < 0.070 and score_ball.global_position.y < pocket.y - 0.027:
			sunk = true
			active = false
			charging = false
			cue.visible = false
			goal_scored.emit(shot_count)
			status_changed.emit("HOLE COMPLETE! Scoring ball pocketed in %d stroke(s). ESC returns to the builder." % shot_count)
			return
	if q_ball.global_position.y < -0.30:
		reset_q_after_scratch()
	if score_ball.global_position.y < -0.45 and not sunk:
		active = false
		status_changed.emit("Scoring ball left the playable course. ESC to edit and retry.")
	_update_readiness(delta)
	last_q_position = q_ball.global_position
	if occupant != null and USE_BAKED_HAND:
		occupant.update_from_ball(q_ball.linear_velocity, q_ball.angular_velocity, delta)

# A shot is only permitted when both balls have physically landed AND stayed still.
# No timers are used as a substitute for those physical conditions.
func _supported_and_still(body: RigidBody3D) -> bool:
	if not is_instance_valid(body) or body.linear_velocity.length() > SETTLED_LINEAR_SPEED or body.angular_velocity.length() > SETTLED_ANGULAR_SPEED:
		return false
	var origin: Vector3 = body.global_position
	var query := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 0.005,origin + Vector3.DOWN * (RADIUS + 0.027),1)
	query.exclude = [body.get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var surface: Vector3 = hit["position"]
	return absf(origin.y - surface.y - RADIUS) < 0.007 and (hit["normal"] as Vector3).y > 0.4

func _update_readiness(delta: float) -> void:
	if sunk or not active or cue_strike_pending or cue_strike_time > 0.0:
		aim_ready = false
		settle_elapsed = 0.0
		return
	# A foreign impact or fall while pulling back must cancel power immediately.
	if charging:
		if not _supported_and_still(q_ball) or not _supported_and_still(score_ball):
			cancel_charge()
			aim_ready = false
			settle_elapsed = 0.0
		return
	if not _supported_and_still(q_ball) or not _supported_and_still(score_ball):
		aim_ready = false
		settle_elapsed = 0.0
		return
	settle_elapsed += delta
	if settle_elapsed >= SETTLE_SECONDS:
		aim_ready = true

func can_aim() -> bool:
	return active and aim_ready and not sunk and not cue_strike_pending and cue_strike_time <= 0.0

func reset_q_after_scratch() -> void:
	# A scratch never moves the scoring ball: preserve shot progress.
	aim_ready = false
	settle_elapsed = 0.0
	q_ball.freeze = true
	q_ball.global_position = start_position
	q_ball.linear_velocity = Vector3.ZERO
	q_ball.angular_velocity = Vector3.ZERO
	q_ball.freeze = false
	if occupant != null and occupant.has_method("reset_motion"):
		occupant.reset_motion()
	status_changed.emit("Q ball scratched and returned to the start. Scoring ball stays where it landed.")

func set_pocket_positions(positions: Array[Vector3]) -> void:
	all_pockets = positions.duplicate()
	if has_goal and not all_pockets.has(goal_position):
		all_pockets.append(goal_position)

func begin_charge() -> void:
	if not active or charging or cue_strike_pending or cue_strike_time > 0.0:
		return
	if not can_aim():
		status_changed.emit("Wait for both balls to settle before your next shot.")
		return
	charging = true
	shot_power = 0.0
	cue_direction = _aim_vector()

func pull_back(relative_y: float) -> void:
	if charging:
		shot_power = clampf(shot_power + relative_y / MAX_DRAG_PIXELS, 0.0, 1.0)

func cancel_charge() -> void:
	charging = false
	shot_power = 0.0

func release_charge() -> void:
	if not charging:
		return
	charging = false
	if not active or not aim_ready or shot_power < 0.025 or not _supported_and_still(q_ball) or not _supported_and_still(score_ball):
		shot_power = 0.0
		return
	cue_direction = _aim_vector()
	cue_strike_impulse = lerpf(SHOT_MIN_IMPULSE, max_cue_impulse, pow(shot_power, SHOT_POWER_CURVE))
	cue_strike_time = 0.09
	cue_strike_pending = true
	aim_ready = false
	settle_elapsed = 0.0
	shot_count += 1
	stroke_completed.emit(shot_count)
	status_changed.emit("STROKE %d  •  A/D steer  •  S brake  •  W limited boost" % shot_count)
	shot_power = 0.0

func clear() -> void:
	active = false
	charging = false
	cue_strike_pending = false
	cue_strike_time = 0.0
	all_pockets.clear()
	for child in get_children():
		remove_child(child)
		child.free()
	q_ball = null
	score_ball = null
	visual_initial_yaw = 0.0
	q_visual = null
	q_glass = null
	occupant = null
	cue = null
	score_visual = null
	aim_line = null
	aim_dots.clear()
	aim_material = null
	shot_count = 0
	boost_remaining = 1.0
	sunk = false
	aim_ready = false
	settle_elapsed = 0.0


# ---------------------------------------------------------------------------
# R42F additions
# ---------------------------------------------------------------------------

# Flat, felt-supported check used by the rest snap. Slopes/ramps never qualify,
# so a ball on a ramp is never frozen.
func _on_flat_felt(body: RigidBody3D) -> bool:
	var origin: Vector3 = body.global_position
	var query := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 0.005, origin + Vector3.DOWN * (RADIUS + 0.027), 1)
	query.exclude = [body.get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var surface: Vector3 = hit["position"]
	return (hit["normal"] as Vector3).y > 0.998 and absf(origin.y - surface.y - RADIUS) < 0.007

# Constant-deceleration rolling resistance, plus the rest snap that lets "both balls
# settled" succeed. Only acts on a ball resting on the table; a ball in the air or
# falling into a pocket is left entirely to the physics engine.
func _roll_resistance(body: RigidBody3D, delta: float, skip: bool) -> void:
	if not is_instance_valid(body) or skip:
		return
	var v: Vector3 = body.linear_velocity
	var flat := Vector2(v.x, v.z)
	var speed: float = flat.length()
	var w: Vector3 = body.angular_velocity
	if not _supported(body) or absf(v.y) > 0.25:
		return
	if speed < STOP_SPEED and w.length() * RADIUS < STOP_SPEED * 1.5 and _on_flat_felt(body):
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		return
	if speed < 0.0005:
		return
	var decel: float = ROLL_DECEL_BASE + ROLL_DECEL_SPEED * speed
	var new_speed: float = maxf(0.0, speed - decel * delta)
	var k: float = new_speed / speed
	body.linear_velocity = Vector3(v.x * k, v.y, v.z * k)
	body.angular_velocity = w * k

# True when the ball is resting on (or rolling along) table geometry beneath it.
func _supported(body: RigidBody3D) -> bool:
	var origin: Vector3 = body.global_position
	var query := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 0.005, origin + Vector3.DOWN * (RADIUS + 0.012), 1)
	query.exclude = [body.get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

# Dotted aim line: dots start just in front of the Q ball and run along the shot
# direction. The line grows as you pull back and fades from white to red with power.
# Dots are cut off where the line meets a rail or the scoring ball.
func _make_aim_line() -> void:
	aim_line = Node3D.new()
	aim_line.name = "ShotDirection_DottedAimLine"
	add_child(aim_line)
	aim_material = StandardMaterial3D.new()
	aim_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aim_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aim_material.disable_receive_shadows = true
	aim_material.render_priority = 8
	aim_material.albedo_color = Color.WHITE
	var dot_mesh := CylinderMesh.new()
	dot_mesh.top_radius = 0.0028
	dot_mesh.bottom_radius = 0.0028
	dot_mesh.height = 0.0008
	dot_mesh.radial_segments = 12
	aim_dots.clear()
	for i in range(AIM_DOT_COUNT):
		var dot := MeshInstance3D.new()
		dot.name = "Dot%02d" % i
		dot.mesh = dot_mesh
		dot.material_override = aim_material
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.visible = false
		aim_line.add_child(dot)
		aim_dots.append(dot)
	aim_line.visible = false

func _update_aim_line() -> void:
	if aim_line == null or q_ball == null or not is_instance_valid(q_ball):
		return
	var should_show: bool = active and not sunk and not cue_strike_pending and cue_strike_time <= 0.0 and (aim_ready or charging)
	aim_line.visible = should_show
	if not should_show:
		return
	var power: float = clampf(shot_power, 0.0, 1.0) if charging else 0.0
	aim_material.albedo_color = Color(1.0, 1.0, 1.0, 0.9).lerp(Color(1.0, 0.12, 0.08, 0.95), power)
	var dir: Vector3 = cue_direction if charging else _aim_vector()
	var origin: Vector3 = render_position(q_ball)
	var count: int = clampi(AIM_MIN_DOTS + int(round(power * float(AIM_DOT_COUNT - AIM_MIN_DOTS))), AIM_MIN_DOTS, AIM_DOT_COUNT)
	var max_len: float = RADIUS + 0.008 + float(count) * AIM_DOT_SPACING
	var query := PhysicsRayQueryParameters3D.create(origin + dir * (RADIUS + 0.002), origin + dir * (max_len + 0.02), 3)
	query.exclude = [q_ball.get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var cut: float = INF
	if not hit.is_empty():
		cut = ((hit["position"] as Vector3) - origin).dot(dir) - 0.010
	var base: Vector3 = origin + Vector3.DOWN * (RADIUS * 0.80)
	for i in range(AIM_DOT_COUNT):
		var dist: float = RADIUS + 0.008 + float(i) * AIM_DOT_SPACING
		var dot: MeshInstance3D = aim_dots[i]
		dot.visible = i < count and dist < cut
		if dot.visible:
			dot.global_position = base + dir * dist
