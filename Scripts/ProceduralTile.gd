extends RefCounted
## Poolgot R07: player-parametric deck topology, genuine voids, and matching physics.
## Local frame is SOURCE Z-up in centimetres. Output GLB-equivalent mesh is in metres.
## The R48/R49 imports and the accepted R03 T source remain unmodified.
const PROFILE := [Vector2(0,-19.3), Vector2(0,-14.6), Vector2(2,-12.4), Vector2(3,-8.8), Vector2(5,-6.7), Vector2(6.7,0.9), Vector2(9.3,4.0), Vector2(12,4.5), Vector2(14.3,2.0), Vector2(14.5,-8), Vector2(13,-20.8), Vector2(5.2,-23.5)]
const RUBBER := [Vector2(-0.65,-15.8), Vector2(-0.65,-13), Vector2(0.6,-11.8), Vector2(3,-12.9), Vector2(3.5,-16.4), Vector2(3.5,-17), Vector2(-0.65,-17)]
const FLOOR_Z := -18.13
const WELL_RADIUS := 5.25
const WELL_DEPTH := 25.0
const POCKET_SIDES := 40
const STEP_CM := 4.0
var triangles: Dictionary = {}
var kind := ""
var params: Dictionary = {}
var opening: Dictionary = {}
var pocket: Dictionary = {}
var pocket_point := Vector2.ZERO
var pocket_active := false
var width_start := 104.0
var width_end := 104.0
var length_cm := 170.0
var radius_cm := 145.0
var is_t := false
var _hollow: PackedVector2Array = PackedVector2Array()

