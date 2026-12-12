extends RefCounted
## Poolgot R08: a SINGLE ramp piece can become a full 3D loop by editing its path.
## Geometry and static collision come from the same swept cross-sections.
## Source convention: centimetres, X forward, Y side, Z up; SourceTiles converts to Godot.
## The original R48/R49 and accepted R03 T meshes are not modified.
const FLOOR_Z := -18.13
const WOOD_THICKNESS := 7.3
const HALF_WIDTH := 52.0
const LOOP_BIAS := 0.55  # broad-bottom non-circular loop keeps entry/exit separated
const PROFILE := [Vector2(0,-19.3),Vector2(0,-14.6),Vector2(2,-12.4),Vector2(3,-8.8),Vector2(5,-6.7),Vector2(6.7,0.9),Vector2(9.3,4.0),Vector2(12,4.5),Vector2(14.3,2.0),Vector2(14.5,-8),Vector2(13,-20.8),Vector2(5.2,-23.5)]
const RUBBER := [Vector2(-0.65,-15.8),Vector2(-0.65,-13),Vector2(0.6,-11.8),Vector2(3,-12.9),Vector2(3.5,-16.4),Vector2(3.5,-17),Vector2(-0.65,-17)]
const BRASS := [Vector2(9.9,3.9),Vector2(11.1,3.9),Vector2(11.1,3.74),Vector2(9.9,3.74)]
var samples: Array = []
var triangles: Dictionary = {}
var triangle_uvs: Dictionary = {}
var total_distance_cm := 0.0

static func settings(record: Dictionary) -> Dictionary:
	var base := {"enabled":false,"front_curve_deg":0.0,"side_curve_deg":0.0,"radius_cm":120.0,"entry_cm":70.0,"exit_cm":70.0,"camber_deg":0.0,"flare_cm":0.0,"loop_offset_cm":165.0}
	var custom: Dictionary = record.get("ramp", {})
	for key in custom.keys():
		base[key] = custom[key]
	return base

static func validate(record: Dictionary) -> String:
	var p: Dictionary = settings(record)
	if not bool(p.get("enabled",false)):
		return ""
	if absf(float(p["front_curve_deg"])) > 360.0: return "Frontside curvature must be within +/-360 degrees."
	if absf(float(p["side_curve_deg"])) > 180.0: return "Side curvature must be within +/-180 degrees."
	if float(p["radius_cm"]) < 85.0 or float(p["radius_cm"]) > 300.0: return "Loop radius must be 85–300 cm."
	if float(p["entry_cm"]) < 45.0 or float(p["exit_cm"]) < 45.0: return "Keep at least 45 cm of straight runway at each socket."
	if absf(float(p["camber_deg"])) > 65.0: return "Bank/camber must remain within +/-65 degrees."
	if absf(float(p["flare_cm"])) > 32.0: return "Flare must remain within +/-32 cm."
	if float(p["loop_offset_cm"]) < 0.0 or float(p["loop_offset_cm"]) > 400.0: return "Loop side separation must remain 0–400 cm."
	if absf(float(p["front_curve_deg"])) >= 270.0:
		var trail: Array = calculate_path(p)
		# Coarse conservative broad-phase; crossing samples away from one another
		# along the track may not occupy the same place in 3D.
		for i in range(0,trail.size(),4):
			for j in range(i+24,trail.size(),4):
				var a: Dictionary = trail[i]
				var b: Dictionary = trail[j]
				if float(b["s_cm"])-float(a["s_cm"]) < 170.0: continue
				if (a["pos"] as Vector3).distance_to(b["pos"]) < 70.0:
					return "Ramp self-crosses: increase loop side separation or change side curve / radius."
	return ""

static func exit_socket(record: Dictionary) -> Dictionary:
	var p: Dictionary = settings(record)
	var trail: Array = calculate_path(p)
	var last: Dictionary = trail[trail.size()-1]
	var center: Vector3 = last["pos"]
	var pitch: float = float(p["front_curve_deg"])
	# Only a level, identical source-profile socket can join ordinary flat-source pieces.
	var level: bool = absf(wrapf(pitch,-180.0,180.0)) < 0.001
	return {"xy_cm":[center.x,center.y],"z_cm":center.z-FLOOR_Z,
		"tangent_deg":wrapf(float(p["side_curve_deg"]),-180.0,180.0),
		"pitch_deg":0.0 if level else wrapf(pitch,-180.0,180.0),
		"profile":"PG_RAIL_104"}

