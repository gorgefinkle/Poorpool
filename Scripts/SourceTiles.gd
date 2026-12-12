extends Node3D
## R06 source-faithful instancing plus constrained editable warp deformations.
## Original R48/R49 meshes remain unchanged. Prototype ends are fixed exactly in world space.
const CM := 0.01
const ProceduralTileScript = preload("res://Scripts/ProceduralTile.gd")
const ParametricRampScript = preload("res://Scripts/ParametricRamp.gd")
const StandardTable = preload("res://Scripts/R48TableAssembly.gd")
const ModularKit = preload("res://Scripts/ModularBilliardsKit.gd")
const R42BQuality = preload("res://Scripts/R42BOriginalModules.gd")
var catalog: Dictionary = {}
var nodes_by_id: Dictionary = {}
var mesh_cache: Dictionary = {}
var collision_cache: Dictionary = {}
var candidate_material_cache: Dictionary = {}
var r11_body_mesh_cache: Dictionary = {}
var r11_source_material_cache: Dictionary = {}
var r13_crown_smoothing_cache: Dictionary = {}
var r20_pocket_cushion_top_cache: Dictionary = {}
var r42b_original_builder: RefCounted = R42BQuality.new()
var standard_bake_active := false
var standard_bake_node: Node3D
var active_records: Array = []

func _exit_tree() -> void:
	if r42b_original_builder!=null:
		r42b_original_builder.cleanup()

func configure(new_catalog: Dictionary) -> void:
	catalog = new_catalog

func resource_path(info: Dictionary, key: String) -> String:
	var path: String = str(info.get(key, ""))
	if path.begins_with("../DesignReview/"):
		return "res://DesignReview/" + path.trim_prefix("../DesignReview/")
	return "res://Assets/" + path

static func to_world(x_cm: float, y_cm: float, z_cm: float) -> Vector3:
	# R48/R49 glTF vertex coordinates have source Z-up; native Godot is Y-up.
	return Vector3(x_cm * CM, z_cm * CM, -y_cm * CM)

static func rotate_xy(p: Vector2, angle_degrees: float) -> Vector2:
	return p.rotated(deg_to_rad(angle_degrees))

static func world_xy(record: Dictionary, local_xy_cm: Array) -> Vector2:
	return Vector2(float(record.get("x_cm", 0.0)), float(record.get("y_cm", 0.0))) + rotate_xy(Vector2(float(local_xy_cm[0]), float(local_xy_cm[1])), float(record.get("yaw_deg", 0.0)))

func record_sockets(record: Dictionary) -> Dictionary:
	var id: String = str(record.get("asset_id", ""))
	var entry: Dictionary = catalog.get(id, {})
	var sockets: Dictionary = entry.get("sockets", {}).duplicate(true)
	if id in ["R01","B01"]:
		var sz:Dictionary=record.get("size_cm",{})
		var length:float=maxf(30.0,float(sz.get("length",140.0)))
		var width:float=float(sz.get("width",65.0))
		var profile:String="POOL_DECK_%d" % roundi(width)
		sockets["in"]["xy_cm"]=[-length*0.5,0]
		sockets["out"]["xy_cm"]=[length*0.5,0]
		sockets["in"]["profile"]=profile
		sockets["out"]["profile"]=profile
		sockets["out"]["z_cm"]=float(record.get("rise_cm",60.0)) if id=="R01" else 0.0
	if id == "S01":
		var length: float = maxf(ModularKit.MIN_WALL_LENGTH_CM,float(record.get("size_cm",{}).get("length",100.0)))
		sockets["in"]["xy_cm"] = [-length*0.5,0]
		sockets["out"]["xy_cm"] = [length*0.5,0]
	if id in ["PGF_Track210","PGP_06_ForkT"]:
		var branch_active: bool = bool(record.get("branch",{}).get("enabled",id=="PGP_06_ForkT"))
		if branch_active:
			sockets["branch"] = {"xy_cm":[105,170],"z_cm":0,"tangent_deg":90,"profile":"PG_RAIL_104"}
		else:
			sockets.erase("branch")
	if id == "PGP_03_RiseRamp" and bool(record.get("ramp",{}).get("enabled",false)):
		sockets["out"] = ParametricRampScript.exit_socket(record)
	return sockets

func socket_in_world(record: Dictionary, socket_name: String) -> Dictionary:
	var sockets: Dictionary = record_sockets(record)
	var socket: Dictionary = sockets.get(socket_name, {})
	if socket.is_empty():
		return {}
	return {"xy_cm": world_xy(record, socket["xy_cm"]), "z_cm": float(record.get("z_cm", 0.0)) + float(socket.get("z_cm", 0.0)), "yaw_deg": wrapf(float(record.get("yaw_deg", 0.0)) + float(socket["tangent_deg"]), -180.0, 180.0), "profile": str(socket["profile"]), "pitch_deg":float(socket.get("pitch_deg",0.0))}

func attach_transform(from_record: Dictionary, new_asset_id: String, from_name: String = "out", to_name: String = "in") -> Dictionary:
	var from_asset: Dictionary = catalog.get(str(from_record.get("asset_id", "")), {})
	var new_asset: Dictionary = catalog.get(new_asset_id, {})
	var out_socket: Dictionary = record_sockets(from_record).get(from_name, {})
	var in_socket: Dictionary = new_asset.get("sockets", {}).get(to_name, {})
	if out_socket.is_empty() or in_socket.is_empty():
		return {"error": "These pieces have no registered out-to-in socket pair."}
	if str(out_socket["profile"]) != str(in_socket["profile"]):
		return {"error": "Unverified cross-section: %s to %s" % [out_socket["profile"], in_socket["profile"]]}
	var base_socket: Dictionary = socket_in_world(from_record, from_name)
	if absf(float(base_socket.get("pitch_deg",0.0))) > 0.05 or absf(float(in_socket.get("pitch_deg",0.0))) > 0.05:
		return {"error":"This ramp outlet is pitched; complete a full loop or flatten the outlet before attaching a flat profile."}
	# Catalog tangents describe the forward track direction, NOT the outward
	# connector normal.  An entrance faces backward; outlets/branches face forward.
	# Matching out->out or in->in therefore requires a 180-degree reversal.
	var from_outward_deg: float = float(base_socket["yaw_deg"]) + (180.0 if from_name == "in" else 0.0)
	var to_outward_local_deg: float = float(in_socket["tangent_deg"]) + (180.0 if to_name == "in" else 0.0)
	var yaw: float = wrapf(from_outward_deg + 180.0 - to_outward_local_deg, -180.0, 180.0)
	var position: Vector2 = base_socket["xy_cm"] - rotate_xy(Vector2(float(in_socket["xy_cm"][0]), float(in_socket["xy_cm"][1])), yaw)
	return {"x_cm": position.x, "y_cm": position.y, "z_cm": float(base_socket.get("z_cm",0.0)) - float(in_socket.get("z_cm",0.0)), "yaw_deg": wrapf(yaw, -180.0, 180.0)}

func build_layout(pieces: Array) -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	nodes_by_id.clear()
	active_records = pieces.duplicate(true)
	standard_bake_active = StandardTable.is_standard(pieces)
	standard_bake_node = null
	for record in pieces:
		add_piece(record)
	if standard_bake_active:
		standard_bake_node = StandardTable.add_baked_physics(self, pieces)
		if standard_bake_node == null:
			standard_bake_active = false
			push_error("Standard table collision bake failed. Play test must be blocked.")
		else:
			# Certified whole-table collision meshes are invisible but some of
			# their imported legacy materials request missing tangent streams.
			_r36_make_collision_proxy_tangent_free(standard_bake_node)
			# R41R: the contour-fitted inlay is now built directly from the
			# ORIGINAL rail-top triangles in every section, not a six-run
			# rectangular plate hovering over the walnut. Formed and editable
			# use this identical, per-source-geometry path.

