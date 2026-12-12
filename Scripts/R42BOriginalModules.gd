extends RefCounted
## R42B: original R48/R49 table sculpt, installed INSIDE the playable modular builder.
## The approved R48 wood, cushions, pocket mouths and receiver stay the visible
## source of truth. Heightfields and elevation decks remain procedural.
## Original R48 table's baked collision is cut into matching physical modules.
## Source geometry is NEVER stretched: rail lengths consist of source mesh cuts
## <=54cm, and each cut preserves original vertex positions, normals, materials.
const ORIGINAL_RAIL := "res://Assets/R48/Models/SM_PB48_South_WestStraight_LongRail.gltf"
const ORIGINAL_CORNER := "res://Assets/R48/Models/SM_PB48_South_WestEnd_CornerPocket.gltf"
const ORIGINAL_SIDE := "res://Assets/R48/Models/SM_PB48_South_Center_SidePocket.gltf"
const SOURCE_PHYS := "res://Assets/R42B/Physics/R42B_%s_OriginalBakedRailCollider.glb"
const SOURCE_MODELS := {
	"iC01":"res://Assets/R49/Models/SM_PB49_InnerCorner_Rounded90.gltf",
	"oC01":"res://Assets/R49/Models/SM_PB49_OuterCorner_Rounded90.gltf"
}
# R50: managed end walls (perim_west / perim_east) are cut from the ORIGINAL
# R48 end-rail model + its original collider, not from the long-rail model. The
# long rail's cushion face sits 3.26cm inboard of its pivot; the original end
# rail's face sits on the pivot, which is what lines it up with the corner jaws.
const END_RAIL_VISUAL := "res://Assets/R48/Models/SM_PB48_Middle_%sEnd_EndRail.gltf"
const END_RAIL_PHYS := "res://Assets/R42B/Physics/R50_EndRail_%s_OriginalBakedRailCollider.glb"
const END_RAIL_LONG_CM := 70.0
const CM := 0.01
const SOURCE_LONG_CM := 54.0
var clipped_cache: Dictionary = {}
var prepared_cache:Dictionary = {}
var collider_shapes:Dictionary = {}

func _get_visual(host: Node, path: String) -> PackedScene:
	return host._cached_scene(path,false) as PackedScene

func _get_collision(host: Node,path:String) -> PackedScene:
	return host._cached_scene(path,true) as PackedScene

func _flat_source_bed_hidden(node:Node) -> void:
	# Remove, don't just hide: the original source's flat table bed cannot
	# cover the R42A procedural sculpt surface or fill a pocket mouth.
	for c in node.get_children():
		if c is MeshInstance3D and c.name.contains("R46_VisualFeltBed"):
			node.remove_child(c)
			c.free()
		else:_flat_source_bed_hidden(c)

func _clip_polygon_x(input:Array,bound:float,keep_lower:bool,axis:int=0) -> Array:
	var result:Array=[]
	if input.is_empty():return result
	var previous:Dictionary=input.back()
	var prev_inside:bool=float((previous["p"] as Vector3)[axis])<=bound if keep_lower else float((previous["p"] as Vector3)[axis])>=bound
	for current in input:
		var current_x:float=float((current["p"] as Vector3)[axis])
		var inside:bool=current_x<=bound if keep_lower else current_x>=bound
		if inside!=prev_inside:
			var prev_x:float=float((previous["p"] as Vector3)[axis])
			var factor:float=clampf((bound-prev_x)/(current_x-prev_x),0.0,1.0)
			result.append({"p":(previous["p"] as Vector3).lerp(current["p"] as Vector3,factor),
				"n":((previous["n"] as Vector3).lerp(current["n"] as Vector3,factor)).normalized(),
				"uv":(previous["uv"] as Vector2).lerp(current["uv"] as Vector2,factor)})
		if inside:result.append(current)
		previous=current
		prev_inside=inside
	return result

func _trim_mesh(input_mesh:Mesh, span_cm:float, cache_key:String, axis:int=0) -> Mesh:
	if clipped_cache.has(cache_key):return clipped_cache[cache_key] as Mesh
	var radius:float=span_cm*0.005
	var mesh:=ArrayMesh.new()
	for surface_index in range(input_mesh.get_surface_count()):
		var arrays:Array=input_mesh.surface_get_arrays(surface_index)
		var positions:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL]!=null else PackedVector3Array()
		var uvs:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		var total:int=indices.size() if not indices.is_empty() else positions.size()
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(input_mesh.surface_get_material(surface_index))
		var emitted:int=0
		for offset in range(0,total-2,3):
			var tri:Array=[]
			for j in range(3):
				var vi:int=indices[offset+j] if not indices.is_empty() else offset+j
				tri.append({"p":positions[vi],"n":normals[vi] if normals.size()==positions.size() else Vector3.UP,
					"uv":uvs[vi] if uvs.size()==positions.size() else Vector2.ZERO})
			tri=_clip_polygon_x(tri,radius,true,axis)
			tri=_clip_polygon_x(tri,-radius,false,axis)
			if tri.size()<3:continue
			for j in range(1,tri.size()-1):
				for v in [tri[0],tri[j],tri[j+1]]:
					st.set_normal(v["n"])
					st.set_uv(v["uv"])
					st.add_vertex(v["p"])
				emitted+=1
		if emitted>0:
			st.generate_tangents()
			st.commit(mesh)
	clipped_cache[cache_key]=mesh
	return mesh