static func _tangent(pitch: float, yaw: float) -> Vector3:
	return Vector3(cos(pitch)*cos(yaw),cos(pitch)*sin(yaw),sin(pitch))

static func calculate_path(config: Dictionary) -> Array:
	var pitch_total: float = deg_to_rad(float(config.get("front_curve_deg",0.0)))
	var yaw_total: float = deg_to_rad(float(config.get("side_curve_deg",0.0)))
	var radius: float = float(config.get("radius_cm",120.0))
	var lead: float = float(config.get("entry_cm",70.0))
	var runout: float = float(config.get("exit_cm",70.0))
	var camber: float = deg_to_rad(float(config.get("camber_deg",0.0)))
	var flare: float = float(config.get("flare_cm",0.0))
	var loop_offset: float = float(config.get("loop_offset_cm",165.0))*clampf(absf(pitch_total)/TAU,0.0,1.0)
	var body_length: float = maxf(radius*absf(pitch_total),170.0)
	# Cross-section samples at both ends are horizontal; intermediate samples use
	# a full 3D local frame. The profile is swept as geometry, not GPU vertex artifice.
	var count_lead: int = maxi(1,ceili(lead/3.5))
	var count_body: int = maxi(80,ceili(body_length/3.5))
	var count_exit: int = maxi(1,ceili(runout/3.5))
	var path: Array = []
	var position := Vector3(0,0,FLOOR_Z)
	var cumulative := 0.0
	for i in range(count_lead+1):
		if i > 0:
			var ds: float = lead / count_lead
			position += Vector3(ds,0,0)
			cumulative += ds
		path.append(_frame(position,0.0,0.0,0.0,0.0,cumulative))
	for i in range(1,count_body+1):
		var q0: float = float(i-1)/count_body
		var q1: float = float(i)/count_body
		var qm: float = (q0+q1)*0.5
		var mid_pitch: float = pitch_total*qm
		var mid_yaw: float = yaw_total*qm
		# Vary curvature radius, NOT pitch to connect different socket rings.
		# At a 360-degree vertical loop, positive pitch parts rise and negative
		# parts descend; bias lengthens forward-facing arcs, separating entrances.
		var ds: float = (body_length/count_body)*(1.0+LOOP_BIAS*cos(mid_pitch))
		position += _tangent(mid_pitch,mid_yaw)*ds
		cumulative += ds
		var bank: float = camber*pow(sin(PI*q1),2.0)
		var extra_width: float = flare*pow(sin(PI*q1),2.0)
		var side_shift: float = q1*q1*(3.0-2.0*q1)*loop_offset
		path.append(_frame(position+Vector3(0,side_shift,0),pitch_total*q1,yaw_total*q1,bank,extra_width,cumulative))
	position += Vector3(0,loop_offset,0)
	# Force the analytically known closed vertical displacement to exact zero.
	# This is a numerical correction only, not a hidden change of mesh/socket pitch.
	if absf(absf(float(config.get("front_curve_deg",0.0)))-360.0)<0.00001:
		var correction: float = position.z-FLOOR_Z
		if absf(correction)<0.02:
			position.z = FLOOR_Z
			var final_body: Dictionary = path[path.size()-1]
			final_body["pos"] = position
	var last_direction: Vector3 = _tangent(pitch_total,yaw_total)
	for i in range(1,count_exit+1):
		var ds: float = runout/count_exit
		position += last_direction*ds
		cumulative += ds
		path.append(_frame(position,pitch_total,yaw_total,0.0,0.0,cumulative))
	# Cross sections must be perpendicular to the ACTUAL swept centerline,
	# including the editable lateral drift; do not shade bent mesh as straight.
	for i in range(1,path.size()-1):
		var a: Vector3 = path[i-1]["pos"]
		var b: Vector3 = path[i+1]["pos"]
		var tangent: Vector3 = (b-a).normalized()
		var yaw: float = float(path[i]["yaw"])
		var left: Vector3 = Vector3(-sin(yaw),cos(yaw),0)
		left = (left-tangent*left.dot(tangent)).normalized()
		var up: Vector3 = tangent.cross(left).normalized()
		var bank: float = float(path[i]["bank"])
		path[i]["tangent"] = tangent
		path[i]["lateral"] = left*cos(bank)+up*sin(bank)
		path[i]["up"] = up*cos(bank)-left*sin(bank)
	return path