func add_piece(record: Dictionary) -> void:
	var asset_id: String = str(record.get("asset_id", ""))
	var info: Dictionary = catalog.get(asset_id, {})
	if info.is_empty():
		push_warning("Poolgot: unknown source tile: " + asset_id)
		return
	if asset_id == "PGF_R48_FormedTable":
		_add_formed_table_visuals(record)
		return
	var anchor := Node3D.new()
	anchor.name = "Tile_" + str(record.get("id", "unnamed")).validate_node_name()
	anchor.set_meta("piece_id", str(record["id"]))
	add_child(anchor)
	anchor.position = to_world(float(record.get("x_cm", 0.0)), float(record.get("y_cm", 0.0)), float(record.get("z_cm", 0.0)))
	anchor.rotation.y = deg_to_rad(float(record.get("yaw_deg", 0.0)))
	if ModularKit.is_module(asset_id) and asset_id in ["S01","P01","P02","iP01","iC01","oC01"]:
		# R42B: source-derived actual R48 carvings and physical rail/pocket cuts.
		# Never substitute the earlier procedural box rails/cylindrical wells.
		if not r42b_original_builder.build(self,record,anchor):
			push_error("R42B source-backed perimeter failed: "+asset_id+"; load the original imported models")
		nodes_by_id[str(record["id"])]=anchor
		return
	if ModularKit.is_module(asset_id):
		# Unlike the historical source cuts, the new modules are authored in
		# Godot world axes. Their visuals and colliders are generated together.
		var mats: Dictionary = {"felt":_modular_felt_material(),
			"walnut":_r35_world_material("wood"), "metal":_modular_connector_metal_material() if asset_id in ["R01","B01"] else _r35_world_material("metal"),
			"rubber":_modular_connector_cushion_material() if asset_id in ["R01","B01"] else _candidate_material("rubber"),
			"well":_r35_world_material("metal")}
		var floor_cuts: Array = []
		if asset_id == "F01":
			for pocket_rec in active_records:
				var pinfo: Dictionary = catalog.get(str(pocket_rec.get("asset_id","")),{})
				if not bool(pinfo.get("pocket",false)) or not ModularKit.is_module(str(pocket_rec.get("asset_id",""))):
					continue
				if absf(float(pocket_rec.get("z_cm",0))-float(record.get("z_cm",0)))>0.05:
					continue
				var center_xy: Vector2 = world_xy(pocket_rec,ModularKit.pocket_center_local_cm(pocket_rec))
				var local_xy: Vector2 = (center_xy-Vector2(float(record.get("x_cm",0)),float(record.get("y_cm",0)))).rotated(-deg_to_rad(float(record.get("yaw_deg",0))))
				# Original cup lip is wider and offset from R41S cylinder.
				# Preserve source aperture instead of filling it with F01 felt.
				floor_cuts.append({"xy":local_xy,"radius_cm":7.8})
		var built: Node3D = ModularKit.create(record,mats,floor_cuts)
		anchor.add_child(built)
		_modular_tag_collision(built,str(record["id"]))
		nodes_by_id[str(record["id"])] = anchor
		return
	# These sourced meshes contain real Z-up vertex coordinates despite the glTF interchange convention.
	var native_axis := Node3D.new()
	native_axis.name = "SourceZUpToGodotYUp"
	native_axis.rotation.x = -PI / 2.0
	anchor.add_child(native_axis)
	var dynamic_ramp: bool = asset_id == "PGP_03_RiseRamp" and bool(record.get("ramp",{}).get("enabled",false))
	var dynamic_open: bool = bool(record.get("opening", {}).get("enabled", false)) and asset_id != "PGP_01_OpenDeck"
	var dynamic_pocket: bool = bool(record.get("procedural_pocket", {}).get("enabled", false))
	var dynamic_branch: bool = asset_id == "PGF_Track210" or (asset_id == "PGP_06_ForkT" and not bool(record.get("branch",{}).get("enabled",true)))
	if dynamic_ramp:
		var ramp_materials: Dictionary = {}
		for role in ["walnut","felt","rubber","brass"]:
			ramp_materials[role] = _candidate_material(role)
		var generator = ParametricRampScript.new()
		var output: Dictionary = generator.build(record,ramp_materials)
		if not output.is_empty():
			native_axis.add_child(output["visual"])
			var phys: Node3D = output["collision"]
			native_axis.add_child(phys)
			_install_collision(phys,str(record["id"]))
			phys.visible = false
	elif (asset_id.begins_with("PGP_") or asset_id == "PGF_Track210") and (dynamic_open or dynamic_pocket or dynamic_branch):
		var roles: Dictionary = {}
		for role in ["walnut","felt","brass","rubber","well"]:
			roles[role] = _candidate_material("rubber" if role == "well" else role)
		var generator = ProceduralTileScript.new()
		var result: Dictionary = generator.build(info,record,roles)
		var visual: Node3D = result["visual"]
		native_axis.add_child(visual)
		var phys: Node3D = result["collision"]
		native_axis.add_child(phys)
		_install_collision(phys,str(record["id"]))
		phys.visible = false
	else:
		var visual_path: String = resource_path(info,"visual_path")
		var visual_scene: PackedScene = _cached_scene(visual_path, false)
		if visual_scene != null:
			var visual: Node = visual_scene.instantiate()
			visual.name = "ActualMesh_" + asset_id
			native_axis.add_child(visual)
			_apply_warp_tree(visual, record, info)
			if asset_id.begins_with("PB48_") or asset_id.begins_with("PB49_"):
				# R41Q: both source families share the R35 wood/felt/metal path.
				# The old R49 partial-metal quadrant used hard-coded XY thresholds
				# and left the arc's center walnut. Its metal strip is now authored
				# by the identical 23 mm R48 profile below, not an atlas island.
				_install_r11_source_materials(visual, true, asset_id)
			if asset_id.begins_with("PGP_") or asset_id == "PGF_Track210":
				# Prototype material override is independent of geometry approval.
				# Approved R03 T must retain its source-faithful R05 PBR finish.
				_install_candidate_materials(visual)
		# In a certified complete R48 table, *all* per-tile physics is replaced
		# by the same single-table collision bake used by the formed reference.
		# No interior butt-end colliders or per-tile felt seams survive.
		var source_is_fused: bool = standard_bake_active and asset_id.begins_with("PB48_")
		var collision_path: String = resource_path(info,"collision_path")
		var collision_scene: PackedScene = _cached_scene(collision_path, true)
		if collision_scene != null:
			var collision_source: Node3D = collision_scene.instantiate()
			collision_source.name = "EditorSelectionOnly_NoBallCollision" if source_is_fused else "SourceHolePreservingCollision"
			native_axis.add_child(collision_source)
			if not source_is_fused:
				_apply_warp_tree(collision_source, record, info)
			# R36: imported collision proxy meshes often have no tangent streams.
			# Assign a tangent-free visual material before hiding them; preserve
			# every original mesh, collision shape and picking behavior unchanged.
			_r36_make_collision_proxy_tangent_free(collision_source)
			# Layer 4 is ONLY for mouse picking. Gameplay physics masks layer 1,
			# so it cannot encounter 15 overlapping per-tile felt selection proxies.
			_install_collision(collision_source, str(record["id"]), 4 if source_is_fused else 1)
			collision_source.visible = false
	# R41R: no independent R14/R37B/R41Q metal overlays. The band is
	# part of the authored rail-top surface, with no gap, square plate ends,
	# z-fighting or collision impostor.
	nodes_by_id[str(record["id"])] = anchor


# R07: source mesh warps on longitudinal AND curved/branched pieces.
# Curved uses its true centerline frame. T warps are pinned to ALL THREE socket planes.
# Topology-changing openings and pockets use ProceduralTile for both mesh and physics.
func _add_formed_table_visuals(record: Dictionary) -> void:
	# One player-placeable formed model. Exactly the same 15 original visual
	# source meshes, plus the SAME whole-table collision used by editable cuts.
	var outer := Node3D.new()
	outer.name = "PlacedFormedR48Table_" + str(record["id"])
	outer.set_meta("piece_id",str(record["id"]))
	outer.position = to_world(float(record.get("x_cm",0)),float(record.get("y_cm",0)),float(record.get("z_cm",0)))
	outer.rotation.y = deg_to_rad(float(record.get("yaw_deg",0)))
	add_child(outer)
	for src in StandardTable.source_parts():
		var original_id: String = str(src["asset_id"])
		var info: Dictionary = catalog.get(original_id,{})
		var sub_anchor := Node3D.new()
		sub_anchor.name = "OriginalCut_" + original_id
		sub_anchor.position = to_world(float(src["x_cm"]),float(src["y_cm"]),float(src.get("z_cm",0)))
		outer.add_child(sub_anchor)
		var native_axis := Node3D.new()
		native_axis.rotation.x = -PI / 2.0
		sub_anchor.add_child(native_axis)
		var model: PackedScene = _cached_scene(resource_path(info,"visual_path"),false)
		if model != null:
			var original_visual: Node = model.instantiate()
			native_axis.add_child(original_visual)
			_install_r11_source_materials(original_visual,true,original_id)
		var picker_scene: PackedScene = _cached_scene(resource_path(info,"collision_path"),true)
		if picker_scene != null:
			var picker: Node3D = picker_scene.instantiate()
			picker.name = "EditorPickingOnly_NotPhysicalTable"
			native_axis.add_child(picker)
			_r36_make_collision_proxy_tangent_free(picker)
			_install_collision(picker,str(record["id"]),4)
			picker.visible = false
	nodes_by_id[str(record["id"])] = outer

func can_warp(asset_id: String) -> bool:
	return (asset_id.begins_with("PGP_") or asset_id == "PGF_Track210") and catalog.has(asset_id)

static func _warp_point(point: Vector3, length_m: float, params: Dictionary) -> Vector3:
	if length_m <= 0.0:
		return point
	var u: float = clampf(point.x / length_m, 0.0, 1.0)
	if u < 0.000001 or u > 0.999999:
		return point  # preserve the exact planar cut ring and profile
	var envelope: float = pow(sin(PI * u), 2.0)
	var w: float = point.y / 0.52
	var flare_m: float = float(params.get("flare_cm", 0.0)) * 0.01
	var bend_m: float = float(params.get("bend_cm", 0.0)) * 0.01
	var camber_m: float = float(params.get("camber_cm", 0.0)) * 0.01
	var heave_m: float = float(params.get("heave_cm", 0.0)) * 0.01
	return Vector3(point.x, point.y + bend_m * envelope + point.y * (flare_m / 1.04) * envelope,
		point.z + heave_m * envelope + camber_m * w * envelope)

func _apply_warp_tree(node: Node, record: Dictionary, info: Dictionary) -> void:
	var asset: String = str(record.get("asset_id", ""))
	var params: Dictionary = record.get("warp", {})
	if not can_warp(asset) or params.is_empty():
		return
	var magnitude: float = absf(float(params.get("flare_cm", 0.0))) + absf(float(params.get("bend_cm", 0.0))) + absf(float(params.get("camber_cm", 0.0))) + absf(float(params.get("heave_cm", 0.0)))
	if magnitude < 0.00001:
		return
	var sockets: Dictionary = info.get("sockets", {})
	var out_socket: Dictionary = sockets.get("out", {})
	var length_m: float = float(out_socket.get("xy_cm", [0, 0])[0]) * 0.01
	if node is MeshInstance3D:
		var instance: MeshInstance3D = node
		if instance.mesh != null:
			instance.mesh = _warped_mesh(instance.mesh, length_m, params, info)
	for child in node.get_children():
		_apply_warp_tree(child, record, info)

func _warped_mesh(source: Mesh, length_m: float, params: Dictionary, info: Dictionary) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surf in range(source.get_surface_count()):
		if source.surface_get_primitive_type(surf) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays: Array = source.surface_get_arrays(surf)
		var old_positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var positions := PackedVector3Array()
		for pt in old_positions:
			var warp_params: Dictionary = params.duplicate(true)
			warp_params["_branch_enabled"] = bool(info.get("id","")=="PGP_06_ForkT")
			positions.append(ProceduralTileScript.deform_source_point(pt, info, warp_params))
		var nrm := PackedVector3Array()
		nrm.resize(positions.size())
		var count: int = indices.size() if indices.size() > 0 else positions.size()
		for triangle in range(0, count - 2, 3):
			var a: int = indices[triangle] if indices.size() > 0 else triangle
			var b: int = indices[triangle + 1] if indices.size() > 0 else triangle + 1
			var c: int = indices[triangle + 2] if indices.size() > 0 else triangle + 2
			var normal: Vector3 = (positions[b] - positions[a]).cross(positions[c] - positions[a])
			if normal.length_squared() > 1e-15:
				nrm[a] += normal
				nrm[b] += normal
				nrm[c] += normal
		for i in range(nrm.size()):
			nrm[i] = nrm[i].normalized() if nrm[i].length_squared() > 1e-15 else Vector3.UP
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(source.surface_get_material(surf))
		for i in range(count):
			var vid: int = indices[i] if indices.size() > 0 else i
			if vid >= 0 and vid < positions.size():
				if uvs.size() == positions.size():
					tool.set_uv(uvs[vid])
				tool.set_normal(nrm[vid])
				tool.add_vertex(positions[vid])
		# Godot regenerates tangents for warped UVs, preserving source normal-map detail.
		if uvs.size() == positions.size():
			tool.generate_tangents()
		tool.commit(result)
	return result

func _modular_felt_material() -> StandardMaterial3D:
	# The scanned Fabric024 surface uses a real fixed-density UV every 12.5cm.
	# A simple material is intentional: prior shader-only passes darkened the
	# new procedural floor; the source artwork carries the woven detail.
	var key: String = "R41S_TILE_REPEAT_FELT"
	if candidate_material_cache.has(key):
		return candidate_material_cache[key] as StandardMaterial3D
	var m:=StandardMaterial3D.new()
	m.resource_name="R41S_OriginalFabric024_FixedDensity"
	m.albedo_texture=load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_Color_1024.jpg")
	# Brighten the physically shaded source photographs without flattening the
	# felt to an unshaded texture. The bar's overhead pendants are warmer and
	# darker than the neutral QA rig; no per-ball lighting or collision change.
	m.albedo_color=Color(1.72,1.72,1.62,1.0)
	m.roughness=0.90
	m.roughness_texture=load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_Roughness_1024.jpg")
	m.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.normal_enabled=true
	m.normal_texture=load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_NormalGL_1024.png")
	m.normal_scale=0.12
	m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.texture_repeat=true
	candidate_material_cache[key]=m
	return m


