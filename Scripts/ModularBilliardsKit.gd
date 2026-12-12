extends RefCounted
## R41S: runtime-authored, reusable pool-table builder modules.
## Geometry AND physics use the exact same triangles (except decorative graphite).
## All dimensions are authored in centimetres; all world meshes are metres.
## All UVs are fixed-centimetre/world-space scale, never normalized by tile length.
const CM := 0.01
const POCKET_RADIUS_CM := 7.25
const FLOOR_HEIGHT_CM := 0.0
const WALL_OUTER_CM := 12.0
const INNER_CORNER_RADIUS_CM := 34.377468
const INNER_CORNER_OUTER_CM := 16.258
const INNER_CORNER_BOTTOM_CM := -18.33
const INNER_CORNER_TOP_CM := 5.35
const MIN_WALL_LENGTH_CM := 16.0
# R48 exact reference pivot span (not a stretched 300x170cm course platform).
const R48_REFERENCE_LENGTH_CM := 192.208
const R48_REFERENCE_WIDTH_CM := 102.516
const MODULE_IDS := ["F01", "S01", "iC01", "oC01", "P01", "P02", "iP01", "R01", "B01"]

static func is_module(id: String) -> bool:
	return id in MODULE_IDS

static func catalog_entry(id: String) -> Dictionary:
	var base: Dictionary = {"id":id,"source":"R41S_ModularBuilder","kind":"ModularPool", "display":id,"approval_status":"FUNCTIONAL_REVIEW_PENDING", "size_cm":[60,35], "local_aabb_cm":[[-50,-50,-20],[50,50,10]],"sockets":{}}
	match id:
		"F01":
			base["display"]="F01 — Resizable felt playing area"
			base["kind"]="PlayArea"
			base["size_cm"]=[R48_REFERENCE_LENGTH_CM,R48_REFERENCE_WIDTH_CM]
			base["local_aabb_cm"]=[[-R48_REFERENCE_LENGTH_CM*0.5,-R48_REFERENCE_WIDTH_CM*0.5,-1],[R48_REFERENCE_LENGTH_CM*0.5,R48_REFERENCE_WIDTH_CM*0.5,0]]
		"R01","B01":
			base["display"]="R01 — Eased elevation ramp" if id=="R01" else "B01 — Elevated physical bridge"
			base["kind"]="ElevationRamp" if id=="R01" else "Bridge"
			base["size_cm"]=[140,65]
			base["local_aabb_cm"]=[[-70,-33,-4],[70,33,100]]
			base["sockets"]={"in":{"xy_cm":[-70,0],"z_cm":0,"tangent_deg":0,"profile":"POOL_DECK_65"}, "out":{"xy_cm":[70,0],"z_cm":0,"tangent_deg":0,"profile":"POOL_DECK_65"}}
		"S01":
			base["display"]="S01 — Resizable straight wall"
			base["kind"]="StraightWall"
			base["size_cm"]=[100,12]
			base["local_aabb_cm"]=[[-50,-3,-8],[50,12,6]]
			base["sockets"]={"in":{"xy_cm":[-50,0],"z_cm":0,"tangent_deg":0,"profile":"POOL_RAIL"},"out":{"xy_cm":[50,0],"z_cm":0,"tangent_deg":0,"profile":"POOL_RAIL"}}
		"P02":
			base["display"]="P02 — Straight/side pocket"
			base["kind"]="SidePocket"
			base["pocket"]=true
			base["pocket_center_local_cm"]=[0,2.05]
			base["pocket_top_local_z_cm"]=0.0
			base["sockets"]={"in":{"xy_cm":[-24,0],"z_cm":0,"tangent_deg":0,"profile":"POOL_RAIL"},"out":{"xy_cm":[24,0],"z_cm":0,"tangent_deg":0,"profile":"POOL_RAIL"}}
		"P01","iP01":
			base["display"]="P01 — Outer corner pocket" if id=="P01" else "iP01 — Inner corner pocket"
			base["kind"]="CornerPocket"
			base["pocket"]=true
			# Measured center of original R48 CornerReceiver mesh, not tile pivot.
			base["pocket_center_local_cm"]=[-2.50,0.25]
			base["pocket_top_local_z_cm"]=0.0
			base["sockets"]={"out":{"xy_cm":[18.104,0],"z_cm":0,"tangent_deg":0,"profile":"POOL_RAIL"},"branch":{"xy_cm":[0,16.258],"z_cm":0,"tangent_deg":90,"profile":"POOL_RAIL"}}
		"iC01":
			base["display"]="iC01 — Continuous concave 90° rail (rotational master)"
			base["kind"]="CornerWall"
			base["source"]="R49 measured socket/radius envelope; R48 rail materials and profile"
			base["size_cm"]=[50.635468,50.635468]
			base["local_aabb_cm"]=[[0.0,-INNER_CORNER_OUTER_CM,INNER_CORNER_BOTTOM_CM],[INNER_CORNER_RADIUS_CM+INNER_CORNER_OUTER_CM,INNER_CORNER_RADIUS_CM,INNER_CORNER_TOP_CM]]
			base["sockets"]={"in":{"xy_cm":[0,0],"z_cm":0,"tangent_deg":0,"profile":"POOL_RAIL"},"out":{"xy_cm":[INNER_CORNER_RADIUS_CM,INNER_CORNER_RADIUS_CM],"z_cm":0,"tangent_deg":90,"profile":"POOL_RAIL"}}
		"oC01":
			base["display"]="oC01 — Original R49 outer rounded bend"
			base["kind"]="CornerWall"
			base["source"]="R49_OriginalSculpt"
			base["sockets"]={"in":{"xy_cm":[0,0],"z_cm":0,"tangent_deg":0,"profile":"POOL_RAIL"},"out":{"xy_cm":[34.377468,34.377468],"z_cm":0,"tangent_deg":90,"profile":"POOL_RAIL"}}
	if id in ["S01","P01","P02","iP01","oC01"]:
		base["source"]="R48/R49 original table sculpt"
		base["approval_status"]="R42B_SOURCE_GEOMETRY_INTEGRATED_REVIEW_PENDING"
	return base