static func _smooth(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _env(t: float) -> float:
	return pow(sin(PI * clampf(t, 0.0, 1.0)), 2.0)

static func bounds_for(info: Dictionary) -> Vector2:
	var sockets: Dictionary = info.get("sockets", {})
	var last: Dictionary = sockets.get("out", {})
	return Vector2(float(last.get("xy_cm", [170, 0])[0]), float(last.get("xy_cm", [170, 0])[1]))

static func default_pocket(info: Dictionary) -> Dictionary:
	var id: String = str(info.get("id", ""))
	if id in ["PGP_06_ForkT","PGF_Track210"]:
		return {"enabled": false, "x_cm": 105.0, "y_cm": 0.0}
	if id == "PGP_05_Sweep90":
		return {"enabled": false, "x_cm": 102.5, "y_cm": 42.5}
	var p := bounds_for(info)
	return {"enabled": false, "x_cm": p.x * 0.5, "y_cm": 0.0}

static func _point_seg_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var edge := b - a
	var u: float = clampf((p-a).dot(edge) / maxf(edge.length_squared(), 0.000001), 0, 1)
	return p.distance_to(a + u * edge)

static func _planar_outline(info: Dictionary) -> PackedVector2Array:
	var id: String = str(info.get("id", ""))
	var outline := PackedVector2Array()
	if id in ["PGP_06_ForkT","PGF_Track210"] and bool(info.get("_branch_enabled", id == "PGP_06_ForkT")):
		outline.append(Vector2(0,-52)); outline.append(Vector2(210,-52)); outline.append(Vector2(210,52)); outline.append(Vector2(191,52))
		for j in range(1,25):
			var a: float = -PI * 0.5 - PI * 0.5 * float(j)/24.0
			outline.append(Vector2(191,86) + Vector2(cos(a),sin(a))*34.0)
		outline.append(Vector2(157,170)); outline.append(Vector2(53,170));outline.append(Vector2(53,86))
		for j in range(1,25):
			var a: float = -PI * 0.5 * float(j)/24.0
			outline.append(Vector2(19,86) + Vector2(cos(a),sin(a))*34.0)
		outline.append(Vector2(0,52))
	elif id == "PGP_05_Sweep90":
		for i in range(65):
			var u: float = float(i)/64.0
			var a: float = u * PI * 0.5
			var center := Vector2(145*sin(a), 145*(1-cos(a)))
			outline.append(center + Vector2(-sin(a), cos(a))*52)
		for i in range(64,-1,-1):
			var u: float = float(i)/64.0
			var a: float = u * PI * 0.5
			var center := Vector2(145*sin(a), 145*(1-cos(a)))
			outline.append(center - Vector2(-sin(a), cos(a))*52)
	else:
		var p := bounds_for(info)
		var w0 := 52.0
		var w1 := 80.0 if id == "PGP_07_WidthFlare" else 52.0
		outline = PackedVector2Array([Vector2(0,-w0),Vector2(p.x,-w1),Vector2(p.x,w1),Vector2(0,w0)])
	return outline

static func pocket_is_valid(info: Dictionary, data: Dictionary) -> bool:
	if not bool(data.get("enabled", false)):
		return true
	var center := Vector2(float(data.get("x_cm", 0)), float(data.get("y_cm", 0)))
	var configured := info.duplicate(true)
	# Caller supplies the exact on/off branch state for validation; base PGF is straight.
	var boundary := _planar_outline(configured)
	if not Geometry2D.is_point_in_polygon(center, boundary):
		return false
	for i in range(boundary.size()):
		if _point_seg_distance(center, boundary[i], boundary[(i+1)%boundary.size()]) < WELL_RADIUS + 11.0:
			return false
	return true

func build(info: Dictionary, record: Dictionary, materials: Dictionary) -> Dictionary:
	kind = str(info.get("id", ""))
	is_t = bool(record.get("branch", {}).get("enabled", kind == "PGP_06_ForkT")) and kind in ["PGP_06_ForkT","PGF_Track210"]
	params = record.get("warp", {}).duplicate(true)
	opening = record.get("opening", {}).duplicate(true)
	pocket = record.get("procedural_pocket", {}).duplicate(true)
	var check_info: Dictionary = info.duplicate(true)
	check_info["_branch_enabled"] = is_t
	pocket_active = bool(pocket.get("enabled", false)) and pocket_is_valid(check_info, pocket)
	pocket_point = Vector2(float(pocket.get("x_cm", 0.0)), float(pocket.get("y_cm", 0.0)))
	_hollow = PackedVector2Array()
	triangles.clear()
	for role in ["walnut", "felt", "rubber", "brass", "well"]:
		triangles[role] = []
	length_cm = float(info.get("sockets", {}).get("out", {}).get("xy_cm", [170,0])[0])
	width_end = 160.0 if kind == "PGP_07_WidthFlare" else 104.0
	if pocket_active:
		for i in range(POCKET_SIDES):
			var a: float = TAU * float(i) / float(POCKET_SIDES)
			var raw: Vector2 = pocket_point + Vector2(cos(a),sin(a))*WELL_RADIUS
			var deformed: Vector3 = _sample_surface(raw.x,raw.y)
			_hollow.append(Vector2(deformed.x,deformed.y))
	if is_t:
		_make_t_floor()
		_make_t_rails()
	else:
		_make_path_floor()
		_make_path_rails()
	if pocket_active:
		_make_pocket_well()
	if kind == "PGP_08_Bridge":
		_make_bridge_supports()
	var visual := Node3D.new()
	visual.name = "ProceduralDeck_Visual"
	var collision := Node3D.new()
	collision.name = "ProceduralDeck_PhysicalMesh"
	var count := 0
	for role in triangles.keys():
		var pts: Array = triangles[role]
		if pts.is_empty():
			continue
		var mesh: ArrayMesh = _make_mesh(pts, materials.get(role, materials.get("walnut")))
		if mesh.get_surface_count() == 0:
			continue
		var display := MeshInstance3D.new()
		display.name = "Generated_%s" % role
		display.mesh = mesh
		visual.add_child(display)
		if role != "brass":
			var phys := MeshInstance3D.new()
			phys.name = "COL_%s" % role
			phys.mesh = mesh
			collision.add_child(phys)
		count += int(pts.size()/3)
	return {"visual":visual,"collision":collision,"triangles":count,"pocket":pocket_active}

func _make_mesh(pts: Array, material: Material) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)
	for i in range(0,pts.size(),3):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i+1]
		var c: Vector3 = pts[i+2]
		var cross := (b-a).cross(c-a)
		if cross.length_squared() < 0.0000001:
			continue
		var n: Vector3 = cross.normalized()
		for p in [a,b,c]:
			tool.set_normal(n)
			tool.set_uv(Vector2(p.x/70.0, p.y/70.0))
			tool.add_vertex(p*0.01)
	tool.generate_tangents()
	return tool.commit()

func _tri(role: String, a: Vector3, b: Vector3, c: Vector3) -> void:
	triangles[role].append(a)
	triangles[role].append(b)
	triangles[role].append(c)