static func _frame(position: Vector3, pitch: float, yaw: float, bank: float, flare: float, distance: float) -> Dictionary:
	var tangent: Vector3 = _tangent(pitch,yaw)
	var left := Vector3(-sin(yaw),cos(yaw),0.0)
	var normal: Vector3 = tangent.cross(left).normalized()
	var lateral: Vector3 = left*cos(bank) + normal*sin(bank)
	var upward: Vector3 = normal*cos(bank) - left*sin(bank)
	return {"pos":position,"tangent":tangent,"lateral":lateral,"up":upward,"width":104.0+flare,"s_cm":distance,"bank":bank,"yaw":yaw}

static func bounds_for(record: Dictionary) -> Array:
	var path: Array = calculate_path(settings(record))
	var lo := Vector3(INF,INF,INF)
	var hi := Vector3(-INF,-INF,-INF)
	for frame in path:
		var center: Vector3 = frame["pos"]
		var lateral: Vector3 = frame["lateral"]
		var up: Vector3 = frame["up"]
		for side in [-1.0,1.0]:
			for height in [-24.0,25.0]:
				var q: Vector3 = center + lateral*(HALF_WIDTH+18.0)*side + up*height
				lo = lo.min(q)
				hi = hi.max(q)
	return [[lo.x,lo.y,lo.z],[hi.x,hi.y,hi.z]]

func _emit(role: String,a: Vector3,b: Vector3,c: Vector3,
	ua: Vector2=Vector2.ZERO,ub: Vector2=Vector2.ZERO,uc: Vector2=Vector2.ZERO) -> void:
	triangles[role].append(a);triangles[role].append(b);triangles[role].append(c)
	triangle_uvs[role].append(ua);triangle_uvs[role].append(ub);triangle_uvs[role].append(uc)

func _quad(role: String,a: Vector3,b: Vector3,c: Vector3,d: Vector3,
	ua: Vector2=Vector2.ZERO,ub: Vector2=Vector2.ZERO,uc: Vector2=Vector2.ZERO,ud: Vector2=Vector2.ZERO) -> void:
	_emit(role,a,b,c,ua,ub,uc)
	_emit(role,b,d,c,ub,ud,uc)

static func _surface(frame: Dictionary,lateral_cm: float,height_cm: float=0.0) -> Vector3:
	return (frame["pos"] as Vector3) + (frame["lateral"] as Vector3)*lateral_cm + (frame["up"] as Vector3)*height_cm

func _role_mesh(pts: Array, coords: Array, mat: Material) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(mat)
	for i in range(0,pts.size(),3):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i+1]
		var c: Vector3 = pts[i+2]
		var normal := (b-a).cross(c-a)
		if normal.length_squared() < 1e-9: continue
		for corner in range(3):
			var q: Vector3 = pts[i+corner]
			surface.set_normal(normal.normalized())
			surface.set_uv(coords[i+corner])
			surface.add_vertex(q*0.01)
	surface.generate_tangents()
	return surface.commit()