# The four R48 corner receivers are not rotated copies of one mesh.
# SE and NW put the bowl in a different local quadrant than SW and NE.
# Use source receiver centroids, not a nominal rotated pocket center.
static func pocket_center_local_cm(rec:Dictionary) -> Array:
	var id:String=str(rec.get("asset_id",""))
	if id in ["P01","iP01"]:
		var yaw:float=float(rec.get("yaw_deg",0.0))
		var cardinal:int=posmod(roundi(yaw/90.0),4)
		if absf(wrapf(yaw-float(cardinal)*90.0,-180.0,180.0))<0.01 and cardinal%2==1 and id=="P01":
			return [0.25,-2.50]
		return [-2.50,0.25]
	if id=="P02":return [0.0,2.05]
	return [0.0,0.0]

static func _p(x_cm: float, y_cm: float, h_cm: float) -> Vector3:
	return Vector3(x_cm*CM,h_cm*CM,-y_cm*CM)

static func _tri(sets: Dictionary, role: String, a: Vector3,b: Vector3,c: Vector3) -> void:
	if (b-a).cross(c-a).length_squared() < 1e-16:
		return
	sets[role].append_array([a,b,c])

static func _quad(sets: Dictionary, role: String, a:Vector3,b:Vector3,c:Vector3,d:Vector3) -> void:
	_tri(sets,role,a,b,c)
	_tri(sets,role,a,c,d)