func _quad(role: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(role,a,b,c)
	_tri(role,b,d,c)

func _long_width(u: float) -> float:
	return lerpf(width_start,width_end,_smooth(u)) + float(params.get("flare_cm",0.0))*_env(u)

func _track_surface(u: float, v: float, extra_z: float=0.0) -> Vector3:
	var center: Vector2
	var normal: Vector2
	if kind == "PGP_05_Sweep90":
		var theta: float = PI*0.5*u
		center = Vector2(radius_cm*sin(theta),radius_cm*(1.0-cos(theta)))
		normal = Vector2(-sin(theta),cos(theta))
	else:
		center = Vector2(length_cm*u,0)
		normal = Vector2(0,1)
	var env := _env(u)
	center += normal*float(params.get("bend_cm", 0.0))*env
	var xy: Vector2 = center + normal*(_long_width(u)*0.5*v)
	var z: float = FLOOR_Z + extra_z
	if kind == "PGP_03_RiseRamp":
		z += 18.0*_smooth(u)
	if kind == "PGP_04_BankedRun":
		z += 8.0*env*v
	z += env*(float(params.get("heave_cm",0)) + float(params.get("camber_cm",0))*v)
	return Vector3(xy.x,xy.y,z)

func _t_env(x: float, y: float) -> float:
	# Three independently pinned boundaries. Zero value AND slope at every T socket.
	return _smooth(x/38.0)*_smooth((210.0-x)/38.0)*_smooth((170.0-y)/38.0)

func _t_surface(x: float, y: float, extra_z: float = 0.0) -> Vector3:
	var e: float = _t_env(x,y)
	return Vector3(x + float(params.get("flare_cm",0))*e*(x-105)/104.0,
		y + float(params.get("bend_cm",0))*e,
		FLOOR_Z+extra_z+e*(float(params.get("heave_cm",0))+float(params.get("camber_cm",0))*(y/70.0)))

func _sample_surface(x: float, y: float) -> Vector3:
	if is_t:
		return _t_surface(x,y)
	var xy := Vector2(x,y)
	if kind == "PGP_05_Sweep90":
		var ang: float = atan2(x, radius_cm-y)
		var u: float = clampf(ang/(PI*0.5),0,1)
		var c := Vector2(radius_cm*sin(u*PI*.5),radius_cm*(1-cos(u*PI*.5)))
		var n := Vector2(-sin(u*PI*.5),cos(u*PI*.5))
		var v: float = clampf((xy-c).dot(n)/(_long_width(u)*.5),-1,1)
		return _track_surface(u,v)
	var u: float = clampf(x/maxf(length_cm,1.0),0,1)
	return _track_surface(u,clampf(y/(_long_width(u)*0.5),-1,1))

func _make_path_floor() -> void:
	var n: int = maxi(32, ceili(length_cm/STEP_CM))
	var cross: int = 24
	for i in range(n):
		var u0: float = float(i)/float(n)
		var u1: float = float(i+1)/float(n)
		for j in range(cross):
			var v0: float = -1.0 + 2.0*float(j)/cross
			var v1: float = -1.0 + 2.0*float(j+1)/cross
			var a := _track_surface(u0,v0)
			var b := _track_surface(u1,v0)
			var c := _track_surface(u0,v1)
			var d := _track_surface(u1,v1)
			_deck_tri(a,b,c)
			_deck_tri(b,d,c)
	# Underlying wooden shell, with the same EXACT pocket exclusion as the cloth.
	# No invisible solid bridge is allowed across the receiver.
	for i in range(n):
		var u0: float = float(i)/n
		var u1: float = float(i+1)/n
		for side in [-1.0,1.0]:
			var e0 := _track_surface(u0,side)
			var e1 := _track_surface(u1,side)
			_quad("walnut",e0,e1,e0+Vector3(0,0,-7.3),e1+Vector3(0,0,-7.3))
	for i in [0.0,1.0]:
		for j in range(cross):
			var v0: float = -1.0+2.0*j/cross
			var v1: float = -1.0+2.0*(j+1)/cross
			var a := _track_surface(i,v0)
			var b := _track_surface(i,v1)
			_quad("walnut",a,b,a+Vector3(0,0,-7.3),b+Vector3(0,0,-7.3))

func _make_t_floor() -> void:
	# Main rectangle and a fanned continuous shoulder/branch strip, sharing NO overlapping faces.
	# Main contains the full horizontal run and physically joins both curved shoulder lobes.
	var nx: int = 54
	var ny: int = 27
	for i in range(nx):
		for j in range(ny):
			var x0: float = 210.0*i/nx
			var x1: float = 210.0*(i+1)/nx
			var y0: float = -52+104.0*j/ny
			var y1: float = -52+104.0*(j+1)/ny
			_deck_tri(_t_surface(x0,y0),_t_surface(x1,y0),_t_surface(x0,y1))
			_deck_tri(_t_surface(x1,y0),_t_surface(x1,y1),_t_surface(x0,y1))
	var count: int = 34
	for j in range(count):
		var y0: float = 52+118.0*j/count
		var y1: float = 52+118.0*(j+1)/count
		var l0: float = _t_left(y0)
		var l1: float = _t_left(y1)
		var r0: float = _t_right(y0)
		var r1: float = _t_right(y1)
		for i in range(28):
			var q0: float = float(i)/28.0
			var q1: float = float(i+1)/28.0
			var a := _t_surface(lerpf(l0,r0,q0),y0)
			var b := _t_surface(lerpf(l0,r0,q1),y0)
			var c := _t_surface(lerpf(l1,r1,q0),y1)
			var d := _t_surface(lerpf(l1,r1,q1),y1)
			_deck_tri(a,b,c)
			_deck_tri(b,d,c)
	# Extruded perimeter shell. These structural sides contain no phantom deck surface.
	var outline := _planar_outline({"id":kind,"_branch_enabled":true})
	for i in range(outline.size()):
		var a2 := outline[i]
		var b2 := outline[(i+1)%outline.size()]
		var a := _t_surface(a2.x,a2.y)
		var b := _t_surface(b2.x,b2.y)
		_quad("walnut",a,b,a+Vector3(0,0,-7.3),b+Vector3(0,0,-7.3))

func _t_left(y: float) -> float:
	if y>=86:
		return 53.0
	return 19.0+sqrt(maxf(0.0,34.0*34.0-pow(y-86.0,2)))

func _t_right(y: float) -> float:
	if y>=86:
		return 157.0
	return 191.0-sqrt(maxf(0.0,34.0*34.0-pow(y-86.0,2)))

func _deck_tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	var region: Array = [Vector2(a.x,a.y),Vector2(b.x,b.y),Vector2(c.x,c.y)]
	if pocket_active:
		if _far_from_circle(region):
			_pass_deck_triangle(a,b,c)
			return
		# Remove circle polygon via successive half-plane subdivision.
		# Each outside piece is retained; only the final interior is discarded.
		var inside: Array = [a,b,c]
		for side in range(_hollow.size()):
			var left: Vector2 = _hollow[side]
			var right: Vector2 = _hollow[(side+1)%_hollow.size()]
			var outside: Array = _clip_halfplane(inside,left,right,false)
			_fan_deck(outside)
			inside = _clip_halfplane(inside,left,right,true)
			if inside.is_empty():
				break
	else:
		_pass_deck_triangle(a,b,c)

func _far_from_circle(points: Array) -> bool:
	var x0: float = INF
	var x1: float = -INF
	var y0: float = INF
	var y1: float = -INF
	for p in points:
		x0 = minf(x0,p.x);x1=maxf(x1,p.x)
		y0 = minf(y0,p.y);y1=maxf(y1,p.y)
	return pocket_point.x < x0-WELL_RADIUS or pocket_point.x > x1+WELL_RADIUS or pocket_point.y < y0-WELL_RADIUS or pocket_point.y > y1+WELL_RADIUS

func _clip_halfplane(poly: Array, edge_a: Vector2, edge_b: Vector2, keep_inside: bool) -> Array:
	if poly.is_empty():
		return []
	var result: Array = []
	var side: Vector2 = edge_b-edge_a
	for i in range(poly.size()):
		var a: Vector3 = poly[i]
		var b: Vector3 = poly[(i+1)%poly.size()]
		var da: float = side.cross(Vector2(a.x,a.y)-edge_a)
		var db: float = side.cross(Vector2(b.x,b.y)-edge_a)
		var ain: bool = da >= -0.0000001 if keep_inside else da <= 0.0000001
		var bin: bool = db >= -0.0000001 if keep_inside else db <= 0.0000001
		if ain:
			result.append(a)
		if ain != bin:
			var ratio: float = clampf(da/(da-db),0,1)
			result.append(a.lerp(b,ratio))
	return result

func _fan_deck(vertices: Array) -> void:
	if vertices.size() < 3:
		return
	for i in range(1,vertices.size()-1):
		_pass_deck_triangle(vertices[0],vertices[i],vertices[i+1])

func _pass_deck_triangle(a: Vector3,b: Vector3,c: Vector3) -> void:
	# Walnut structural top and cloth share identical excluded triangle topology.
	var normal := (b-a).cross(c-a)
	if normal.z < 0:
		var hold: Vector3 = b
		b = c
		c = hold
	_tri("walnut",a,b,c)
	_tri("felt",a+Vector3(0,0,.035),b+Vector3(0,0,.035),c+Vector3(0,0,.035))
	# Thin *actual* floor thickness beneath the cutout, but NO under-hole crossing.
	_tri("walnut",c+Vector3(0,0,-7.3),b+Vector3(0,0,-7.3),a+Vector3(0,0,-7.3))

func _has_gap(side: String) -> bool:
	if not bool(opening.get("enabled",false)):
		return false
	var target: String = str(opening.get("side","left"))
	return target == side or target == "all" or (target == "both" and side in ["left","right"])

func _gap_range() -> Vector2:
	var start: float = clampf(float(opening.get("start_pct",30))*0.01,0.12,0.78)
	var end: float = clampf(float(opening.get("end_pct",70))*0.01,start+0.08,0.88)
	return Vector2(start,end)

func _rail_lift(u: float, side: String) -> float:
	if not _has_gap(side):
		return 1.0
	var gap := _gap_range()
	var fade: float = 0.055
	if u < gap.x-fade or u > gap.y+fade:
		return 1.0
	if u > gap.x and u < gap.y:
		return 0.0
	if u <= gap.x:
		return maxf(0.08,1.0-_smooth((u-(gap.x-fade))/fade)*0.92)
	return maxf(0.08, _smooth((u-gap.y)/fade)*0.92+0.08)

func _make_path_rails() -> void:
	if kind == "PGP_01_OpenDeck":
		return
	for side in [-1.0,1.0]:
		var label: String = "left" if side>0 else "right"
		var running: Array = []
		var n: int = maxi(32,ceili(length_cm/STEP_CM))
		for j in range(n+1):
			var u: float = float(j)/n
			var fade: float = 1.0
			if kind == "PGP_02_RailToOpen":
				fade = 1.0-_smooth(u)
				if u > 0.96:
					if running.size()>1: _rail_run(running,label)
					running = []
					continue
			else:
				if _has_gap(label) and _rail_lift(u,label) <= 0.0:
					if running.size()>1: _rail_run(running,label)
					running = []
					continue
				fade = _rail_lift(u,label)
			running.append({"u":u,"v":side,"fade":maxf(0.08,fade),"xy":Vector2.ZERO})
		if running.size()>1:
			_rail_run(running,label)

func _make_t_rails() -> void:
	var bottom: Array = []
	for j in range(55):
		var u: float = float(j)/54.0
		var fade: float = _rail_lift(u,"bottom")
		if _has_gap("bottom") and fade<=0.0:
			if bottom.size()>1:_rail_run(bottom,"bottom")
			bottom = []
			continue
		bottom.append({"xy":Vector2(210.0*u,-52),"fade":maxf(0.08,fade),"u":u,"v":-1.0,"t":true,"out":Vector2(0,-1)})
	if bottom.size()>1:_rail_run(bottom,"bottom")
	for side in ["left","right"]:
		var samples: Array = []
		var edge_x: float = 0.0 if side == "left" else 210.0
		var elbow_x: float = 19.0 if side=="left" else 191.0
		var bx: float = 53.0 if side=="left" else 157.0
		var sign: float = 1.0 if side=="left" else -1.0
		for i in range(8):
			var u: float = float(i)/7.0
			samples.append(Vector2(lerpf(edge_x,elbow_x,u),52))
		for i in range(1,25):
			var u: float = float(i)/24
			var ang: float = -PI/2 + sign*PI/2*u if side=="left" else -PI/2 -PI/2*u
			var center := Vector2(19,86) if side=="left" else Vector2(191,86)
			samples.append(center+Vector2(cos(ang),sin(ang))*34)
		for i in range(1,23):
			var u: float = float(i)/22
			samples.append(Vector2(bx,lerpf(86,170,u)))
		var pieces: Array = []
		var total: float = 0
		for i in range(1,samples.size()):total += samples[i].distance_to(samples[i-1])
		var advanced: float = 0
		for i in range(samples.size()):
			if i>0:advanced += samples[i].distance_to(samples[i-1])
			var fraction: float = advanced/maxf(total,0.001)
			var fade: float = _rail_lift(fraction,side)
			if _has_gap(side) and fade <= 0.0:
				if pieces.size()>1:_rail_run(pieces,side)
				pieces=[]
				continue
			var out: Vector2 = Vector2.ZERO
			if i == 0: out = Vector2(0,1)
			elif i == samples.size()-1:out = Vector2(-1,0) if side=="left" else Vector2(1,0)
			else:
				var tangent: Vector2 = (samples[i+1]-samples[i-1]).normalized()
				out = Vector2(-tangent.y,tangent.x) if side=="left" else Vector2(tangent.y,-tangent.x)
			pieces.append({"xy":samples[i],"out":out,"fade":maxf(0.08,fade),"u":fraction,"t":true})
		if pieces.size()>1:_rail_run(pieces,side)

func _rail_run(data: Array, side: String) -> void:
	if data.size() < 2:
		return
	var contours: Array = []
	var cushions: Array = []
	var brass: Array = []
	var out_sign: float = 1.0 if side=="left" else -1.0
	for node in data:
		var u: float = float(node.get("u",0))
		var fade: float = float(node.get("fade",1))
		var contour: Array = []
		var rubber: Array = []
		var metal: Array = []
		if is_t:
			var pt: Vector2 = node["xy"]
			var outward: Vector2 = node["out"]
			var foot: Vector3 = _t_surface(pt.x,pt.y)
			for p in PROFILE:
				var loc: Vector2 = pt + outward*p.x*fade
				var q := _t_surface(loc.x,loc.y)
				contour.append(Vector3(q.x,q.y, q.z+(p.y-FLOOR_Z)*fade))
			for p in RUBBER:
				var loc: Vector2 = pt + outward*p.x*fade
				var q := _t_surface(loc.x,loc.y)
				rubber.append(Vector3(q.x,q.y,q.z+(p.y-FLOOR_Z)*fade))
			for p in [Vector2(9.9,3.9),Vector2(11.1,3.9),Vector2(11.1,3.74),Vector2(9.9,3.74)]:
				var loc: Vector2 = pt + outward*p.x*fade
				var q := _t_surface(loc.x,loc.y)
				metal.append(Vector3(q.x,q.y,q.z+(p.y-FLOOR_Z)*fade))
		else:
			var side_f: float = float(node["v"])
			var width: float = _long_width(u)*.5
			var foot: Vector3 = _track_surface(u,side_f)
			for p in PROFILE:
				var q := _track_surface(u,side_f*(1.0+p.x*fade/maxf(width,1.0)))
				contour.append(Vector3(q.x,q.y,q.z+(p.y-FLOOR_Z)*fade))
			for p in RUBBER:
				var q := _track_surface(u,side_f*(1.0+p.x*fade/maxf(width,1.0)))
				rubber.append(Vector3(q.x,q.y,q.z+(p.y-FLOOR_Z)*fade))
			for p in [Vector2(9.9,3.9),Vector2(11.1,3.9),Vector2(11.1,3.74),Vector2(9.9,3.74)]:
				var q := _track_surface(u,side_f*(1.0+p.x*fade/maxf(width,1.0)))
				metal.append(Vector3(q.x,q.y,q.z+(p.y-FLOOR_Z)*fade))
		contours.append(contour)
		cushions.append(rubber)
		brass.append(metal)
	_sweep_closed("walnut",contours,out_sign)
	_sweep_closed("rubber",cushions,out_sign)
	_sweep_closed("brass",brass,out_sign)

func _sweep_closed(role: String, rows: Array, flip: float) -> void:
	if rows.is_empty():return
	var k: int = rows[0].size()
	for i in range(rows.size()-1):
		for j in range(k):
			var nxt: int = (j+1)%k
			var a: Vector3 = rows[i][j]
			var b: Vector3 = rows[i][nxt]
			var c: Vector3 = rows[i+1][j]
			var d: Vector3 = rows[i+1][nxt]
			if flip>0:
				_quad(role,a,c,b,d)
			else:
				_quad(role,a,b,c,d)
	# The original 104cm walnut cross-section is CONCAVE; a first-vertex fan
	# overlaps the contour and becomes a phantom physics blocker at a socket.
	# Triangulate the actual profile, keeping each cap truly planar/hard-shaded.
	var flat := PackedVector2Array()
	if role == "walnut":
		for point in PROFILE: flat.append(point)
	elif role == "rubber":
		for point in RUBBER: flat.append(point)
	else:
		for point in [Vector2(9.9,3.9),Vector2(11.1,3.9),Vector2(11.1,3.74),Vector2(9.9,3.74)]:
			flat.append(point)
	var cap_indices: PackedInt32Array = Geometry2D.triangulate_polygon(flat)
	if cap_indices.is_empty():
		push_error("Poolgot: procedural %s rail cap triangulation failed" % role)
		return
	for cap_row in [0,rows.size()-1]:
		var step: Vector3 = (rows[1][0] as Vector3) - (rows[0][0] as Vector3) if cap_row == 0 else (rows[-1][0] as Vector3) - (rows[-2][0] as Vector3)
		var outward: Vector3 = -step.normalized() if cap_row == 0 else step.normalized()
		for t in range(0,cap_indices.size(),3):
			var a: Vector3 = rows[cap_row][cap_indices[t]]
			var b: Vector3 = rows[cap_row][cap_indices[t+1]]
			var c: Vector3 = rows[cap_row][cap_indices[t+2]]
			if (b-a).cross(c-a).dot(outward) < 0.0:
				_tri(role,a,c,b)
			else:
				_tri(role,a,b,c)

func _make_pocket_well() -> void:
	var top: Array = []
	for i in range(POCKET_SIDES):
		var a: float = TAU * float(i) / POCKET_SIDES
		var q: Vector2 = pocket_point+Vector2(cos(a),sin(a))*WELL_RADIUS
		top.append(_sample_surface(q.x,q.y))
	for i in range(POCKET_SIDES):
		var a: Vector3 = top[i]
		var b: Vector3 = top[(i+1)%POCKET_SIDES]
		var a_inner := a+Vector3(0,0,-WELL_DEPTH)
		var b_inner := b+Vector3(0,0,-WELL_DEPTH)
		_quad("well",a,b,a_inner,b_inner)
		var middle: Vector3 = _sample_surface(pocket_point.x,pocket_point.y)
		_tri("well",middle+Vector3(0,0,-WELL_DEPTH-1),a_inner,b_inner)
		# Visible thin metal mouth gasket, flush with the felt instead of a fake floor overlay.
		var rad: Vector2 = (_hollow[i]-pocket_point).normalized()
		var rad_b: Vector2 = (_hollow[(i+1)%POCKET_SIDES]-pocket_point).normalized()
		var raw_a: Vector2 = pocket_point+Vector2(cos(TAU*float(i)/POCKET_SIDES),sin(TAU*float(i)/POCKET_SIDES))*(WELL_RADIUS+0.55)
		var raw_b: Vector2 = pocket_point+Vector2(cos(TAU*float((i+1)%POCKET_SIDES)/POCKET_SIDES),sin(TAU*float((i+1)%POCKET_SIDES)/POCKET_SIDES))*(WELL_RADIUS+0.55)
		var outer_a: Vector3 = _sample_surface(raw_a.x,raw_a.y)
		var outer_b: Vector3 = _sample_surface(raw_b.x,raw_b.y)
		_quad("brass",a+Vector3(0,0,.043),b+Vector3(0,0,.043),outer_a+Vector3(0,0,.043),outer_b+Vector3(0,0,.043))

func _make_bridge_supports() -> void:
	# Independent grounded support geometry does not replace/close the top playing surface.
	for u in [0.10,0.28,0.46,0.64,0.82,0.95]:
		for y in [-41.0,41.0]:
			var x: float = length_cm*u
			_add_box(Vector3(x,y,-48),Vector3(7,7,40))
	for y in [-55.0,55.0]:
		_add_box(Vector3(length_cm*0.5,y,-27),Vector3(length_cm-10,5,4))

func _add_box(center: Vector3, size: Vector3) -> void:
	var p: Array = []
	for dx in [-1.0,1.0]:
		for dy in [-1.0,1.0]:
			for dz in [-1.0,1.0]:
				p.append(center+Vector3(size.x*dx,size.y*dy,size.z*dz)*0.5)
	var faces := [[0,2,1,3],[4,5,6,7],[0,1,4,5],[2,6,3,7],[0,4,2,6],[1,3,5,7]]
	for f in faces:
		_quad("walnut",p[f[0]],p[f[1]],p[f[2]],p[f[3]])

static func pocket_surface_point(info: Dictionary, record: Dictionary) -> Vector3:
	var patch = load("res://Scripts/ProceduralTile.gd").new()
	patch.kind = str(info.get("id",""))
	patch.is_t = bool(record.get("branch",{}).get("enabled", patch.kind=="PGP_06_ForkT")) and patch.kind in ["PGP_06_ForkT","PGF_Track210"]
	patch.params = record.get("warp",{})
	patch.length_cm = float(info.get("sockets",{}).get("out",{}).get("xy_cm",[170,0])[0])
	patch.width_end = 160.0 if patch.kind=="PGP_07_WidthFlare" else 104.0
	var data: Dictionary = record.get("procedural_pocket",{})
	return patch._sample_surface(float(data.get("x_cm",0)),float(data.get("y_cm",0)))

static func deform_source_point(point: Vector3, info: Dictionary, warp: Dictionary) -> Vector3:
	# Input and output metres in imported source Z-up mesh coordinates.
	# Connector cuts are mathematically exact: do not re-quantize their vertices
	# through a cm->m round-trip (Godot Vector3 uses float32, so even a zero warp
	# can shift a socket point by one ULP).
	var planar_cm := Vector2(point.x * 100.0, point.y * 100.0)
	for socket in info.get("sockets", {}).values():
		var xy: Array = socket.get("xy_cm", [0.0, 0.0])
		var socket_xy := Vector2(float(xy[0]), float(xy[1]))
		var heading: float = deg_to_rad(float(socket.get("tangent_deg", 0.0)))
		var along := Vector2(cos(heading), sin(heading))
		var lateral := Vector2(-along.y, along.x)
		var delta := planar_cm - socket_xy
		if absf(delta.dot(along)) < 0.002 and absf(delta.dot(lateral)) <= 90.0:
			return point
	var id: String = str(info.get("id",""))
	var p: Vector3 = point*100.0
	var x: float = p.x
	var y: float = p.y
	var e: float = 0.0
	var lateral: float = 0.0
	var n := Vector2(0,1)
	if id in ["PGP_06_ForkT","PGF_Track210"] and bool(warp.get("_branch_enabled", id=="PGP_06_ForkT")):
		e = _smooth(x/38.0)*_smooth((210.0-x)/38.0)*_smooth((170.0-y)/38.0)
		p.x += float(warp.get("flare_cm",0))*e*(x-105)/104.0
		p.y += float(warp.get("bend_cm",0))*e
		p.z += e*(float(warp.get("heave_cm",0))+float(warp.get("camber_cm",0))*(y/70.0))
	elif id == "PGP_05_Sweep90":
		var theta: float = clampf(atan2(x,145.0-y),0,PI*0.5)
		var u: float = theta/(PI*0.5)
		e = _env(u)
		n = Vector2(-sin(theta),cos(theta))
		var c := Vector2(145*sin(theta),145*(1-cos(theta)))
		lateral = (Vector2(x,y)-c).dot(n)
		var shift: float = (float(warp.get("bend_cm",0))+lateral*float(warp.get("flare_cm",0))/52.0)*e
		p.x += n.x*shift
		p.y += n.y*shift
		p.z += e*(float(warp.get("heave_cm",0))+float(warp.get("camber_cm",0))*lateral/52.0)
	else:
		var length: float = float(info.get("sockets",{}).get("out",{}).get("xy_cm",[170,0])[0])
		e = _env(clampf(x/maxf(length,1.0),0,1))
		p.y += e*(float(warp.get("bend_cm",0))+y*float(warp.get("flare_cm",0))/52.0)
		p.z += e*(float(warp.get("heave_cm",0))+float(warp.get("camber_cm",0))*y/52.0)
	return p*0.01
