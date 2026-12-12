extends Node3D
## R42F: the animated hand from godot_hand_in_ball.zip, living inside the Q ball.
##
## This is the package's HandController adapted for Poolgot:
##   * it is driven through update_from_ball(velocity, angular_velocity, dt), the same
##     call the old procedural hand used, so StrokeTest only swaps the occupant class;
##   * it only READS the ball and never applies a force to it;
##   * the hand clips are baked for a 0.236 m glass ball at 1.8x hand scale. The Q ball
##     is 0.0285 m, so the hand dynamics run in "model space" using Froude scaling
##     (lengths x k, velocities x sqrt(k), time x sqrt(k)). That makes a 1.9 m/s cue
##     strike on a pool-size ball feel like a ~5.5 m/s strike on the original, i.e.
##     the hand runs, stumbles and falls over at the same relative intensities.
##
## Node layout built at runtime (this node sits at the Q-ball centre, never rotates):
##   QBallBakedHand (this) -> Mount (on the glass wall, scaled) -> hand_rigged.glb

const HAND_SCENE: PackedScene = preload("res://Assets/Characters/QBallHandBaked/hand_rigged.glb")
const MODEL_INNER_RADIUS: float = 0.236
const MODEL_HAND_SCALE: float = 1.8
const GR: float = 9.81
const CLIPS: Array[String] = ["idle", "walk", "trot", "run"]
const CLIP_SPEED: Dictionary = {"walk": 0.123, "trot": 0.439, "run": 1.064}
const UP_T: Array[float] = [0.06, 0.30, 0.78]       # gait switch thresholds (hysteresis)
const DOWN_T: Array[float] = [0.035, 0.24, 0.62]
const MAX_SUBSTEP: float = 1.0 / 120.0               # model-time seconds, keeps the 40/s grip stable

enum State { STAND, STUMBLE, FALLING, GETTING_UP }

## World inner radius of the Q ball shell (collision radius 0.0285 minus the shell thickness).
@export var ball_inner_radius: float = 0.0280
@export var max_run_speed: float = 0.62              # hand-model m/s (x MODEL_HAND_SCALE)
@export var traction: float = 6.5                    # m/s^2 of grip on the glass (model space)
## 1.0 = clips play at their authored speed. Raise for a more frantic tiny hand.
@export var anim_time_scale: float = 1.0
@export var seed_value: int = 1357911

var state: State = State.STAND
var u: Vector3 = Vector3.DOWN                        # unit vector from ball centre to the hand
var w: Vector3 = Vector3.ZERO                        # hand velocity relative to centre (tangent, model space)
var hd: Vector3 = Vector3(0, 0, -1)                  # heading, tangent to the wall
var rho_speed: float = 0.0                           # hand speed relative to the shell (model space)
var climb_deg: float = 0.0
var mount: Node3D
var hand: Node3D

var _k: float = 1.0                                  # world/model length scale
var _prev_v: Vector3 = Vector3.ZERO
var _impact: float = 0.0
var _cool: float = 0.0
var _clip: String = ""
var _fall_suffix: String = ""
var _atr: float = 6.5
var _anim: AnimationPlayer
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_k = ball_inner_radius / MODEL_INNER_RADIUS
	_rng.seed = seed_value
	mount = Node3D.new()
	mount.name = "Mount"
	add_child(mount)
	hand = HAND_SCENE.instantiate() as Node3D
	hand.name = "AnimatedHand"
	mount.add_child(hand)
	_anim = hand.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null:
		push_error("QBallBakedHand: hand_rigged.glb has no AnimationPlayer; hand will be static")
	else:
		_anim.animation_finished.connect(_on_anim_finished)
		_anim.play("idle")
		_clip = "idle"
	_place_mount()

func state_name() -> String:
	return ["standing", "stumbling", "falling", "getting up"][state]

## Call after teleporting the ball (scratch reset) so the jump is not read as a hit.
func reset_motion() -> void:
	_prev_v = Vector3.ZERO
	_impact = 0.0