static func _mesh(points: Array, mat: Material, rec:Dictionary) -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(mat)
	var yaw:=deg_to_rad(float(rec.get("yaw_deg",0)))
	var xy:=Vector2(float(rec.get("x_cm",0)),float(rec.get("y_cm",0)))
	for i in range(0,points.size(),3):
		var a:Vector3=points[i]
		var b:Vector3=points[i+1]
		var c:Vector3=points[i+2]
		var normal:Vector3=(b-a).cross(c-a).normalized()
		for v in [a,b,c]:
			var source_xy:=Vector2(v.x,-v.z)/CM
			var world_xy:=source_xy.rotated(yaw)+xy
			surface.set_normal(normal)
			surface.set_uv(world_xy/12.5) # exactly 8 repeats/m; never resize UVs
			surface.add_vertex(v)
	surface.generate_tangents()
	return surface.commit()

static func _phys(node: Node3D, mesh: Mesh, name: String, floor: bool) -> void:
	var body:=StaticBody3D.new()
	body.name="PHYSICAL_"+name
	body.collision_layer=1
	body.collision_mask=0
	var pm:=PhysicsMaterial.new()
	# R50: "rough" makes the table surface's own friction win over the ball's (Jolt
	# otherwise uses the LOWER of the two). Ball-ball friction can then be realistically
	# low (little throw) while ball-felt / ball-cushion friction stay at 0.20.
	pm.friction=0.20
	pm.rough=true
	pm.bounce=0.94 if floor else 0.11
	pm.absorbent=true
	body.physics_material_override=pm
	node.add_child(body)
	var col:=CollisionShape3D.new()
	col.name="SameVisibleTriangles_Collider"
	var shape:=mesh.create_trimesh_shape()
	shape.backface_collision=true
	col.shape=shape
	body.add_child(col)

static func _box(sets:Dictionary,role:String,x0:float,x1:float,y0:float,y1:float,z0:float,z1:float) -> void:
	var p000:=_p(x0,y0,z0)
	var p100:=_p(x1,y0,z0)
	var p010:=_p(x0,y1,z0)
	var p110:=_p(x1,y1,z0)
	var p001:=_p(x0,y0,z1)
	var p101:=_p(x1,y0,z1)
	var p011:=_p(x0,y1,z1)
	var p111:=_p(x1,y1,z1)
	_quad(sets,role,p001,p101,p111,p011)  # visible outward/top face
	_quad(sets,role,p000,p100,p110,p010)
	_quad(sets,role,p000,p001,p101,p100)
	_quad(sets,role,p010,p110,p111,p011)
	_quad(sets,role,p000,p010,p011,p001)
	_quad(sets,role,p100,p101,p111,p110)

static func _straight(sets:Dictionary,x0:float,x1:float) -> void:
	# Sculpted rail: graphite is a cut segment of the top, NOT an overlay plate.
	_box(sets,"walnut",x0,x1,0.0,2.9,-7.7,4.7)
	_box(sets,"metal",x0,x1,2.9,5.2,4.55,4.76)
	_box(sets,"walnut",x0,x1,5.2,WALL_OUTER_CM,-7.7,4.7)
	# Physical bumper slopes inward at the top, so incoming contact pushes downward.
	_quad(sets,"rubber",_p(x0,-1.35,4.7),_p(x1,-1.35,4.7),_p(x1,0.0,1.35),_p(x0,0.0,1.35))
	_quad(sets,"rubber",_p(x0,0,1.35),_p(x1,0,1.35),_p(x1,0,-0.5),_p(x0,0,-0.5))

static func _curved(sets:Dictionary,pocket:bool=false,start_override:float=-1.0) -> void:
	# Symmetric 26cm arms: the inner quadrant (+x,+y) stays entirely clear.
	# The material side of both rails faces OUTSIDE that quadrant. No raised
	# invisible blockers or mismatch in straight-wall socket dimensions.
	var tmp:Dictionary={"walnut":[],"metal":[],"rubber":[],"felt":[],"well":[]}
	_straight(tmp,maxf(12.0,start_override) if pocket else start_override if start_override > 0.0 else 6.0,26.0)
	for role in ["walnut","metal","rubber"]:
		for i in range(0,tmp[role].size(),3):
			var a:Vector3=tmp[role][i]
			var b:Vector3=tmp[role][i+1]
			var c:Vector3=tmp[role][i+2]
			# South-facing x arm, mirror of standard rail (reverse triangle order).
			sets[role].append_array([Vector3(a.x,a.y,-a.z),Vector3(c.x,c.y,-c.z),Vector3(b.x,b.y,-b.z)])
			# West-facing y arm is the +90 degree rotation of the standard rail.
			sets[role].append_array([Vector3(a.z,a.y,-a.x),Vector3(b.z,b.y,-b.x),Vector3(c.z,c.y,-c.x)])