func _trim_tree(node:Node,span_cm:float,key:String,axis:int=0) -> void:
	if node is MeshInstance3D:
		var mesh:Mesh=(node as MeshInstance3D).mesh
		if mesh!=null and not (node as MeshInstance3D).name.contains("R46_VisualFeltBed"):
			(node as MeshInstance3D).mesh=_trim_mesh(mesh,span_cm,key+"/"+str(node.name),axis)
	for child in node.get_children():_trim_tree(child,span_cm,key,axis)

func _add_colliders(root:Node, phys_root:Node3D,key:String) -> int:
	var made:int=0
	if root is MeshInstance3D:
		var mesh:Mesh=(root as MeshInstance3D).mesh
		if mesh!=null and mesh.get_faces().size()>0:
			var collider:=CollisionShape3D.new()
			collider.name="R48_ActualVisibleProfile_ConcaveContact"
			var shape:ConcavePolygonShape3D=collider_shapes.get(key+"/"+str(root.name)) as ConcavePolygonShape3D
			if shape==null:
				shape=mesh.create_trimesh_shape()
				shape.backface_collision=true
				collider_shapes[key+"/"+str(root.name)]=shape
			collider.shape=shape
			phys_root.add_child(collider)
			collider.transform=(root as Node3D).transform
			made+=1
	for child in root.get_children():
		if child is Node3D:
			# Imported source scenes can contain additional transforms. Usually
			# identity here; preserve them in each collider's rigid transform.
			made+=_add_colliders(child,phys_root,key)
	return made

func _instantiate_part(host:Node,root:Node3D,visual_path:String,physics_path:String,
		xy_offset_cm:Vector2, yaw_deg:float,trim_cm:float=0.0,source_long_cm:float=SOURCE_LONG_CM,trim_axis:int=0) -> bool:
	var visual_scene:PackedScene=_get_visual(host,visual_path)
	var physics_scene:PackedScene=_get_collision(host,physics_path)
	if visual_scene==null or physics_scene==null:
		push_error("R42B: original source geometry/physics NOT IMPORTED: "+visual_path+" / "+physics_path+". Complete Godot editor import.")
		return false
	var frame:=Node3D.new()
	frame.name="R48_Source_Carving_NotProcedural"
	frame.position=Vector3(xy_offset_cm.x*CM,0.0,-xy_offset_cm.y*CM)
	frame.rotation.y=deg_to_rad(yaw_deg)
	root.add_child(frame)
	var axis:=Node3D.new()
	axis.name="OriginalSourceZUp"
	axis.rotation.x=-PI/2.0
	frame.add_child(axis)
	if not prepared_cache.has(visual_path):
		var source_model:Node=visual_scene.instantiate()
		_flat_source_bed_hidden(source_model)
		# Apply the existing ORIGINAL fitted-table PBR and pocket-mouth fixes
		# exactly once per source file, not for each placed module.
		var authored_name:String=visual_path.get_file().trim_prefix("SM_").trim_suffix(".gltf")
		host._install_r11_source_materials(source_model,true,authored_name)
		prepared_cache[visual_path]=source_model
	var mesh_tree:Node=(prepared_cache[visual_path] as Node).duplicate()
	axis.add_child(mesh_tree)
	if trim_cm>0.0 and trim_cm<source_long_cm-0.01:
		_trim_tree(mesh_tree,trim_cm,visual_path+"_"+str(snappedf(trim_cm,0.01)),trim_axis)
	var collision_src:Node3D=physics_scene.instantiate() as Node3D
	if trim_cm>0.0 and trim_cm<source_long_cm-0.01:
		_trim_tree(collision_src,trim_cm,physics_path+"_"+str(snappedf(trim_cm,0.01)),trim_axis)
	var body:=StaticBody3D.new()
	body.name="AUTHENTIC_R48_PocketCushionWood_Collision"
	body.collision_layer=1
	body.collision_mask=0
	var friction:=PhysicsMaterial.new()
	friction.friction=0.20
	friction.rough=true
	friction.bounce=0.11
	friction.absorbent=true
	body.physics_material_override=friction
	axis.add_child(body)
	var count:int=_add_colliders(collision_src,body,physics_path+"/"+str(snappedf(trim_cm,0.01)))
	collision_src.free()
	if count==0:
		push_error("R42B: no valid physical source triangles: "+physics_path)
		return false
	return true