## Same signature as the old procedural hand. v/angular are WORLD-space ball values.
func update_from_ball(ball_velocity: Vector3, ball_angular: Vector3, dt: float) -> void:
	if mount == null:
		return
	var sk: float = sqrt(_k)
	var vm := Vector3(ball_velocity.x, 0.0, ball_velocity.z) / sk     # model-space ball velocity
	var wm: Vector3 = ball_angular * sk                                # model-space ball spin
	var dtm: float = minf(dt / sk, 0.12)
	var ri: float = MODEL_INNER_RADIUS

	# 1) slam: the shell jumps, the hand keeps its inertia
	var dv: Vector3 = vm - _prev_v
	_prev_v = vm
	var dvt: Vector3 = dv - u * u.dot(dv)
	_impact += dvt.length() * 0.55
	w -= dvt * 0.55

	# 2) grip: the hand runs to cancel the shell's surface velocity (sub-stepped for stability)
	var steps: int = maxi(1, ceili(dtm / MAX_SUBSTEP))
	var h: float = dtm / float(steps)
	for i in range(steps):
		var vs: Vector3 = wm.cross(u * ri)
		var al: float = acos(clampf(-u.y, -1.0, 1.0))
		var dwn: Vector3 = Vector3.DOWN - u * u.dot(Vector3.DOWN)
		dwn = dwn.normalized() if dwn.length() > 1e-4 else Vector3.ZERO
		var r: Vector3 = -vs + dwn * (1.4 * al)
		var vmax: float = max_run_speed * MODEL_HAND_SCALE
		if r.length() > vmax:
			r = r.normalized() * vmax
		_atr = traction * (1.0 - 0.45 * float(state == State.STUMBLE)) * (1.0 - 0.65 * float(state >= State.FALLING))
		var fr: Vector3 = -(w - vs - r) * 40.0
		if fr.length() > _atr:
			fr = fr.normalized() * _atr
		var g_t := Vector3(0, -GR, 0)
		g_t -= u * u.dot(g_t)
		w += (g_t + fr) * h
		u = (u + w * (h / ri)).normalized()
		w -= u * u.dot(w)

	# 3) wall limit (the hand cannot climb past ~83 degrees)
	const CL: float = 0.12
	if -u.y < CL:
		var hh: float = maxf(Vector2(u.x, u.z).length(), 1e-6)
		var kk: float = sqrt(1.0 - CL * CL) / hh
		u = Vector3(u.x * kk, -CL, u.z * kk)
		var up_t: Vector3 = (Vector3.UP - u * u.y).normalized()
		var wn: float = w.dot(up_t)
		if wn > 0.0:
			w -= up_t * (1.3 * wn)
	climb_deg = rad_to_deg(acos(clampf(-u.y, -1.0, 1.0)))

	# 4) heading follows the way the hand moves over the shell
	var vs2: Vector3 = wm.cross(u * ri)
	var rho: Vector3 = w - vs2
	rho_speed = rho.length()
	hd -= u * u.dot(hd)
	if hd.length_squared() < 1e-4:
		hd = Vector3(0, 0, -1) - u * u.dot(Vector3(0, 0, -1))
	hd = hd.normalized()
	if rho_speed > 0.05 and state < State.FALLING:
		var tgt: Vector3 = rho / rho_speed
		if hd.dot(tgt) < -0.85:
			tgt += u.cross(hd) * 0.6
		hd = hd.lerp(tgt, minf(1.0, 9.0 * dtm)).normalized()
		hd = (hd - u * u.dot(hd)).normalized()

	# 5) place the mount on the wall: +Y toward the centre, forward = -Z
	_place_mount()

	# 6) hard hits -> stumble / fall
	if _impact > 0.3:
		_on_impact(_impact)
	_impact = 0.0
	if state == State.STAND:
		_cool = maxf(0.0, _cool - dtm)
		_update_gait()

func _place_mount() -> void:
	var up_h: Vector3 = -u
	var right: Vector3 = hd.cross(up_h)
	var s: float = MODEL_HAND_SCALE * _k
	mount.transform = Transform3D(Basis(right, up_h, -hd) * s, u * ball_inner_radius)

func _update_gait() -> void:
	if _anim == null:
		return
	var i: int = maxi(0, CLIPS.find(_clip))
	while i < 3 and rho_speed > UP_T[i]:
		i += 1
	while i > 0 and rho_speed < DOWN_T[i - 1]:
		i -= 1
	var clip_name: String = CLIPS[i]
	if clip_name != _clip:
		_clip = clip_name
		_anim.play(clip_name, 0.25)
	var rate: float = 1.0 if i == 0 else clampf(rho_speed / float(CLIP_SPEED[clip_name]), 0.45, 2.4)
	_anim.speed_scale = rate * anim_time_scale

func _on_impact(m: float) -> void:
	if state >= State.FALLING or _cool > 0.0 or _anim == null:
		return
	var gait_s: int = maxi(0, CLIPS.find(_clip))
	var e: float = m * (1.0 + 0.25 * maxf(0.0, float(gait_s) - 1.0)) * (1.3 if climb_deg > 34.0 else 1.0)
	var pf: float = minf(0.7, maxf(0.0, (e - 3.1) / 4.5))
	var ps: float = minf(0.8, maxf(0.0, (e - 1.9) / 3.0))
	var r: float = _rng.randf()
	var side: String = "r" if _rng.randf() < 0.5 else "l"
	if r < pf:
		var ty: String = "back" if _rng.randf() < 0.35 else ("side" if _rng.randf() < 0.62 else "front")
		_fall_suffix = ty if ty == "front" else ty + "_" + side
		state = State.FALLING
		_clip = ""
		_anim.speed_scale = anim_time_scale
		_anim.play("fall_" + _fall_suffix, 0.08)
	elif r < pf + ps * (1.0 - pf) and state == State.STAND:
		state = State.STUMBLE
		_clip = ""
		_anim.speed_scale = anim_time_scale
		_anim.play("stumble_" + side, 0.08)

## Knock the hand over on demand (kind: "side_r", "side_l", "back_r", "back_l" or "front").
func knock_down(kind: String = "side_r") -> void:
	if state >= State.FALLING or _anim == null:
		return
	_fall_suffix = kind
	state = State.FALLING
	_clip = ""
	_anim.speed_scale = anim_time_scale
	_anim.play("fall_" + kind, 0.08)

func _on_anim_finished(anim_name: StringName) -> void:
	var n: String = String(anim_name)
	if state == State.STUMBLE and n.begins_with("stumble"):
		state = State.STAND
	elif state == State.FALLING and n.begins_with("fall"):
		state = State.GETTING_UP
		_anim.speed_scale = anim_time_scale
		_anim.play("getup_" + _fall_suffix, 0.1)
	elif state == State.GETTING_UP and n.begins_with("getup"):
		state = State.STAND
		_cool = 4.0