static func _well(sets:Dictionary) -> void:
	var r:=POCKET_RADIUS_CM
	var parts:=48
	for i in range(parts):
		var a:=TAU*float(i)/float(parts)
		var b:=TAU*float(i+1)/float(parts)
		var x0:=cos(a)*r
		var y0:=sin(a)*r
		var x1:=cos(b)*r
		var y1:=sin(b)*r
		_quad(sets,"well",_p(x0,y0,0),_p(x1,y1,0),_p(x1,y1,-16.5),_p(x0,y0,-16.5))
		_tri(sets,"well",_p(0,0,-16.5),_p(x1,y1,-16.5),_p(x0,y0,-16.5))

# Height strokes are ordered, compact and saved verbatim in the course JSON.
# Each stroke modifies the SAME F01 triangles used by the physics collider.
static func _mouth_position(cut:Variant) -> Vector2:
	if cut is Dictionary:return cut.get("xy",Vector2.ZERO) as Vector2
	return cut as Vector2

static func _mouth_radius(cut:Variant) -> float:
	return float(cut.get("radius_cm",POCKET_RADIUS_CM)) if cut is Dictionary else POCKET_RADIUS_CM

static func height_cm(rec:Dictionary,x:float,y:float,cuts:Array=[]) -> float:
	var sz:Dictionary=rec.get("size_cm",{})
	var ex:float=float(sz.get("length",R48_REFERENCE_LENGTH_CM))*0.5
	var ey:float=float(sz.get("width",R48_REFERENCE_WIDTH_CM))*0.5
	var edge:float=minf(ex-absf(x),ey-absf(y))
	if edge<=0.0:return 0.0
	var height:float=0.0
	for stroke in rec.get("sculpt_strokes",[]):
		var r:float=maxf(2.0,float(stroke.get("radius_cm",25.0)))
		var d:float=Vector2(x-float(stroke.get("x_cm",0)),y-float(stroke.get("y_cm",0))).length()
		if d>=r:continue
		var f:float=1.0-d/r
		var weight:float=f*f*(3.0-2.0*f)
		var kind:String=str(stroke.get("mode","raise"))
		if kind=="smooth" or kind=="flatten":
			height=lerpf(height,float(stroke.get("target_cm",0.0)),clampf(float(stroke.get("blend",0.35)),0,1)*weight)
		else:
			height+=float(stroke.get("delta_cm",0.0))*weight
	# No cliff against the straight real rails, at span end joins, or at wells.
	var edge_weight:float=clampf(edge/14.0,0.0,1.0)
	edge_weight=edge_weight*edge_weight*(3.0-2.0*edge_weight)
	for cut in cuts:
		var pocket_d:float=Vector2(x,y).distance_to(_mouth_position(cut))
		var pocket_weight:float=clampf((pocket_d-_mouth_radius(cut)-3.0)/12.0,0,1)
		pocket_weight=pocket_weight*pocket_weight*(3.0-2.0*pocket_weight)
		edge_weight=minf(edge_weight,pocket_weight)
	return clampf(height,-65.0,65.0)*edge_weight