func _sweep_rail(role: String, side: float, profile: Array, start_idx: int, end_idx: int) -> void:
	if end_idx <= start_idx: return
	var rings: Array = []
	var ring_uvs: Array = []
	var arc: Array = []
	arc.append(0.0)
	for j in range(1,profile.size()):
		arc.append(float(arc[-1])+profile[j].distance_to(profile[j-1]))
	for i in range(start_idx,end_idx+1):
		var frame: Dictionary = samples[i]
		var r: Array = []
		var uv: Array = []
		for j in range(profile.size()):
			var pt: Vector2 = profile[j]
			var offset: float = (float(frame["width"])*0.5+pt.x)*side
			var height: float = pt.y-FLOOR_Z
			r.append(_surface(frame,offset,height))
			uv.append(Vector2(float(frame["s_cm"])/70.0,float(arc[j])/70.0))
		rings.append(r)
		ring_uvs.append(uv)
	for i in range(rings.size()-1):
		for j in range(profile.size()):
			var k: int = (j+1)%profile.size()
			if side>0.0:
				_quad(role,rings[i][j],rings[i+1][j],rings[i][k],rings[i+1][k],
					ring_uvs[i][j],ring_uvs[i+1][j],ring_uvs[i][k],ring_uvs[i+1][k])
			else:
				_quad(role,rings[i][j],rings[i][k],rings[i+1][j],rings[i+1][k],
					ring_uvs[i][j],ring_uvs[i][k],ring_uvs[i+1][j],ring_uvs[i+1][k])
	# Concave hardwood rail profiles require triangulation (a naive vertex-0
	# fan produces overlapping faces). Keep both connector caps truly planar.
	var polygon := PackedVector2Array()
	for vertex in profile:polygon.append(vertex)
	var cap_indices: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
	for cap in [0,rings.size()-1]:
		var target: Vector3 = -(samples[start_idx]["tangent"] as Vector3) if cap==0 else (samples[end_idx]["tangent"] as Vector3)
		for i in range(0,cap_indices.size(),3):
			var ia: int = cap_indices[i]
			var ib: int = cap_indices[i+1]
			var ic: int = cap_indices[i+2]
			var a: Vector3 = rings[cap][ia]
			var b: Vector3 = rings[cap][ib]
			var c: Vector3 = rings[cap][ic]
			var uv_a := polygon[ia]/70.0
			var uv_b := polygon[ib]/70.0
			var uv_c := polygon[ic]/70.0
			if (b-a).cross(c-a).dot(target)<0.0:
				_emit(role,a,c,b,uv_a,uv_c,uv_b)
			else:
				_emit(role,a,b,c,uv_a,uv_b,uv_c)

func _rail_sections(record: Dictionary,side: float) -> Array:
	var sections: Array = []
	var opening: Dictionary = record.get("opening",{})
	if not bool(opening.get("enabled",false)):
		return [[0,samples.size()-1]]
	var target: String = str(opening.get("side","left"))
	var label: String = "left" if side>0 else "right"
	if target != label and target != "all" and target != "both":
		return [[0,samples.size()-1]]
	var start: float = clampf(float(opening.get("start_pct",30))*0.01,0.12,0.78)
	var end: float = clampf(float(opening.get("end_pct",70))*0.01,start+0.08,0.88)
	var total: float = float(samples[-1]["s_cm"])
	var before: int = 0
	var after: int = samples.size()-1
	for i in range(samples.size()):
		var u: float = float(samples[i]["s_cm"])/total
		if u < start: before = i
		if u <= end: after = i
	sections.append([0,before])
	sections.append([after+1,samples.size()-1])
	return sections