func _modular_connector_cushion_material() -> StandardMaterial3D:
	# R42E: Keep the original Fabric024 felt maps, but use a darker and calmer
	# compact-cushion finish so the 4.14cm bumper reads as molded green felt.
	var key: String = "R42E_VISIBLE_CONNECTOR_CUSHION"
	if candidate_material_cache.has(key):
		return candidate_material_cache[key] as StandardMaterial3D
	var m: StandardMaterial3D = _modular_felt_material().duplicate() as StandardMaterial3D
	m.resource_name = "R42E_Green_Worsted_Connector_Cushions"
	m.albedo_color = Color(1.18,1.30,1.12,1.0)
	m.normal_scale = 0.055
	m.roughness = 0.94
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	candidate_material_cache[key]=m
	return m

func _modular_tag_collision(root: Node,piece_id: String) -> void:
	if root is StaticBody3D:
		root.set_meta("piece_id",piece_id)
	for child in root.get_children():
		_modular_tag_collision(child,piece_id)

func regenerate_piece(record: Dictionary) -> void:
	var id: String = str(record.get("id", ""))
	var existing: Node3D = nodes_by_id.get(id)
	if existing != null:
		remove_child(existing)
		existing.queue_free()
		nodes_by_id.erase(id)
	add_piece(record)

# R22: Every table metal is a physically based finish assembled from parameters,
# never from the old mixed wood/felt/metal atlas or a brushed-metal image.
# No mesh or collision alterations. The source geometry supplies real shaped edges.
# Anisotropy is enabled only where we explicitly generated valid tangents.
# R35: One USER-SUPPLIED full-PBR material for every table metal surface.
# No old graphite/nickel/brass parameter-only fallback is used.
func _r35_map(name: String) -> Texture2D:
	var full := "res://Assets/Materials/R35_UserSuppliedPBR/" + name
	assert(ResourceLoader.exists(full), "Missing R35 PBR map: " + full)
	return load(full) as Texture2D

# R35: UV mapping for real height/parallax. Godot StandardMaterial3D cannot
# combine heightmap with triplanar; construct visual-only tangent UVs instead.
# No vertices are moved and no physics mesh is touched.
static func _r35_project_uv_arrays(arrays: Array, scale: float, world_from_local: Transform3D = Transform3D.IDENTITY) -> Array:
	var a: Array = arrays.duplicate(true)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv := PackedVector2Array()
	uv.resize(verts.size())
	for i in range(verts.size()):
		var pt: Vector3 = world_from_local * verts[i]
		var n: Vector3 = ns[i].abs() if ns.size() == verts.size() else Vector3.UP
		var u: Vector2
		if n.y >= n.x and n.y >= n.z:
			u = Vector2(pt.x,-pt.z)
		elif n.x > n.z:
			u = Vector2(pt.z,pt.y)
		else:
			u = Vector2(pt.x,pt.y)
		uv[i] = u * scale
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TANGENT] = null
	return a

static func _r35_project_visual_mesh(original: Mesh, world_from_local: Transform3D, scale: float) -> ArrayMesh:
	var result := ArrayMesh.new()
	for sid in range(original.get_surface_count()):
		var a: Array = _r35_project_uv_arrays(original.surface_get_arrays(sid),scale,world_from_local)
		var temporary := ArrayMesh.new()
		temporary.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		var st := SurfaceTool.new()
		st.create_from(temporary,0)
		st.generate_tangents()
		st.commit(result)
		result.surface_set_material(result.get_surface_count()-1,original.surface_get_material(sid))
	return result