# R50: the ORIGINAL R48 continuous felt collider outline (exact jaw-shaped pocket
# cut-outs, uninterrupted centre). A flat F01 on a standard pocket layout uses
# this outline as ONE flat polygon for both the visible felt and the collision,
# stretched only along the straight runs for non-standard F01 sizes. This replaces
# the 2cm grid of ~14,000 triangles whose internal edges caused ghost contacts.
const FOOTPRINT_PATH := "res://Assets/R48/TablePhysics/R48_OriginalFeltFootprint.geojson"
static var _outline_cache: PackedVector2Array = PackedVector2Array()

static func _original_outline_cm() -> PackedVector2Array:
	if not _outline_cache.is_empty():return _outline_cache
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(FOOTPRINT_PATH))
	if not parsed is Dictionary:return PackedVector2Array()
	var ring:Array=(((parsed as Dictionary).get("geometry",{}) as Dictionary).get("coordinates",[[]]) as Array)[0]
	var pts:=PackedVector2Array()
	for c in ring:pts.append(Vector2(float(c[0]),float(c[1]))*100.0)
	if pts.size()>1 and pts[0].distance_to(pts[pts.size()-1])<0.001:pts.remove_at(pts.size()-1)
	_outline_cache=pts
	return pts

static func _standard_pocket_layout(length:float,width:float,cuts:Array) -> bool:
	if cuts.size()!=6:return false
	var anchors:=[Vector2(-length*0.5,-width*0.5),Vector2(length*0.5,-width*0.5),Vector2(length*0.5,width*0.5),
		Vector2(-length*0.5,width*0.5),Vector2(0,-width*0.5),Vector2(0,width*0.5)]
	for a in anchors:
		var found:bool=false
		for c in cuts:
			if _mouth_position(c).distance_to(a)<8.0:
				found=true
				break
		if not found:return false
	return true

static func _flat_original_floor(sets:Dictionary,length:float,width:float,cuts:Array) -> bool:
	if length<150.0 or width<85.0 or not _standard_pocket_layout(length,width,cuts):return false
	var outline:PackedVector2Array=_original_outline_cm()
	if outline.size()<8:return false
	var dx:float=(length-R48_REFERENCE_LENGTH_CM)*0.5
	var dy:float=(width-R48_REFERENCE_WIDTH_CM)*0.5
	var poly:=PackedVector2Array()
	for v in outline:
		var p:=v
		if absf(p.x)>50.0:p.x+=signf(p.x)*dx
		if absf(p.y)>25.0:p.y+=signf(p.y)*dy
		poly.append(p)
	var idx:PackedInt32Array=Geometry2D.triangulate_polygon(poly)
	if idx.size()<3:return false
	for i in range(0,idx.size()-2,3):
		var a:Vector2=poly[idx[i]]
		var b:Vector2=poly[idx[i+1]]
		var c:Vector2=poly[idx[i+2]]
		# Counter-clockwise in (x, north-y) faces up in Godot space; orient every triangle up.
		if (b-a).cross(c-a)<0.0:
			var t:Vector2=b
			b=c
			c=t
		_tri(sets,"felt",_p(a.x,a.y,0.0),_p(b.x,b.y,0.0),_p(c.x,c.y,0.0))
	return true