func _span(host:Node,anchor:Node3D,center:Vector2,heading:float,length_cm:float,phys:String="S01") -> bool:
	# Repeating trimmed original sections never scales the source mesh or PBR grain.
	var n:int=maxi(1,ceili(length_cm/SOURCE_LONG_CM))
	var each:float=length_cm/float(n)
	for k in range(n):
		var along:float=(float(k)+0.5)*each-length_cm*0.5
		var point:Vector2=center+Vector2(along,0).rotated(deg_to_rad(heading))
		if not _instantiate_part(host,anchor,ORIGINAL_RAIL,SOURCE_PHYS%phys,point,heading,each):return false
	return true

# Managed perimeter end walls: id ends in west/east (optionally _a/_b for an exit
# gap) and the wall faces -X (yaw 90) or +X (yaw 270).
func _end_wall_side(record:Dictionary) -> String:
	var id:String=str(record.get("id",""))
	var yaw:float=posmod(roundi(float(record.get("yaw_deg",0.0))),360)
	var ok:bool=false
	for tail in ["west","east","west_a","west_b","east_a","east_b"]:
		if id.ends_with(tail):ok=true
	if not ok:return ""
	if absf(float(record.get("yaw_deg",0.0))-90.0)<0.01 or yaw==90:return "West"
	if absf(float(record.get("yaw_deg",0.0))-270.0)<0.01 or yaw==270:return "East"
	return ""

func _span_end(host:Node,anchor:Node3D,side:String,record_yaw:float,length_cm:float) -> bool:
	# Original end rails keep their own native orientation (as in the original
	# table), so counter-rotate the part against the wall's record yaw.
	var n:int=maxi(1,ceili(length_cm/END_RAIL_LONG_CM-0.0001))
	var each:float=length_cm/float(n)
	var phys:String=END_RAIL_PHYS%side
	var visual:String=END_RAIL_VISUAL%side
	for k in range(n):
		var along:float=(float(k)+0.5)*each-length_cm*0.5
		if not _instantiate_part(host,anchor,visual,phys,Vector2(along,0.0),-record_yaw,each,END_RAIL_LONG_CM,1):return false
	return true

func build(host:Node,record:Dictionary,anchor:Node3D) -> bool:
	var id:String=str(record.get("asset_id",""))
	match id:
		"S01":
			var length_cm:float=maxf(16.0,float(record.get("size_cm",{}).get("length",100.0)))
			var end_side:String=_end_wall_side(record)
			if end_side!="":
				return _span_end(host,anchor,end_side,float(record.get("yaw_deg",0.0)),length_cm)
			# S01's standard outer rail faces +Y; the R48 south source faces -Y.
			return _span(host,anchor,Vector2.ZERO,180.0,length_cm)
		"P02":
			# Actual 48cm source receiver. Adjacent S01 rail sockets now
			# meet its +/-24cm cuts; no applied transition impostors.
			return _instantiate_part(host,anchor,ORIGINAL_SIDE,SOURCE_PHYS%"P02",Vector2.ZERO,180.0)
		"P01","iP01":
			# The original table has FOUR separately sculpted corner mouths.
			# A P01 at a cardinal managed position uses its corresponding R48
			# physical and visual quadrant, inverse-rotated into module space.
			var yaw:float=float(record.get("yaw_deg",0.0))
			var cardinal:int=posmod(roundi(yaw/90.0),4)
			if absf(wrapf(yaw-float(cardinal)*90.0,-180.0,180.0))>=0.01:cardinal=0
			var suffix:String=["SW","SE","NE","NW"][cardinal]
			var variant:String={"SW":"South_WestEnd","SE":"South_EastEnd","NE":"North_EastEnd","NW":"North_WestEnd"}[suffix]
			var visual:String="res://Assets/R48/Models/SM_PB48_"+variant+"_CornerPocket.gltf"
			var phys:String=SOURCE_PHYS%"P01" if suffix=="SW" else "res://Assets/R42B/Physics/R42B_P01_"+suffix+"_OriginalBakedRailCollider.glb"
			return _instantiate_part(host,anchor,visual,phys,Vector2.ZERO,-float(cardinal)*90.0)
		"iC01","oC01":
			# Authentic R49 source-derived smoothly sculpted rounded corners,
			# never the R41S synthetic box quadrant.
			return _instantiate_part(host,anchor,str(SOURCE_MODELS[id]),SOURCE_PHYS%id,Vector2.ZERO,0.0)
	return false

func cleanup() -> void:
	for source in prepared_cache.values():
		if source is Node and is_instance_valid(source):
			(source as Node).free()
	prepared_cache.clear()
	clipped_cache.clear()
	collider_shapes.clear()