func _r35_world_material(kind: String) -> ShaderMaterial:
	var key := "R35_WORLD_" + kind
	if r11_source_material_cache.has(key):
		return r11_source_material_cache[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.resource_name = "R35_FULL_PBR_" + kind
	m.shader = load("res://Assets/Materials/R35_UserSuppliedPBR/R35_TriplanarDepth.gdshader")
	var empty_ao := _r35_map("Wood060_AmbientOcclusion_2048.jpg")
	var white_metal := _r35_map("Metal046A_Metalness_4096.jpg")
	if kind == "metal":
		m.set_shader_parameter("albedo_tex", _r35_map("Metal046A_Color_4096.jpg"))
		m.set_shader_parameter("normal_tex", _r35_map("Metal046A_NormalGL_4096.jpg"))
		m.set_shader_parameter("roughness_tex", _r35_map("Metal046A_CalibratedRoughness_4096.jpg"))
		m.set_shader_parameter("height_tex", _r35_map("Metal046A_Displacement_2048.jpg"))
		m.set_shader_parameter("metalness_tex", white_metal)
		m.set_shader_parameter("ao_tex",empty_ao)
		m.set_shader_parameter("metallic_factor",1.0)
		m.set_shader_parameter("normal_strength",0.11)
		m.set_shader_parameter("uv_tiling",2.2)
		m.set_shader_parameter("parallax_depth",0.0018)
		m.set_shader_parameter("tint",Color(0.8,0.82,0.84,1.0))
	elif kind == "wood":
		m.set_shader_parameter("albedo_tex", _r35_map("Wood060_Color_4096.jpg"))
		m.set_shader_parameter("normal_tex", _r35_map("Wood060_NormalGL_4096.jpg"))
		m.set_shader_parameter("roughness_tex", _r35_map("Wood060_AgedRoughness_4096.jpg"))
		m.set_shader_parameter("height_tex", _r35_map("Wood060_Displacement_2048.jpg"))
		m.set_shader_parameter("metalness_tex", white_metal)
		m.set_shader_parameter("ao_tex", _r35_map("Wood060_AmbientOcclusion_2048.jpg"))
		m.set_shader_parameter("use_ao",true)
		m.set_shader_parameter("ao_strength",0.16)
		m.set_shader_parameter("normal_strength",0.13)
		m.set_shader_parameter("uv_tiling",1.1)
		m.set_shader_parameter("blend_sharpness",2.0)
		m.set_shader_parameter("parallax_depth",0.0016)
		m.set_shader_parameter("tint",Color(0.61,0.56,0.49,1.0))
	else:
		m.set_shader_parameter("albedo_tex", load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_Color_1024.jpg"))
		m.set_shader_parameter("normal_tex", load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_NormalGL_1024.png"))
		m.set_shader_parameter("roughness_tex", load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_Roughness_1024.jpg"))
		m.set_shader_parameter("height_tex", load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_Height_1024.png"))
		m.set_shader_parameter("metalness_tex", white_metal)
		m.set_shader_parameter("ao_tex",empty_ao)
		m.set_shader_parameter("normal_strength",0.065)
		m.set_shader_parameter("uv_tiling",8.0)
		m.set_shader_parameter("blend_sharpness",2.0)
		m.set_shader_parameter("parallax_depth",0.00008)
		m.set_shader_parameter("tint",Color(0.49,0.63,0.49,1.0))
	r11_source_material_cache[key]=m
	return m

func _modular_connector_metal_material() -> StandardMaterial3D:
	if r11_source_material_cache.has("r42e_connector_graphite"):
		return r11_source_material_cache["r42e_connector_graphite"] as StandardMaterial3D
	# A narrow graphite inlay should read as machined metal, not as a noisy
	# parallax sample. The source table textures remain on the full-size rails;
	# this compact connector trim uses a clean PBR metal surface.
	var m:=StandardMaterial3D.new()
	m.resource_name="Poolgot_R42E_Connector_Graphite_Inlay"
	m.albedo_color=Color(0.105,0.12,0.15,1.0)
	m.metallic=0.88
	m.roughness=0.36
	m.clearcoat=0.18
	m.clearcoat_roughness=0.28
	r11_source_material_cache["r42e_connector_graphite"]=m
	return m

func _r35_metal() -> ShaderMaterial:
	return _r35_world_material("metal")

func _r22_satin_metal(_finish_name: String, _tint: Color, _roughness_value: float, _anisotropy_value: float = 0.0, _vertex_shading: bool = false) -> ShaderMaterial:
	return _r35_metal()

# R23: All three PBR maps must be present before activating the walnut UV,
# shading and normal-map configuration. A partially run installer must not
# put 0.96m UVs onto the old 0.48m fallback wood texture.
static func _r21_blackwalnut_ready() -> bool:
	# Lean build: the old R21 walnut files are removed. Visible wood is the R35
	# Wood060 PBR set; this flag only selected the 0.96 m grain period, which
	# R42E always used, so keep that period.
	return true

func _candidate_material(label: String) -> Material:
	# R35 hard replacement. Three source sets ONLY; no old wood/felt/metal fallback.
	var key := label.to_lower()
	if key.contains("walnut") or key.contains("wood"):
		key = "wood"
	elif key.contains("wool") or key.contains("felt"):
		key = "felt"
	elif key.contains("rubber"):
		key = "rubber"
	else:
		key = "metal"
	if key == "metal":
		return _r35_metal()
	if candidate_material_cache.has(key):
		return candidate_material_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.resource_name = "Poolgot_R35_" + key
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_repeat = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.albedo_color = Color.WHITE
	m.metallic = 0.0
	m.roughness = 1.0
	if key == "wood":
		m.albedo_texture = _r35_map("Wood060_Color_4096.jpg")
		m.albedo_color = Color(0.63, 0.58, 0.52)
		m.normal_enabled = true
		m.normal_texture = _r35_map("Wood060_NormalGL_4096.jpg")
		m.normal_scale = 0.24
		m.roughness_texture = _r35_map("Wood060_AgedRoughness_4096.jpg")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.ao_enabled = true
		m.ao_texture = _r35_map("Wood060_AmbientOcclusion_2048.jpg")
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.ao_light_affect = 0.15
		m.heightmap_enabled = true
		m.heightmap_texture = _r35_map("Wood060_Displacement_2048.jpg")
		m.heightmap_scale = 0.0013
		m.heightmap_deep_parallax = false
		m.clearcoat_enabled = false
		m.metallic_specular = 0.34
	elif key == "felt":
		m.albedo_texture = load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_Color_1024.jpg")
		m.albedo_color = Color(0.51, 0.65, 0.51)
		m.normal_enabled = true
		m.normal_texture = load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_NormalGL_1024.png")
		m.normal_scale = 0.11
		m.roughness_texture = load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_Roughness_1024.jpg")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.uv1_triplanar = false
		m.uv1_world_triplanar = false
		m.uv1_scale = Vector3.ONE
		m.uv1_triplanar_sharpness = 1.5
		m.heightmap_enabled = true
		m.heightmap_texture = load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_Height_1024.png")
		m.heightmap_scale = 0.0007
		m.heightmap_deep_parallax = false
		m.metallic_specular = 0.18
	elif key == "rubber":
		# Internal elastomer remains elastomer; not a metal, cloth, or wood.
		m.albedo_color = Color(0.023,0.055,0.032)
		m.roughness = 0.97
	candidate_material_cache[key] = m
	return m

# R11: Correct the R48 mixed atlas without changing a single source vertex.
# The old 'OriginalBodyAndPocketIrons' texture mixes wood, green cloth,
# white printing and fittings on one atlas. A subset of the real wooden upper
# lip sampled green/white atlas islands, causing visible cloth streaks.
# Remap just the above-bed wooden lip faces to a dedicated walnut PBR surface;
# preserve the rest of the atlas for the underbody and pocket fittings.
# R12 specifically restores the original source-metal pocket collars that R11
# wrongly flattened to a dark synthetic material. No source vertices are altered.
# All imported R48 glTFs, source R48 materials and collision meshes remain intact.
func _install_r11_source_materials(node: Node, use_r14_metal: bool = false, band_asset_id: String = "") -> void:
	if node is MeshInstance3D:
		var inst: MeshInstance3D = node as MeshInstance3D
		if inst.mesh != null:
			var mesh_name: String = inst.name
			if mesh_name.contains("SculptedSolidWalnut"):
				# Only the middle side-pocket arch had the alternating bad normals.
				# Do not smooth plain longrails, end sockets, or corner-pocket crowns.
				var center_side_pocket: bool = false
				for neighbor in inst.get_parent().get_children():
					if neighbor is MeshInstance3D and str(neighbor.name).contains("SideReceiver"):
						center_side_pocket = true
				if center_side_pocket:
					inst.mesh = _r13_smooth_walnut_pocket_arch(inst.mesh)
				# R24: update the main carved wood too, not just the narrow lip.
				inst.material_override = _r24_sculpted_walnut()
			elif mesh_name.contains("OriginalBodyAndPocketIrons"):
				var receiver_xy := Vector2(999.0, 999.0)
				for neighbor in inst.get_parent().get_children():
					if neighbor is MeshInstance3D and str(neighbor.name).contains("Receiver"):
						var aabb: AABB = neighbor.get_aabb()
						receiver_xy = Vector2(aabb.position.x + aabb.size.x * 0.5, aabb.position.y + aabb.size.y * 0.5)
						break
				var original_source_mesh: Mesh = inst.mesh
				inst.mesh = _r11_separate_lip_from_atlas(original_source_mesh, receiver_xy, use_r14_metal, band_asset_id)
			elif mesh_name.contains("SideReceiver"):
				# R26: unify the ENTIRE visible receiving cavity with the pocket's
				# approved graphite steel. Use the very SAME cached material resource
				# as the physical inner iron bore (not merely similar numeric values).
				# The original receiver is still the closed physics catch.
				var cavity_graphite := _r25_pocket_graphite_metal("InnerBore")
				inst.material_override = cavity_graphite
				# Thin visual insert covers the rear walnut sightline. It shares the
				# metal material instance, but has NO collider and does not seal the
				# ball-entry throat; original geometry is completely preserved.
				if inst.get_node_or_null("R18S3_OpaqueReceiverLiner_VisualOnly") == null:
					var liner := MeshInstance3D.new()
					liner.name = "R18S3_OpaqueReceiverLiner_VisualOnly"
					liner.mesh = _r18s3_receiver_liner(inst.mesh.get_aabb(), cavity_graphite)
					inst.add_child(liner)
					liner.owner = null
			elif mesh_name.contains("OriginalCushionsAndPlayingBed"):
				# R20: only the two original center side-pocket modules have
				# planar cushion crowns whose imported normals incorrectly
				# blend into the near-vertical pocket throat. That makes
				# wide, black triangular wedges on an otherwise flat top.
				# Duplicate crown vertices for their own upward normals;
				# leave the wall normals, all positions, all triangles and
				# all gameplay/picking collision completely unchanged.
				var side_pocket: bool = false
				for neighbor in inst.get_parent().get_children():
					if neighbor is MeshInstance3D and str(neighbor.name).contains("SideReceiver"):
						side_pocket = true
						break
				if side_pocket:
					inst.mesh = _r30_fix_pocket_felt_cap_normals(_r20_correct_pocket_cushion_top_normals(inst.mesh))
				inst.material_override = _r11_source_felt(true, side_pocket)
			elif mesh_name.contains("R46_VisualFeltBed"):
				inst.mesh = _r11_world_uv_felt_bed(inst)
				inst.material_override = _r11_source_felt(false)
	for child in node.get_children():
		_install_r11_source_materials(child,use_r14_metal,band_asset_id)

# R18S3 native visual-only aperture repair. The original R48 metal/body
# GLTF contains very long source polygons on the rear pocket wall, crossing
# the center of the side-pocket opening. The wall was visible as walnut behind
# the metal cup. Preserve the source mesh on disk and *all* physical collision;
# clip only those broad source planar visual triangles into two retained side
# jambs. The opened center reveals the actual opaque receiver and its liner.
static func _r18s3_open_wood_receiver_wall(arrays: Array, north: bool) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var tangent: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if points.is_empty() or normals.size()!=points.size() or uv.size()!=points.size():
		return arrays
	var new_points: PackedVector3Array = points.duplicate()
	var new_normals: PackedVector3Array = normals.duplicate()
	var new_uv: PackedVector2Array = uv.duplicate()
	var new_tangent: PackedFloat32Array = tangent.duplicate()
	var new_ids := PackedInt32Array()
	var plane: float = 0.0596 if north else -0.0606
	var half_opening: float = 0.0520
	for i in range(0,ids.size()-2,3):
		var a: int = ids[i]
		var b: int = ids[i+1]
		var c: int = ids[i+2]
		var v0: Vector3 = points[a]
		var v1: Vector3 = points[b]
		var v2: Vector3 = points[c]
		var on_wall: bool = absf(v0.y-plane)<0.0011 and absf(v1.y-plane)<0.0011 and absf(v2.y-plane)<0.0011
		var on_shelf: bool = absf(v0.z-0.00065)<0.0011 and absf(v1.z-0.00065)<0.0011 and absf(v2.z-0.00065)<0.0011
		var shelf_rear: bool = minf(absf(v0.y),minf(absf(v1.y),absf(v2.y))) > 0.055 and maxf(absf(v0.y),maxf(absf(v1.y),absf(v2.y))) < 0.086
		var at_mouth: bool = maxf(v0.z,maxf(v1.z,v2.z))<0.0020 and minf(v0.z,minf(v1.z,v2.z)) > -0.038
		if not (at_mouth and (on_wall or (on_shelf and shelf_rear))):
			new_ids.append_array(PackedInt32Array([a,b,c]))
			continue
		var poly: Array = [
			{"p":v0,"n":normals[a],"uv":uv[a],"t": _r18s3_read_tangent(tangent,a),"index":a},
			{"p":v1,"n":normals[b],"uv":uv[b],"t": _r18s3_read_tangent(tangent,b),"index":b},
			{"p":v2,"n":normals[c],"uv":uv[c],"t": _r18s3_read_tangent(tangent,c),"index":c}]
		for keep_left in [true,false]:
			var clipped: Array = _r18s3_clip_x(poly,-half_opening if keep_left else half_opening,keep_left)
			if clipped.size()<3:
				continue
			var corner_indices := PackedInt32Array()
			for v in clipped:
				var existing: int = int(v.get("index",-1))
				if existing>=0:
					corner_indices.append(existing)
				else:
					var next_idx: int = new_points.size()
					new_points.append(v["p"] as Vector3)
					new_normals.append(v["n"] as Vector3)
					new_uv.append(v["uv"] as Vector2)
					if not tangent.is_empty():
						var t: Vector4 = v["t"]
						new_tangent.append_array(PackedFloat32Array([t.x,t.y,t.z,t.w]))
					corner_indices.append(next_idx)
			for k in range(1,corner_indices.size()-1):
				new_ids.append_array(PackedInt32Array([corner_indices[0],corner_indices[k],corner_indices[k+1]]))
	var result: Array = arrays.duplicate(true)
	result[Mesh.ARRAY_VERTEX] = new_points
	result[Mesh.ARRAY_NORMAL] = new_normals
	result[Mesh.ARRAY_TEX_UV] = new_uv
	result[Mesh.ARRAY_TANGENT] = new_tangent if not tangent.is_empty() else null
	result[Mesh.ARRAY_INDEX] = new_ids
	return result

static func _r18s3_read_tangent(values: PackedFloat32Array, id: int) -> Vector4:
	if values.size() < 4*(id+1):
		return Vector4(1,0,0,1)
	return Vector4(values[4*id],values[4*id+1],values[4*id+2],values[4*id+3])

static func _r18s3_clip_x(poly: Array, cut: float, keep_left: bool) -> Array:
	var output: Array = []
	if poly.is_empty():
		return output
	var prev: Dictionary = poly[poly.size()-1]
	var prev_inside: bool = float((prev["p"] as Vector3).x) <= cut if keep_left else float((prev["p"] as Vector3).x) >= cut
	for curr in poly:
		var x: float = float((curr["p"] as Vector3).x)
		var inside: bool = x <= cut if keep_left else x >= cut
		if inside != prev_inside:
			var delta: float = x-float((prev["p"] as Vector3).x)
			if absf(delta)>1e-10:
				var t: float = clampf((cut-float((prev["p"] as Vector3).x))/delta,0.0,1.0)
				var p: Vector3 = (prev["p"] as Vector3).lerp(curr["p"] as Vector3,t)
				var n: Vector3 = ((prev["n"] as Vector3).lerp(curr["n"] as Vector3,t)).normalized()
				var uv: Vector2 = (prev["uv"] as Vector2).lerp(curr["uv"] as Vector2,t)
				var tangent_value: Vector4 = (prev["t"] as Vector4).lerp(curr["t"] as Vector4,t)
				output.append({"p":p,"n":n,"uv":uv,"t":tangent_value,"index":-1})
		if inside:
			output.append(curr)
		prev=curr
		prev_inside=inside
	return output

# R18S3. The source receiver is already a closed, physics-colliding bowl, but
# its opaque surface begins below the metal ring. Extend a symmetric inner
# visual liner upward at the BACK and SIDES only. It has no physical collider;
# the original six-receiver source collider remains authoritative, so this
# insert cannot create a phantom barrier across the ball's entry throat.
static func _r18s3_receiver_liner(bounds: AABB, graphite_finish: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cy: float = bounds.position.y + bounds.size.y * 0.5
	var y_direction: float = 1.0 if cy >= 0.0 else -1.0
	var rx: float = bounds.size.x * 0.5
	var ry: float = bounds.size.y * 0.5
	var zs: Array[float] = [0.026, -0.006, -0.020, -0.042, -0.080, -0.117, -0.136]
	# Elliptical rear arc with just enough side wrap to obscure the wood
	# from play view, leaving the broad front mouth open for the ball.
	var segments: int = 96
	var angle_start: float = -0.27
	var angle_end: float = PI + 0.27
	for j in range(zs.size()-1):
		for i in range(segments):
			var u0: float = float(i) / float(segments)
			var u1: float = float(i+1) / float(segments)
			var a0: float = lerpf(angle_start, angle_end, u0)
			var a1: float = lerpf(angle_start, angle_end, u1)
			var p00: Vector3 = _r18s3_liner_point(a0,zs[j],rx,ry,cy,y_direction)
			var p01: Vector3 = _r18s3_liner_point(a1,zs[j],rx,ry,cy,y_direction)
			var p10: Vector3 = _r18s3_liner_point(a0,zs[j+1],rx,ry,cy,y_direction)
			var p11: Vector3 = _r18s3_liner_point(a1,zs[j+1],rx,ry,cy,y_direction)
			surface.add_vertex(p00)
			surface.add_vertex(p10)
			surface.add_vertex(p01)
			surface.add_vertex(p01)
			surface.add_vertex(p10)
			surface.add_vertex(p11)
	surface.generate_normals()
	mesh = surface.commit()
	# R26: exact same StandardMaterial3D instance as receiver and inner bore;
	# no matte-black interior finish and no separate texture projection.
	mesh.surface_set_material(0, graphite_finish)
	return mesh

static func _r18s3_liner_point(a: float, z: float, rx: float, ry: float, cy: float, dir_y: float) -> Vector3:
	# Follow the physical receiver's original measured taper. Source units: m.
	var depth: float = maxf(0.0,-z)
	var k: float = clampf(depth / 0.14,0.0,1.0)
	var taper: float = 1.0 - 0.34 * pow(k,1.55)
	var r_x: float = (rx - 0.0012) * taper
	var r_y: float = (ry - 0.0014) * taper
	return Vector3(cos(a)*r_x, cy + dir_y*sin(a)*r_y, z)

# Original R48's walnut rear pocket arch has several isolated vertex normals
# pointing sideways into the light even when a perfectly uniform flat colour is
# applied. Correct ONLY the arch's visual vertex normals; never move geometry,
# change UVs, or smooth socket/end faces. It is a surface-shading fix.
func _r13_smooth_walnut_pocket_arch(source_mesh: Mesh) -> Mesh:
	if r13_crown_smoothing_cache.has(source_mesh):
		return r13_crown_smoothing_cache[source_mesh] as Mesh
	var fixed := ArrayMesh.new()
	for surface_id in range(source_mesh.get_surface_count()):
		var a: Array = source_mesh.surface_get_arrays(surface_id)
		var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		if normals.size() != points.size():
			fixed.add_surface_from_arrays(source_mesh.surface_get_primitive_type(surface_id),a)
			fixed.surface_set_material(fixed.get_surface_count()-1,source_mesh.surface_get_material(surface_id))
			continue
		for vi in range(points.size()):
			var p: Vector3 = points[vi]
			var across: float = clampf((0.069 - absf(p.x)) / 0.032, 0.0, 1.0)
			var up: float = clampf((p.z - 0.037) / 0.012, 0.0, 1.0)
			var absy: float = absf(p.y)
			var front: float = clampf((absy - 0.066) / 0.012, 0.0, 1.0)
			var back: float = clampf((0.119 - absy) / 0.016, 0.0, 1.0)
			var weight: float = across * up * front * back
			if weight < 0.001:
				continue
			var expected_y: float = signf(p.y) * clampf((absy - 0.084) * 30.0, -0.75, 0.76)
			var target: Vector3 = Vector3(normals[vi].x * 0.10, expected_y, 1.0).normalized()
			normals[vi] = normals[vi].lerp(target,weight).normalized()
		a[Mesh.ARRAY_NORMAL] = normals
		fixed.add_surface_from_arrays(source_mesh.surface_get_primitive_type(surface_id),a)
		fixed.surface_set_material(fixed.get_surface_count()-1,source_mesh.surface_get_material(surface_id))
	r13_crown_smoothing_cache[source_mesh] = fixed
	return fixed

# R23 native diagnosis: The R48 side-pocket cushion crown is geometrically
# flat at the highest source-Z plane, but its 96 triangles have REVERSED
# source winding (-Z) and share normals with sloped pocket-wall triangles.
# The renderer interpolates those widely divergent normals into a black wedge.
# Split those crown vertices and provide consistently upward (+Z) normals.
# The opposite-wound faces are kept intact to preserve the approved topology.
#
# Do not rewrite geometry or normalize the entire cushion. Clone only the
# vertices referenced by UPWARD-FACING, exactly planar crown triangles,
# and give those clones the top-plane normal. Existing vertices and normals
# remain on the curved/vertical throat; other source R48 pieces are untouched.
# The ball collision is loaded from a wholly separate original asset.
func _r20_correct_pocket_cushion_top_normals(source_mesh: Mesh) -> Mesh:
	if r20_pocket_cushion_top_cache.has(source_mesh):
		return r20_pocket_cushion_top_cache[source_mesh] as Mesh
	# The R48 cushion crown is the highest source-Z plane. Its 96 triangles
	# are authored with REVERSED winding (geometric normal -Z), even though
	# the outward-facing cushion top should shade +Z. We select by height
	# and flatness, independent of source winding, and split only these
	# vertices from the pocket throat so the top gets its own normals.
	var crown_z: float = source_mesh.get_aabb().end.z
	var corrected := ArrayMesh.new()
	var corrected_faces: int = 0
	for surf in range(source_mesh.get_surface_count()):
		if source_mesh.surface_get_primitive_type(surf) != Mesh.PRIMITIVE_TRIANGLES:
			return source_mesh
		var arrays: Array = source_mesh.surface_get_arrays(surf)
		var original_points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var original_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var original_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if original_indices.is_empty() or original_normals.size() != original_points.size():
			return source_mesh
		# These static imported table surfaces have no skinning. Refuse to
		# change an unexpected animated mesh, rather than corrupt its arrays.
		if arrays[Mesh.ARRAY_BONES] != null or arrays[Mesh.ARRAY_WEIGHTS] != null:
			return source_mesh
		var points := original_points.duplicate()
		var normals := original_normals.duplicate()
		var indices := original_indices.duplicate()
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2] if arrays[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		var new_uv := uv.duplicate()
		var new_uv2 := uv2.duplicate()
		var new_colors := colors.duplicate()
		var new_tangents := tangents.duplicate()
		var cloned: Dictionary = {}
		for tri in range(0, indices.size() - 2, 3):
			var a: int = original_indices[tri]
			var b: int = original_indices[tri + 1]
			var c: int = original_indices[tri + 2]
			var pa: Vector3 = original_points[a]
			var pb: Vector3 = original_points[b]
			var pc: Vector3 = original_points[c]
			# Never touch the cap's vertical edge or its sloped pocket wall.
			if maxf(absf(pa.z - crown_z), maxf(absf(pb.z - crown_z), absf(pc.z - crown_z))) > 0.00002:
				continue
			var geometric_normal: Vector3 = (pb - pa).cross(pc - pa)
			if geometric_normal.length_squared() < 1e-16 or absf(geometric_normal.normalized().z) < 0.99:
				continue
			corrected_faces += 1
			for offset in range(3):
				var source_id: int = original_indices[tri + offset]
				if not cloned.has(source_id):
					var replacement: int = points.size()
					cloned[source_id] = replacement
					points.append(original_points[source_id])
					normals.append(Vector3(0.0, 0.0, 1.0))
					if uv.size() == original_points.size():
						new_uv.append(uv[source_id])
					if uv2.size() == original_points.size():
						new_uv2.append(uv2[source_id])
					if colors.size() == original_points.size():
						new_colors.append(colors[source_id])
					if tangents.size() == original_points.size() * 4:
						# Consistent tangent frame for the new upward crown normal.
						new_tangents.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))
				indices[tri + offset] = int(cloned[source_id])
		var rebuilt: Array = arrays.duplicate(true)
		rebuilt[Mesh.ARRAY_VERTEX] = points
		rebuilt[Mesh.ARRAY_NORMAL] = normals
		rebuilt[Mesh.ARRAY_INDEX] = indices
		if not uv.is_empty():
			rebuilt[Mesh.ARRAY_TEX_UV] = new_uv
		if not uv2.is_empty():
			rebuilt[Mesh.ARRAY_TEX_UV2] = new_uv2
		if not colors.is_empty():
			rebuilt[Mesh.ARRAY_COLOR] = new_colors
		if not tangents.is_empty():
			rebuilt[Mesh.ARRAY_TANGENT] = new_tangents
		corrected.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rebuilt)
		corrected.surface_set_material(corrected.get_surface_count() - 1, source_mesh.surface_get_material(surf))
	# Fail closed if the imported source no longer matches the two original
	# 96-triangle pocket crowns; never alter unrecognized future geometry.
	if corrected_faces != 96:
		push_warning("R23: unexpected side-pocket cushion top triangle count: %d" % corrected_faces)
		return source_mesh
	r20_pocket_cushion_top_cache[source_mesh] = corrected
	return corrected

# R30: The two dark defects at each side-pocket felt cap are not UV errors.
# On the *vertical, planar* exposed end cap, R48 smooths one vertex normal
# into the upward crown and another into the downward underside. This makes
# black patches at the top and bottom of a physically continuous cap.
# Split only the end-cap triangles into distinct vertices and use the constant
# inward horizontal cap normal. No position, triangle, material, collider or
# curved-wall smoothing changes. Keep the already-correct R23 crown fix.
func _r30_fix_pocket_felt_cap_normals(source_mesh: Mesh) -> Mesh:
	if source_mesh.get_surface_count() != 1:
		push_error("R30 side-pocket felt cap: unexpected surface count")
		return source_mesh
	var a: Array = source_mesh.surface_get_arrays(0)
	var old_points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var old_normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var old_indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if old_indices.is_empty() or old_normals.size() != old_points.size():
		push_error("R30 side-pocket felt cap: invalid indexed surface")
		return source_mesh
	var points := old_points.duplicate()
	var normals := old_normals.duplicate()
	var indices := old_indices.duplicate()
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2] if a[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
	var color: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var tangents: PackedFloat32Array = a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var new_uv := uv.duplicate()
	var new_uv2 := uv2.duplicate()
	var new_color := color.duplicate()
	var new_tangents := tangents.duplicate()
	var clone: Dictionary = {}
	var faces: int = 0
	for tri in range(0,old_indices.size()-2,3):
		var ia: int = old_indices[tri]
		var ib: int = old_indices[tri+1]
		var ic: int = old_indices[tri+2]
		var p0: Vector3 = old_points[ia]
		var p1: Vector3 = old_points[ib]
		var p2: Vector3 = old_points[ic]
		var cx := (p0.x+p1.x+p2.x)/3.0
		# Both original side-pocket caps occur exactly at source X +/-0.0434 m.
		if absf(cx)<0.042 or absf(cx)>0.046:
			continue
		if maxf(absf(p0.x-p1.x),absf(p1.x-p2.x)) > 0.000005:
			continue
		var gn: Vector3 = (p1-p0).cross(p2-p0)
		if gn.length_squared()<1e-14 or absf(gn.normalized().x)<0.99:
			continue
		faces += 1
		var new_normal := Vector3(-signf(cx),0.0,0.0)
		for offset in range(3):
			var original_id: int = old_indices[tri+offset]
			if not clone.has(original_id):
				clone[original_id] = points.size()
				points.append(old_points[original_id])
				normals.append(new_normal)
				if uv.size()==old_points.size(): new_uv.append(uv[original_id])
				if uv2.size()==old_points.size(): new_uv2.append(uv2[original_id])
				if color.size()==old_points.size(): new_color.append(color[original_id])
				if tangents.size()==old_points.size()*4:
					new_tangents.append_array(PackedFloat32Array([0.0,1.0,0.0,1.0]))
			indices[tri+offset]=int(clone[original_id])
	if faces!=64:
		push_error("R30 side-pocket cap: expected 64 end-cap faces, found %d" % faces)
		return source_mesh
	# The adjoining curved wall has two extra bottom-corner vertices whose
	# normals were inherited from the downward-facing underside. These cause
	# the remaining *thin* black slit even after the planar cap is corrected.
	# Only 4 adjoining faces / 2 source vertices are malformed per module.
	var lower_corner_clones: Dictionary = {}
	var lower_bad_faces: int = 0
	for tri in range(0,old_indices.size()-2,3):
		var aidx: int=old_indices[tri]
		var bidx: int=old_indices[tri+1]
		var cidx: int=old_indices[tri+2]
		var p0: Vector3=old_points[aidx]
		var p1: Vector3=old_points[bidx]
		var p2: Vector3=old_points[cidx]
		var c: Vector3=(p0+p1+p2)/3.0
		if absf(c.x)<0.042 or absf(c.x)>0.046 or c.y< -0.005 or c.y>0.015 or c.z>0.015:
			continue
		var g: Vector3=(p1-p0).cross(p2-p0).normalized()
		if absf(g.z)>0.35 or absf(g.x)<0.92 or absf(g.y)<0.10:
			continue
		var touched: bool=false
		for off in range(3):
			var orig_id: int=old_indices[tri+off]
			if old_normals[orig_id].z > -0.75:
				continue
			touched=true
			if not lower_corner_clones.has(orig_id):
				lower_corner_clones[orig_id]=points.size()
				points.append(old_points[orig_id])
				normals.append(-g)
				if uv.size()==old_points.size(): new_uv.append(uv[orig_id])
				if uv2.size()==old_points.size(): new_uv2.append(uv2[orig_id])
				if color.size()==old_points.size(): new_color.append(color[orig_id])
				if tangents.size()==old_points.size()*4:
					new_tangents.append_array(PackedFloat32Array([0.0,1.0,0.0,1.0]))
			indices[tri+off]=int(lower_corner_clones[orig_id])
		if touched: lower_bad_faces+=1
	if lower_bad_faces!=4 or lower_corner_clones.size()!=2:
		push_error("R30 side-pocket curved wall: expected 4 malformed faces and 2 corners, found %d and %d" % [lower_bad_faces,lower_corner_clones.size()])
		return source_mesh
	var rebuilt: Array = a.duplicate(true)
	rebuilt[Mesh.ARRAY_VERTEX]=points
	rebuilt[Mesh.ARRAY_NORMAL]=normals
	rebuilt[Mesh.ARRAY_INDEX]=indices
	if not uv.is_empty(): rebuilt[Mesh.ARRAY_TEX_UV]=new_uv
	if not uv2.is_empty(): rebuilt[Mesh.ARRAY_TEX_UV2]=new_uv2
	if not color.is_empty(): rebuilt[Mesh.ARRAY_COLOR]=new_color
	if not tangents.is_empty(): rebuilt[Mesh.ARRAY_TANGENT]=new_tangents
	var fixed := ArrayMesh.new()
	fixed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,rebuilt)
	fixed.surface_set_material(0,source_mesh.surface_get_material(0))
	return fixed

func _r11_source_felt(cushion: bool, side_pocket: bool = false) -> Material:
	if cushion:
		# R30 end-cap fixes + triplanar height/parallax WITHOUT generated UV seams.
		return _r35_world_material("felt")
	var key := "R35_FABRIC024_BED"
	if r11_source_material_cache.has(key):
		return r11_source_material_cache[key]
	var m := _candidate_material("felt").duplicate() as StandardMaterial3D
	m.resource_name = key
	m.uv1_triplanar = false
	m.uv1_world_triplanar = false
	m.normal_scale = 0.11
	m.albedo_color = Color(0.49,0.63,0.49)
	m.uv1_scale = Vector3.ONE
	m.heightmap_enabled = true
	m.heightmap_texture = load("res://Assets/Materials/R41D_FeltDetail/Fabric024_R41D_ContinuousWorsted_Height_1024.png")
	m.heightmap_scale = 0.00011
	m.heightmap_deep_parallax = false
	r11_source_material_cache[key] = m
	return m

func _r11_world_uv_felt_bed(inst: MeshInstance3D) -> ArrayMesh:
	# Rebuild only *visual* UVs and tangents. Positions, normals, indices,
	# pocket openings and the certified table physics collision are unchanged.
	# UVs are evaluated from actual world X/Z so 15 cuts share a single fabric grid.
	var converted := ArrayMesh.new()
	for surface_id in range(inst.mesh.get_surface_count()):
		var arrays: Array = inst.mesh.surface_get_arrays(surface_id)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var total: int = indices.size() if not indices.is_empty() else vertices.size()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for face_idx in range(0,total-2,3):
			for point_idx in range(3):
				var index: int = indices[face_idx+point_idx] if not indices.is_empty() else face_idx+point_idx
				var world_point: Vector3 = inst.to_global(vertices[index])
				st.set_normal(normals[index] if normals.size()==vertices.size() else Vector3.UP)
				st.set_uv(Vector2(world_point.x, -world_point.z)*8.0)
				st.add_vertex(vertices[index])
		st.generate_tangents()
		st.commit(converted)
	return converted

# R24: the original sculpted wooden lower shell must not keep sampling the
# obsolete reddish mixed atlas while the narrow lip uses the new walnut.
# This is purely a MATERIAL and tangent/UV override of the existing structural
# triangles; pocket iron, receiver, cushions, and all source geometry remain.
# R24: the large, dense SculptedSolidWalnut visual is independent from
# OriginalBodyAndPocketIrons and was still rendering the original reddish
# baked colour atlas. Apply a triplanar real-walnut PBR finish directly to
# its intact source mesh (no new vertices, normals or UVs generated).
func _r24_sculpted_walnut() -> Material:
	# R35: scanned Wood060 with triplanar parallax relief and actual source normals.
	return _r35_world_material("wood")

func _r24_shell_walnut() -> StandardMaterial3D:
	if r11_source_material_cache.has("r24_wood_shell"):
		return r11_source_material_cache["r24_wood_shell"] as StandardMaterial3D
	var m := _candidate_material("walnut").duplicate() as StandardMaterial3D
	m.resource_name = "Poolgot_R24_WalnutStructuralShell"
	m.uv1_triplanar = false
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE
	m.normal_scale = 0.22
	m.roughness = 1.0
	m.clearcoat_enabled = false
	r11_source_material_cache["r24_wood_shell"] = m
	return m

func _r11_lip_walnut() -> StandardMaterial3D:
	if r11_source_material_cache.has("lip"):
		return r11_source_material_cache["lip"] as StandardMaterial3D
	var m: StandardMaterial3D = _candidate_material("walnut").duplicate() as StandardMaterial3D
	m.resource_name = "Poolgot_R11_WalnutLip_NoMixedAtlas"
	# R14: A rail-aligned UV generated below replaces multi-axis triplanar
	# projection. Triplanar blends the wood grain across the lip and bends it
	# into multiple directions near the pocket. The new U follows the rail;
	# V follows its physical cross-section, never the source felt/wood atlas.
	m.uv1_triplanar = false
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE
	m.normal_scale = 0.22
	# The rail lip is handled often; dry matte with only subtle grain burnishing.
	m.clearcoat_enabled = false
	m.roughness = 1.0
	r11_source_material_cache["lip"] = m
	return m

# R14: generate local rail-grain UVs for the walnut-finished polygons only.
# No modification to vertex positions, normals, triangle membership or collider.
# One U period = a source 48cm section; V spans the wooden lip cross-section.
static func _r14_grain_uvs(part_arrays: Array, long_axis_x: bool) -> Array:
	var positions: PackedVector3Array = part_arrays[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = part_arrays[Mesh.ARRAY_NORMAL]
	var new_uv := PackedVector2Array()
	new_uv.resize(positions.size())
	for vid in range(positions.size()):
		var p: Vector3 = positions[vid]
		var along: float = p.x if long_axis_x else p.y
		var across: float = p.y if long_axis_x else p.x
		# Grain runs along the rail, never into the felt. The cross-section
		# projection includes vertical rise to avoid collapsing wood side UVs.
		# Keep existing walnut UV orientation and cross-section coordinates;
		# 4K Poly Haven scan represents ~1m across, unlike old 48cm source.
		var upgraded := _r21_blackwalnut_ready()
		var period := 0.96 if upgraded else 0.48
		new_uv[vid] = Vector2(along / period, across / 0.22 + p.z / 0.25)
	part_arrays[Mesh.ARRAY_TEX_UV] = new_uv
	part_arrays[Mesh.ARRAY_TANGENT] = null
	return part_arrays

# R13/R14: the R48 body consists of several independent surface islands inside one
# glTF primitive. The entire long rail channel behind the cushion was wrongly
# painted walnut by R11/R12's height-only test; the curved iron was also left
# sampling a mixed wood/green/white atlas, making a striped/shimmering artifact.
# Classify actual connected surface islands by indexed topology, never by image
# colour or a rectangular material cut. Retain every original vertex & triangle.
func _r13_cushion_metal_channel() -> Material:
	# R28: the exposed metal channel uses the exact same PBR resource as
	# the pocket iron, receiver and table-wide band, rather than nickel.
	return _r25_pocket_graphite_metal("InnerBore")


# Indexed union-find keeps the exact imported authored topology and avoids
# taking the walnut crown, rubber cushion or underbody for metallic trim.
static func _r13_root(roots: PackedInt32Array, vertex: int) -> int:
	while roots[vertex] != vertex:
		vertex = roots[vertex]
	return vertex

# R25: one consistent darker graphite finish across ALL exterior pocket iron
# components (ribbed shell, polished rim, inner iron bore, terminal cuts).
# Keep separate named roles for regression audits, but use precisely identical
# PBR properties in every role, so no material-color seam forms at their joins.
# R26 also uses this identical metal resource on the internal receiver/liner.
# R28 unifies the rail inlay and steel channel with this very same cached resource.
func _r25_pocket_graphite_metal(_role: String) -> Material:
	return _r35_metal()

# R18S2 / cup reflection repair. This material is reserved for the vertical,
# player-facing curved wall of the pocket iron. It is not the approved upper rim,
# R18 metal rim, receiving leather, walnut or cushion. The original mixed
# albedo/metal atlas is particularly unstable under low-angle reflections.
# Engineered PBR finish: darkened gunmetal with a broad satin reflection; the
# source sculpted metal stays in place and remains part of the same source mesh.
func _r18s2_inner_iron_metal() -> Material:
	# Bore walls have no source tangents: smooth, broad satin reflection only.
	return _r25_pocket_graphite_metal("InnerBore")


# Rebuild shading only, from the real curved inner wall geometry. The source
# mesh's vertical inner iron normals sometimes turn sharply at triangulation
# boundaries and produce narrow mirror streaks across otherwise smooth metal.
# Use radial normals to follow the pocket bore smoothly, with a tiny source
# normal contribution to retain subtle sculpted variation. No vertex position,
# UV, index, winding, top rim, rail, wall or gameplay collision changes.
static func _r18s2_inner_wall_normals(part_arrays: Array, center_xy: Vector2) -> Array:
	var points: PackedVector3Array = part_arrays[Mesh.ARRAY_VERTEX]
	var source: PackedVector3Array = part_arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = part_arrays[Mesh.ARRAY_INDEX]
	if source.size() != points.size():
		return part_arrays
	var normals: PackedVector3Array = source.duplicate()
	for idx in indices:
		var p: Vector3 = points[idx]
		var delta := Vector3(p.x - center_xy.x, p.y - center_xy.y, 0.0)
		if delta.length_squared() > 1e-10:
			# A shallow top-edge normal roll, not an artificial sharp vertical glint.
			# The physical bore and its vertical wall profile are unchanged.
			var upper_roll: float = smoothstep(0.027, 0.041, p.z)
			var radial: Vector3 = delta.normalized()
			var target: Vector3 = (radial + Vector3(0.0, 0.0, 1.0) * (0.36 * upper_roll)).normalized()
			normals[idx] = (target * 0.82 + source[idx] * 0.18).normalized()
	part_arrays[Mesh.ARRAY_NORMAL] = normals
	part_arrays[Mesh.ARRAY_TANGENT] = null
	return part_arrays

# The player-facing tip/termination is a tiny flat cut, not the curved band.
# R18S3B isolates the old atlas-striped end faces symmetrically, using
# the same approved metal finish as the rim without sampling the source atlas.
func _r18s3b_endcap_metal() -> Material:
	return _r25_pocket_graphite_metal("TerminalFaces")


# R41R contour-band construction. A single source rail-top triangle is
# PARTITIONED in its own plane into walnut and graphite polygons. No coplanar
# overlays are left to fight the renderer or show blunt rectangular ends.
# Units below are metres in original source Z-up coordinates.
const R41R_BAND_START := 0.5200
const R41R_BAND_END := 0.5430
const R41R_TOP_MIN := 0.0397

func _r41r_contour_regions(asset_id: String) -> Array:
	if asset_id.begins_with("PB49_"):
		var left: bool = not asset_id.contains("RightTurn")
		var cy: float = 0.34375 if left else -0.34375
		var outer: bool = asset_id.contains("OuterCorner")
		var low: float = 0.36025 if outer else 0.30425
		var high: float = low + 0.023
		return [[[2,1.0,R41R_TOP_MIN], [3,1.0,low,cy], [3,-1.0,high,cy]]]
	if not asset_id.begins_with("PB48_"):
		return []
	var canonical: Dictionary = StandardTable.parts_by_asset().get(asset_id,{})
	if canonical.is_empty():
		return []
	var ox: float = float(canonical["x_cm"]) * 0.01
	var oy: float = float(canonical["y_cm"]) * 0.01
	var regions: Array = []
	# Four individually pocket-clipped longitudinal runs, and two end runs.
	# Identical canonical coordinates for placed 15 cuts and formed table.
	for side in [-1.0,1.0]:
		var lo: float = minf(side*R41R_BAND_START,side*R41R_BAND_END)-oy
		var hi: float = maxf(side*R41R_BAND_START,side*R41R_BAND_END)-oy
		for span in [[-1.024,-0.0545],[0.0545,1.024]]:
			regions.append([[2,1.0,R41R_TOP_MIN], [0,1.0,float(span[0])-ox], [0,-1.0,float(span[1])-ox], [1,1.0,lo], [1,-1.0,hi]])
	for side in [-1.0,1.0]:
		var lo: float = minf(side*1.0055,side*1.0290)-ox
		var hi: float = maxf(side*1.0055,side*1.0290)-ox
		regions.append([[2,1.0,R41R_TOP_MIN], [0,1.0,lo], [0,-1.0,hi], [1,1.0,-0.347-oy], [1,-1.0,0.347-oy]])
	return regions

static func _r41r_signed_plane(p: Vector3, plane: Array) -> float:
	var axis: int = int(plane[0])
	var signum: float = float(plane[1])
	var target: float = float(plane[2])
	if axis == 3:
		return signum * (Vector2(p.x,p.y-float(plane[3])).length()-target)
	if axis == 0: return signum * (p.x-target)
	if axis == 1: return signum * (p.y-target)
	return signum * (p.z-target)

static func _r41r_lerp_vertex(a: Dictionary,b: Dictionary,t: float) -> Dictionary:
	return {"p":(a["p"] as Vector3).lerp(b["p"] as Vector3,t),
		"n":(a["n"] as Vector3).lerp(b["n"] as Vector3,t).normalized(),
		"uv":(a["uv"] as Vector2).lerp(b["uv"] as Vector2,t)}

static func _r41r_clip_two(poly: Array, plane: Array) -> Array:
	var inside: Array = []
	var outside: Array = []
	if poly.is_empty(): return [inside,outside]
	for i in range(poly.size()):
		var a: Dictionary=poly[i]
		var b: Dictionary=poly[(i+1)%poly.size()]
		var da: float = _r41r_signed_plane(a["p"],plane)
		var db: float = _r41r_signed_plane(b["p"],plane)
		if da >= 0.0: inside.append(a)
		else: outside.append(a)
		if (da > 0.0 and db < 0.0) or (da < 0.0 and db > 0.0):
			var t: float = clampf(da/(da-db),0.0,1.0)
			if int(plane[0]) == 3:
				# Circle-plane intersection refinement: no faceted rectangular
				# substitutions at the curved R49 rail boundary.
				var low: float=0.0
				var high: float=1.0
				for attempt in range(12):
					var mid: float=(low+high)*0.5
					var fm: float=_r41r_signed_plane((a["p"] as Vector3).lerp(b["p"] as Vector3,mid),plane)
					if (fm >= 0.0) == (da >= 0.0): low=mid
					else: high=mid
				t=(low+high)*0.5
			var crossing: Dictionary=_r41r_lerp_vertex(a,b,t)
			inside.append(crossing)
			outside.append(crossing)
	return [inside,outside]

static func _r41r_write_polygon(tool: SurfaceTool,poly: Array) -> int:
	var faces: int=0
	if poly.size()<3: return 0
	for i in range(1,poly.size()-1):
		var tri: Array=[poly[0],poly[i],poly[i+1]]
		var a: Vector3=tri[0]["p"]
		var b: Vector3=tri[1]["p"]
		var c: Vector3=tri[2]["p"]
		if (b-a).cross(c-a).length_squared()<0.00000000000001:continue
		for v in tri:
			tool.set_normal(v["n"])
			tool.set_uv(v["uv"])
			tool.add_vertex(v["p"])
		faces+=1
	return faces

static func _r41r_partition_face(face: Array,regions: Array,wood: SurfaceTool,metal: SurfaceTool) -> Vector2i:
	var remaining: Array=[face]
	var nmetal: int=0
	for region in regions:
		if remaining.is_empty(): break
		var next_remaining: Array=[]
		for polygon in remaining:
			var held: Array=polygon
			for constraint in region:
				if held.size()<3:break
				var split: Array=_r41r_clip_two(held,constraint)
				if (split[1] as Array).size()>=3:next_remaining.append(split[1])
				held=split[0]
			if held.size()>=3:nmetal+=_r41r_write_polygon(metal,held)
		remaining=next_remaining
	var nwood: int=0
	for polygon in remaining:nwood+=_r41r_write_polygon(wood,polygon)
	return Vector2i(nwood,nmetal)

func _r11_separate_lip_from_atlas(original_mesh: Mesh, receiver_xy: Vector2, use_r14_metal: bool = false, band_asset_id: String = "") -> Mesh:
	var cache_key: String = str(original_mesh.get_instance_id()) + ":" + str(use_r14_metal) + ":" + band_asset_id + ":R41R"
	if r11_body_mesh_cache.has(cache_key):
		return r11_body_mesh_cache[cache_key] as Mesh
	var split_mesh := ArrayMesh.new()
	for surf in range(original_mesh.get_surface_count()):
		if original_mesh.surface_get_primitive_type(surf) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays: Array = original_mesh.surface_get_arrays(surf)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var source_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var count: int = source_indices.size() if not source_indices.is_empty() else verts.size()
		var parents := PackedInt32Array()
		parents.resize(verts.size())
		for ix in range(verts.size()):
			parents[ix] = ix
		# Union each triangle's three vertices.
		for i in range(0, count - 2, 3):
			var a: int = source_indices[i] if not source_indices.is_empty() else i
			var b: int = source_indices[i+1] if not source_indices.is_empty() else i+1
			var c: int = source_indices[i+2] if not source_indices.is_empty() else i+2
			var ra: int = _r13_root(parents,a)
			var rb: int = _r13_root(parents,b)
			var rc: int = _r13_root(parents,c)
			parents[rb] = ra
			parents[rc] = ra
		var bounds: Dictionary = {}
		for i in range(0, count - 2, 3):
			var a: int = source_indices[i] if not source_indices.is_empty() else i
			var root_id: int = _r13_root(parents,a)
			for j in range(3):
				var vi: int = source_indices[i+j] if not source_indices.is_empty() else i+j
				var v: Vector3 = verts[vi]
				if not bounds.has(root_id):
					bounds[root_id] = {"min":v,"max":v}
				else:
					var region: Dictionary = bounds[root_id]
					region["min"] = (region["min"] as Vector3).min(v)
					region["max"] = (region["max"] as Vector3).max(v)
		# Distinguish the long rail metal channel from the small, curved
		# pocket iron and from the unrelated wooden structure.
		var island_role: Dictionary = {}
		for key in bounds.keys():
			var bmin: Vector3 = bounds[key]["min"]
			var bmax: Vector3 = bounds[key]["max"]
			var span: Vector3 = bmax-bmin
			var top_iron: bool = bmin.z > -0.009 and bmax.z > 0.030
			if top_iron and maxf(span.x,span.y) > 0.185:
				island_role[key] = "rail_metal"
			elif top_iron and span.x > 0.04 and span.y > 0.04:
				island_role[key] = "pocket_iron"
			else:
				island_role[key] = "structural"
		# Partition the original source rail-top faces along the inlay's
		# physical bounds. Both resulting surfaces meet at the same vertices:
		# no added sheet, no see-through mask, no metal painted over walnut.
		var contour_regions: Array = _r41r_contour_regions(band_asset_id) if use_r14_metal else []
		var source_uv_arrays: Array = _r14_grain_uvs(arrays,original_mesh.get_aabb().size.x >= original_mesh.get_aabb().size.y) if not contour_regions.is_empty() else []
		var contour_wood := SurfaceTool.new()
		var contour_metal := SurfaceTool.new()
		contour_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
		contour_metal.begin(Mesh.PRIMITIVE_TRIANGLES)
		var contour_wood_faces: int = 0
		var contour_metal_faces: int = 0
		var structural_indices := PackedInt32Array()
		var walnut_indices := PackedInt32Array()
		var rail_indices := PackedInt32Array()
		var pocket_indices := PackedInt32Array()
		# R18: the horizontal pocket-iron rim is part of the metal band system.
		# Source iron topology remains separated into top, side and bore faces.
		# Each metal face now uses atlas-free R22 metal; the rubber cup stays matte.
		var clean_rim_indices := PackedInt32Array()
		var inner_iron_indices := PackedInt32Array()
		var mouth_cap_indices := PackedInt32Array()
		var inner_centers: Dictionary = {}
		for i in range(0, count - 2, 3):
			var ia: int = source_indices[i] if not source_indices.is_empty() else i
			var ib: int = source_indices[i+1] if not source_indices.is_empty() else i+1
			var ic: int = source_indices[i+2] if not source_indices.is_empty() else i+2
			var island: String = str(island_role.get(_r13_root(parents,ia),"structural"))
			var center: Vector3 = (verts[ia] + verts[ib] + verts[ic]) / 3.0
			var destination: PackedInt32Array
			if island == "rail_metal":
				if not contour_regions.is_empty():
					# Split the physical source top once. This is the same authored
					# metal channel on the 15-section and formed-table paths.
					var poly: Array = []
					for index in [ia,ib,ic]:
						var uv: Vector2 = source_uv_arrays[Mesh.ARRAY_TEX_UV][index]
						var normal: Vector3 = arrays[Mesh.ARRAY_NORMAL][index]
						poly.append({"p":verts[index],"n":normal,"uv":uv})
					var tally: Vector2i = _r41r_partition_face(poly,contour_regions,contour_wood,contour_metal)
					contour_wood_faces += tally.x
					contour_metal_faces += tally.y
					continue
				elif use_r14_metal:
					# Retain old behavior only for historical standalone callers
					# that do not identify an imported tile asset.
					destination = walnut_indices
				else:
					var limits: Vector3 = (bounds[_r13_root(parents,ia)]["max"] as Vector3) - (bounds[_r13_root(parents,ia)]["min"] as Vector3)
					var inside: bool
					if limits.x > 0.4 and limits.y < 0.15:
						inside = absf(center.y) < 0.038
					elif limits.y > 0.4 and limits.x < 0.15:
						inside = absf(center.x) < 0.077
					else:
						inside = absf(center.y) < 0.038 or absf(center.x) < 0.077
					destination = rail_indices if inside else walnut_indices
			elif island == "pocket_iron":
				# The ring top, bore, terminal and ribbed walls each use coordinated
				# texture-free R22 metal; only the underlying source geometry differs.
				var flat_top: bool = absf(verts[ia].z-verts[ib].z)<0.00003 and absf(verts[ib].z-verts[ic].z)<0.00003
				if use_r14_metal and center.z > 0.0435 and flat_top:
					destination = clean_rim_indices
				else:
					# Visible inner iron wall only. Geometric face normals select
					# the cup-facing bore profile, never from atlas colours.
					var region: Dictionary = bounds[_r13_root(parents,ia)]
					var bmin: Vector3 = region["min"]
					var bmax: Vector3 = region["max"]
					var bore_center := Vector2((bmin.x+bmax.x)*0.5,(bmin.y+bmax.y)*0.5)
					var radial: Vector2 = Vector2(center.x,center.y)-bore_center
					var face: Vector3 = (verts[ib]-verts[ia]).cross(verts[ic]-verts[ia]).normalized()
					var player_facing: bool = radial.length_squared()>0.000001 and Vector2(face.x,face.y).dot(radial.normalized()) > 0.55
					# R18S3B: terminal pocket-iron end faces must not use the mixed
					# atlas. Its white/green UV islands cause the bright 'zipper' at the
					# left table-facing point. Match BOTH terminal faces to the clean
					# metal rim; leave the curved upper band and inner cup untouched.
					var mouth_y: float = bmin.y if receiver_xy.y >= 0.0 else bmax.y
					var terminal: bool = use_r14_metal and absf(receiver_xy.x)<0.10 and absf(receiver_xy.y)<0.12 and absf(face.y)>0.94 and absf(center.y-mouth_y)<0.0016 and absf(center.x)>0.041 and center.z>0.0005 and center.z<0.0446
					var inside: bool = use_r14_metal and player_facing and center.z >= 0.001 and center.z <= 0.0428 and radial.length() < 0.058
					if terminal:
						destination = mouth_cap_indices
					elif inside:
						destination = inner_iron_indices
						inner_centers[_r13_root(parents,ia)] = bore_center
					else:
						destination = pocket_indices
			elif center.z >= -0.020:
				destination = walnut_indices
			else:
				destination = structural_indices
			destination.append_array(PackedInt32Array([ia,ib,ic]))
		for slot in range(7):
			var group: PackedInt32Array
			var finish: Material
			match slot:
				0:
					group = structural_indices
					# R24: lower carved wooden body must use the same new walnut
					# as the rail lip, instead of the old orange source atlas.
					finish = _r24_shell_walnut()
				1:
					group = walnut_indices
					finish = _r11_lip_walnut()
				2:
					group = rail_indices
					finish = _r13_cushion_metal_channel()
				3:
					group = pocket_indices
					# R22: retain original ribbed metal GEOMETRY, but eliminate the
					# legacy mixed wood/felt/metal image atlas from these iron faces.
					# Imported surfaces have no tangents: isotropic satin steel.
					finish = _r25_pocket_graphite_metal("RibbedSidewall")
				4:
					group = clean_rim_indices
					finish = _r18_rim_metal()
				5:
					group = inner_iron_indices
					finish = _r18s2_inner_iron_metal()
				_:
					group = mouth_cap_indices
					finish = _r18s3b_endcap_metal()
			if group.is_empty():
				continue
			var part_arrays: Array = arrays.duplicate(true)
			part_arrays[Mesh.ARRAY_INDEX] = group
			if (slot == 0 or slot == 1) and absf(receiver_xy.y) < 0.20:
				# Original R48 side pockets contain a single uninterrupted wooden
				# wall polygon across the receiver mouth. Remove ONLY the center
				# of that visual wall, retaining both side jambs, source atlas,
				# other meshes, and the certified unchanged physics collider.
				part_arrays = _r18s3_open_wood_receiver_wall(part_arrays,receiver_xy.y >= 0.0)
			if slot == 5:
				# The island center comes from the actual imported metal bore.
				# R48 side pockets have a single centered receiver island.
				var root_id: int = _r13_root(parents,group[0])
				var hole_center: Vector2 = inner_centers.get(root_id, receiver_xy)
				part_arrays = _r18s2_inner_wall_normals(part_arrays, hole_center)
			if slot == 0 or slot == 1 or slot == 2:
				# R24: both the lower wooden shell and the upper lip receive
				# rail-aligned wood grain; rail channel tangents remain valid.
				# Rail-axis UVs replace the mixed source atlas on wood/channel,
				# while pocket irons retain their authored UVs (no texture is sampled).
				var extents: AABB = original_mesh.get_aabb()
				part_arrays = _r14_grain_uvs(part_arrays,extents.size.x >= extents.size.y)
				var temporary := ArrayMesh.new()
				temporary.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part_arrays)
				var st := SurfaceTool.new()
				st.create_from(temporary,0)
				st.generate_tangents()
				st.commit(split_mesh)
			else:
				split_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part_arrays)
			split_mesh.surface_set_material(split_mesh.get_surface_count()-1,finish)
		# Commit both sides of the exact, seam-free partition with the same
		# already-registered walnut and Metal046A finishes used everywhere.
		if contour_wood_faces > 0:
			contour_wood.set_material(_r11_lip_walnut())
			contour_wood.generate_tangents()
			contour_wood.commit(split_mesh)
		if contour_metal_faces > 0:
			contour_metal.set_material(_r35_metal())
			contour_metal.generate_tangents()
			contour_metal.commit(split_mesh)
	if split_mesh.get_surface_count() == 0:
		return original_mesh
	r11_body_mesh_cache[cache_key] = split_mesh
	return split_mesh

func _install_candidate_materials(node: Node) -> void:
	# Apply only to candidates: R48/R49 source materials and collision untouched.
	if node is MeshInstance3D:
		var item: MeshInstance3D = node
		if item.mesh != null and item.mesh.get_surface_count() > 0:
			var actual: Material = item.get_active_material(0)
			var name_hint: String = "" if actual == null else actual.resource_name
			if name_hint == "":
				name_hint = item.name
			item.material_override = _candidate_material(name_hint)
	for child in node.get_children():
		_install_candidate_materials(child)

func _cached_scene(resource_path: String, collision: bool) -> PackedScene:
	var cache: Dictionary = collision_cache if collision else mesh_cache
	if not cache.has(resource_path):
		cache[resource_path] = load(resource_path)
	return cache[resource_path] as PackedScene

func _r36_make_collision_proxy_tangent_free(node: Node) -> void:
	# Hidden legacy glTF collision proxies must never carry a normal/height
	# shader which requires tangents absent from their imported mesh.
	var plain := StandardMaterial3D.new()
	plain.resource_name = "R36_HiddenCollisionReference_NoTangents"
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plain.albedo_color = Color(0.5, 0.5, 0.5, 1.0)
	_r36_set_proxy_material_recursive(node, plain)

func _r36_set_proxy_material_recursive(node: Node, plain: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = plain
	for child in node.get_children():
		_r36_set_proxy_material_recursive(child, plain)

func _install_collision(node: Node, piece_id: String, layer: int = 1) -> void:
	if node is MeshInstance3D:
		var mesh_instance: MeshInstance3D = node
		if mesh_instance.mesh != null:
			var body := StaticBody3D.new()
			body.name = "TrueOpenBed_StaticCollision"
			body.set_meta("piece_id", piece_id)
			body.collision_layer = layer
			body.collision_mask = 0
			mesh_instance.add_child(body)
			var shape := CollisionShape3D.new()
			var phys_shape: ConcavePolygonShape3D = mesh_instance.mesh.create_trimesh_shape()
			phys_shape.backface_collision = true
			shape.shape = phys_shape
			body.add_child(shape)
	for child in node.get_children():
		if not child is StaticBody3D:
			_install_collision(child, piece_id, layer)

func move_piece(record: Dictionary) -> void:
	var tile: Node3D = nodes_by_id.get(str(record.get("id", "")))
	if tile == null:
		return
	tile.position = to_world(float(record.get("x_cm", 0.0)), float(record.get("y_cm", 0.0)), float(record.get("z_cm", 0.0)))
	tile.rotation.y = deg_to_rad(float(record.get("yaw_deg", 0.0)))

# R17 standard-table metal finish. These strips are a single generated table-
# aligned mesh, independent of the 15 visual cut boundaries. They do not modify
# collisions, socket ends, source GLBs or the R03 approved T.
# R41R: replaced the old hovering R14/R37B/R41Q strip meshes with
# in-place face partitioning of the original imported rail-top metal channel.
# The uncalled plate constructors have been deleted, not left as a fallback.

func _r18_rim_metal() -> Material:
	return _r25_pocket_graphite_metal("UpperRim")