static func _floor(sets:Dictionary,rec:Dictionary,cuts:Array) -> void:
	var sz:Dictionary=rec.get("size_cm",{})
	var width:float=maxf(65.0,float(sz.get("width",R48_REFERENCE_WIDTH_CM)))
	var length:float=maxf(110.0,float(sz.get("length",R48_REFERENCE_LENGTH_CM)))
	if (rec.get("sculpt_strokes",[]) as Array).is_empty() and _flat_original_floor(sets,length,width,cuts):
		return
	# 2cm physical steps, and identical tessellation on visible felt; holes are
	# actual missing triangles. The pocket receivers have matching open wells.
	var nx:int=ceili(length/2.0)
	var ny:int=ceili(width/2.0)
	# Sample once per heightfield vertex; shared edges are byte-identical and watertight.
	var heights:PackedFloat32Array=PackedFloat32Array()
	heights.resize((nx+1)*(ny+1))
	for ix in range(nx+1):
		var hx:float=length*(float(ix)/nx-0.5)
		for iy in range(ny+1):
			var hy:float=width*(float(iy)/ny-0.5)
			heights[ix*(ny+1)+iy]=height_cm(rec,hx,hy,cuts)
	for ix in range(nx):
		var x0:float=length*(float(ix)/nx-0.5)
		var x1:float=length*(float(ix+1)/nx-0.5)
		for iy in range(ny):
			var y0:float=width*(float(iy)/ny-0.5)
			var y1:float=width*(float(iy+1)/ny-0.5)
			var center:Vector2=Vector2((x0+x1)*0.5,(y0+y1)*0.5)
			var near_mouth:bool=false
			for cut in cuts:
				if center.distance_to(_mouth_position(cut))<_mouth_radius(cut)+5.0:
					near_mouth=true
					break
			# Half-centimetre grid ONLY around the receiver opening prevents
			# R41S blocky/notched circle, while leaving sculpt farfield efficient.
			var subdivisions:int=4 if near_mouth else 1
			for sx in range(subdivisions):
				for sy in range(subdivisions):
					var ax:float=lerpf(x0,x1,float(sx)/subdivisions)
					var bx:float=lerpf(x0,x1,float(sx+1)/subdivisions)
					var ay:float=lerpf(y0,y1,float(sy)/subdivisions)
					var by:float=lerpf(y0,y1,float(sy+1)/subdivisions)
					var midpoint:Vector2=Vector2((ax+bx)*0.5,(ay+by)*0.5)
					var inside_mouth:bool=false
					for cut in cuts:
						if midpoint.distance_squared_to(_mouth_position(cut))<pow(_mouth_radius(cut),2.0):
							inside_mouth=true
							break
					if inside_mouth:continue
					_quad(sets,"felt",
						_p(ax,ay,height_cm(rec,ax,ay,cuts)),_p(bx,ay,height_cm(rec,bx,ay,cuts)),
						_p(bx,by,height_cm(rec,bx,by,cuts)),_p(ax,by,height_cm(rec,ax,by,cuts)))

# Fully visible bridge/ramp decks; no invisible catch surfaces. A span may cross
# over another table, with a solid physical underside and sloped real side rails.
static func deck_height_cm(rec:Dictionary,x:float) -> float:
	var sz:Dictionary=rec.get("size_cm",{})
	var length:float=maxf(30.0,float(sz.get("length",140.0)))
	var t:float=clampf(x/length+0.5,0.0,1.0)
	if str(rec.get("asset_id",""))=="B01":return 0.0
	return float(rec.get("rise_cm",60.0))*(t*t*(3.0-2.0*t))

static func _oriented_quad(sets:Dictionary,role:String,points:Array,desired_normal:Vector3) -> void:
	if points.size()!=4:
		return
	var a:Vector3=points[0]
	var b:Vector3=points[1]
	var c:Vector3=points[2]
	var geometric:Vector3=(b-a).cross(c-a)
	if geometric.length_squared()<1e-16:
		return
	if geometric.dot(desired_normal)<0.0:
		_quad(sets,role,a,points[3],points[2],b)
	else:
		_quad(sets,role,a,b,c,points[3])