func build(record: Dictionary,materials: Dictionary) -> Dictionary:
	var error: String = validate(record)
	if error!="":
		push_error("Poolgot ramp invalid: "+error)
		return {}
	samples = calculate_path(settings(record))
	triangles = {"walnut":[],"felt":[],"rubber":[],"brass":[]}
	triangle_uvs = {"walnut":[],"felt":[],"rubber":[],"brass":[]}
	var cross: int = 24
	for i in range(samples.size()-1):
		var a: Dictionary = samples[i]
		var b: Dictionary = samples[i+1]
		for j in range(cross):
			var v0: float = -1.0+2.0*j/cross
			var v1: float = -1.0+2.0*(j+1)/cross
			var half0: float = float(a["width"])*0.5
			var half1: float = float(b["width"])*0.5
			var p00 := _surface(a,v0*half0,0)
			var p01 := _surface(a,v1*half0,0)
			var p10 := _surface(b,v0*half1,0)
			var p11 := _surface(b,v1*half1,0)
			# Same triangulation on both wood and felt, no z-world thickness that
			# could accidentally seal an inverted/vertical loop.
			var uv00 := Vector2(float(a["s_cm"])/70.0,v0*half0/70.0)
			var uv01 := Vector2(float(a["s_cm"])/70.0,v1*half0/70.0)
			var uv10 := Vector2(float(b["s_cm"])/70.0,v0*half1/70.0)
			var uv11 := Vector2(float(b["s_cm"])/70.0,v1*half1/70.0)
			_quad("walnut",p00,p10,p01,p11,uv00,uv10,uv01,uv11)
			_quad("felt",p00+(a["up"] as Vector3)*0.035,p10+(b["up"] as Vector3)*0.035,
				p01+(a["up"] as Vector3)*0.035,p11+(b["up"] as Vector3)*0.035,uv00,uv10,uv01,uv11)
			_quad("walnut",p01-(a["up"] as Vector3)*WOOD_THICKNESS,p11-(b["up"] as Vector3)*WOOD_THICKNESS,
				p00-(a["up"] as Vector3)*WOOD_THICKNESS,p10-(b["up"] as Vector3)*WOOD_THICKNESS,uv01,uv11,uv00,uv10)
		for side in [-1.0,1.0]:
			var edge0: Vector3 = _surface(a,side*float(a["width"])*0.5)
			var edge1: Vector3 = _surface(b,side*float(b["width"])*0.5)
			var under0: Vector3 = edge0-(a["up"] as Vector3)*WOOD_THICKNESS
			var under1: Vector3 = edge1-(b["up"] as Vector3)*WOOD_THICKNESS
			var u0 := Vector2(float(a["s_cm"])/70.0,0)
			var u1 := Vector2(float(b["s_cm"])/70.0,0)
			var v0 := Vector2(float(a["s_cm"])/70.0,WOOD_THICKNESS/70.0)
			var v1 := Vector2(float(b["s_cm"])/70.0,WOOD_THICKNESS/70.0)
			if side>0.0:
				_quad("walnut",edge0,edge1,under0,under1,u0,u1,v0,v1)
			else:
				_quad("walnut",edge1,edge0,under1,under0,u1,u0,v1,v0)
	for end_idx in [0,samples.size()-1]:
		var frame: Dictionary = samples[end_idx]
		for j in range(cross):
			var v0: float = -1.0+2.0*j/cross
			var v1: float = -1.0+2.0*(j+1)/cross
			var half: float = float(frame["width"])*0.5
			var p0: Vector3 = _surface(frame,v0*half)
			var p1: Vector3 = _surface(frame,v1*half)
			var under0: Vector3 = p0-(frame["up"] as Vector3)*WOOD_THICKNESS
			var under1: Vector3 = p1-(frame["up"] as Vector3)*WOOD_THICKNESS
			var u0 := Vector2(v0*half/70.0,0)
			var u1 := Vector2(v1*half/70.0,0)
			var v_under0 := Vector2(v0*half/70.0,WOOD_THICKNESS/70.0)
			var v_under1 := Vector2(v1*half/70.0,WOOD_THICKNESS/70.0)
			if end_idx==0:
				_quad("walnut",p0,p1,under0,under1,u0,u1,v_under0,v_under1)
			else:
				_quad("walnut",p1,p0,under1,under0,u1,u0,v_under1,v_under0)
	for side in [-1.0,1.0]:
		for section in _rail_sections(record,side):
			if section[1]-section[0] < 1: continue
			_sweep_rail("walnut",side,PROFILE,section[0],section[1])
			_sweep_rail("rubber",side,RUBBER,section[0],section[1])
			_sweep_rail("brass",side,BRASS,section[0],section[1])
	var visual := Node3D.new()
	visual.name = "LoopCapableRamp_Visual"
	var collision := Node3D.new()
	collision.name = "LoopCapableRamp_Collision"
	var triangle_count := 0
	for role in triangles.keys():
		var pts: Array = triangles[role]
		if pts.is_empty(): continue
		var mesh: ArrayMesh = _role_mesh(pts,triangle_uvs[role],materials.get(role,materials.get("walnut")))
		if mesh.get_surface_count() == 0:continue
		var node := MeshInstance3D.new()
		node.name = "R08_"+role
		node.mesh = mesh
		visual.add_child(node)
		if role!="brass":
			var physical := MeshInstance3D.new()
			physical.mesh = mesh
			physical.name = "COL_"+role
			collision.add_child(physical)
		triangle_count+=pts.size()/3
	return {"visual":visual,"collision":collision,"triangles":triangle_count,
		"out_socket":exit_socket(record),"samples":samples.size()}