static func _elevated(sets:Dictionary,rec:Dictionary) -> void:
	var length:float=maxf(32.0,float(rec.get("size_cm",{}).get("length",140.0)))
	var width:float=maxf(32.0,float(rec.get("size_cm",{}).get("width",65.0)))
	var n:int=clampi(ceili(length/3.0),12,260)
	var half:float=width*0.5
	for i in range(n):
		var x0:float=length*(float(i)/n-0.5)
		var x1:float=length*(float(i+1)/n-0.5)
		var z0:float=deck_height_cm(rec,x0)
		var z1:float=deck_height_cm(rec,x1)
		# The felt deck and its underside remain the same connected physical slab.
		_quad(sets,"felt",_p(x0,-half,z0),_p(x1,-half,z1),_p(x1,half,z1),_p(x0,half,z0))
		_quad(sets,"walnut",_p(x0,half,z0-3.0),_p(x1,half,z1-3.0),_p(x1,-half,z1-3.0),_p(x0,-half,z0-3.0))
		for side in [-1.0,1.0]:
			# R48 measured cushion section, kept at true scale on both sides:
			# 0.58cm inner lip, 4.13cm crown, 3.55/3.02cm outer shoulder.
			var y_inner:float=side*(half-0.58)
			var y_top_outer:float=side*(half+3.55)
			var y_bottom_outer:float=side*(half+3.02)
			var y_outer:float=side*(half+5.0)
			var inward_normal:=Vector3(0.0,0.0,side)
			var outward_normal:=Vector3(0.0,0.0,-side)
			# Molded green cushion: closed profile with a vertical playing face,
			# level crown, and the source table's sloped outside shoulder.
			_oriented_quad(sets,"rubber",[
				_p(x0,y_inner,z0-0.06),_p(x1,y_inner,z1-0.06),
				_p(x1,y_inner,z1+4.08),_p(x0,y_inner,z0+4.08)],inward_normal)
			_oriented_quad(sets,"rubber",[
				_p(x0,y_inner,z0+4.08),_p(x1,y_inner,z1+4.08),
				_p(x1,y_top_outer,z1+4.08),_p(x0,y_top_outer,z0+4.08)],Vector3.UP)
			_oriented_quad(sets,"rubber",[
				_p(x0,y_top_outer,z0+4.08),_p(x1,y_top_outer,z1+4.08),
				_p(x1,y_bottom_outer,z1-0.06),_p(x0,y_bottom_outer,z0-0.06)],outward_normal)
			_oriented_quad(sets,"rubber",[
				_p(x0,y_bottom_outer,z0-0.06),_p(x1,y_bottom_outer,z1-0.06),
				_p(x1,y_inner,z1-0.06),_p(x0,y_inner,z0-0.06)],Vector3.DOWN)
			# Walnut guard follows the original R48 rail crown height. The narrow
			# graphite inlay is flush with that crown instead of floating or sitting low.
			var band_inner_y:float=side*(half+3.85)
			var band_outer_y:float=side*(half+4.70)
			_oriented_quad(sets,"walnut",[
				_p(x0,y_top_outer,z0+INNER_CORNER_TOP_CM),_p(x1,y_top_outer,z1+INNER_CORNER_TOP_CM),
				_p(x1,band_inner_y,z1+INNER_CORNER_TOP_CM),_p(x0,band_inner_y,z0+INNER_CORNER_TOP_CM)],Vector3.UP)
			_oriented_quad(sets,"walnut",[
				_p(x0,band_outer_y,z0+INNER_CORNER_TOP_CM),_p(x1,band_outer_y,z1+INNER_CORNER_TOP_CM),
				_p(x1,y_outer,z1+INNER_CORNER_TOP_CM),_p(x0,y_outer,z0+INNER_CORNER_TOP_CM)],Vector3.UP)
			_oriented_quad(sets,"walnut",[
				_p(x0,y_outer,z0-3.0),_p(x1,y_outer,z1-3.0),
				_p(x1,y_outer,z1+INNER_CORNER_TOP_CM),_p(x0,y_outer,z0+INNER_CORNER_TOP_CM)],outward_normal)
			_oriented_quad(sets,"walnut",[
				_p(x0,y_bottom_outer,z0-3.0),_p(x1,y_bottom_outer,z1-3.0),
				_p(x1,y_outer,z1-3.0),_p(x0,y_outer,z0-3.0)],Vector3.DOWN)
			_oriented_quad(sets,"metal",[
				_p(x0,band_inner_y,z0+INNER_CORNER_TOP_CM),_p(x1,band_inner_y,z1+INNER_CORNER_TOP_CM),
				_p(x1,band_outer_y,z1+INNER_CORNER_TOP_CM),_p(x0,band_outer_y,z0+INNER_CORNER_TOP_CM)],Vector3.UP)
			_oriented_quad(sets,"metal",[
				_p(x0,band_inner_y,z0+INNER_CORNER_TOP_CM-0.20),_p(x1,band_inner_y,z1+INNER_CORNER_TOP_CM-0.20),
				_p(x1,band_inner_y,z1+INNER_CORNER_TOP_CM),_p(x0,band_inner_y,z0+INNER_CORNER_TOP_CM)],inward_normal)
			_oriented_quad(sets,"metal",[
				_p(x0,band_outer_y,z0+INNER_CORNER_TOP_CM-0.20),_p(x1,band_outer_y,z1+INNER_CORNER_TOP_CM-0.20),
				_p(x1,band_outer_y,z1+INNER_CORNER_TOP_CM),_p(x0,band_outer_y,z0+INNER_CORNER_TOP_CM)],outward_normal)
			_oriented_quad(sets,"metal",[
				_p(x0,band_inner_y,z0+INNER_CORNER_TOP_CM-0.20),_p(x1,band_inner_y,z1+INNER_CORNER_TOP_CM-0.20),
				_p(x1,band_outer_y,z1+INNER_CORNER_TOP_CM-0.20),_p(x0,band_outer_y,z0+INNER_CORNER_TOP_CM-0.20)],Vector3.DOWN)
			# Seal both exposed longitudinal ends. They are hidden by the table
			# perimeter when connected, but remain closed on standalone connectors.
			if i==0 or i==n-1:
				var x:float=x0 if i==0 else x1
				var z:float=z0 if i==0 else z1
				var cap_normal:=Vector3.LEFT if i==0 else Vector3.RIGHT
				_oriented_quad(sets,"rubber",[
					_p(x,y_inner,z-0.06),_p(x,y_bottom_outer,z-0.06),
					_p(x,y_top_outer,z+4.08),_p(x,y_inner,z+4.08)],cap_normal)
				_oriented_quad(sets,"walnut",[
					_p(x,y_top_outer,z+4.7),_p(x,y_outer,z+4.7),
					_p(x,y_outer,z-3.0),_p(x,y_bottom_outer,z-3.0)],cap_normal)

static func create(record:Dictionary, materials:Dictionary, cuts:Array=[], include_physics:bool=true) -> Node3D:
	var id:String=str(record.get("asset_id",""))
	if id in ["iC01","oC01"]:
		push_error("%s is source-backed; construct it through SourceTiles/R42BOriginalModules, not ModularBilliardsKit.create()." % id)
		return Node3D.new()
	var result:=Node3D.new()
	result.name="Functional_"+id+"_VisualAndPhysical"
	var sets:Dictionary={"walnut":[],"felt":[],"metal":[],"rubber":[],"well":[]}
	match id:
		"F01":
			_floor(sets,record,cuts)
		"R01","B01":
			_elevated(sets,record)
		"S01":
			var length:float=maxf(MIN_WALL_LENGTH_CM,float(record.get("size_cm",{}).get("length",100.0)))
			_straight(sets,-length*0.5,length*0.5)
		"P02":
			_straight(sets,-26.0,-9.0)
			_straight(sets,9.0,26.0)
			_well(sets)
		"P01","iP01":
			# A concave interior receiver has a larger open approach than the
			# outside P01 pocket. Both use the same real physical catch well.
			_curved(sets,true,14.0 if id=="iP01" else 12.0)
			_well(sets)
	for role in ["felt","walnut","rubber","metal","well"]:
		var pts:Array=sets[role]
		if pts.is_empty(): continue
		var mat:Material=materials.get(role)
		var mesh:Mesh=_mesh(pts,mat,record)
		var visual:=MeshInstance3D.new()
		visual.name="VISUAL_"+role
		visual.mesh=mesh
		result.add_child(visual)
		if include_physics and role!="metal":_phys(result,mesh,role,role=="felt")
	return result
