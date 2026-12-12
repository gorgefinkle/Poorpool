extends RefCounted
## A complete, source-accurate 15-section R48 table is physically ONE table.
## The editable build and the placed reference take the identical collision path.
## Incomplete or individually transformed sections DO NOT inherit the fused collider.
const SOURCE_LAYOUT := "res://Data/layouts/R48_FullTable.json"
const PHYSICS_MODEL := "res://Assets/R48/TablePhysics/R48_StandardTable_SourceCollision.glb"
const XY_EPSILON_CM := 0.015
const HEIGHT_EPSILON_CM := 0.015
const ANGLE_EPSILON_DEG := 0.01

static func source_parts() -> Array:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE_LAYOUT))
	if raw is Dictionary:
		return raw.get("pieces", [])
	return []

static func parts_by_asset() -> Dictionary:
	var result: Dictionary = {}
	for source in source_parts():
		result[str(source["asset_id"])] = source
	return result

static func next_missing_part(pieces: Array) -> Dictionary:
	var used: Dictionary = {}
	for piece in pieces:
		used[str(piece.get("asset_id", ""))] = true
	# Central playing bed first, then a deliberately joined progression of pieces.
	var order: Array[String] = [
		"PB48_Middle_Center_FlatFelt", "PB48_Middle_WestStraight_FlatFelt", "PB48_Middle_EastStraight_FlatFelt",
		"PB48_Middle_WestEnd_EndRail", "PB48_Middle_EastEnd_EndRail",
		"PB48_South_Center_SidePocket", "PB48_South_WestStraight_LongRail", "PB48_South_EastStraight_LongRail",
		"PB48_South_WestEnd_CornerPocket", "PB48_South_EastEnd_CornerPocket",
		"PB48_North_Center_SidePocket", "PB48_North_WestStraight_LongRail", "PB48_North_EastStraight_LongRail",
		"PB48_North_WestEnd_CornerPocket", "PB48_North_EastEnd_CornerPocket"]
	var by_asset: Dictionary = parts_by_asset()
	for id in order:
		if not used.has(id):
			return by_asset.get(id, {})
	return {}

static func transform_of(pieces: Array) -> Dictionary:
	var template: Dictionary = parts_by_asset()
	if pieces.size() != template.size():
		return {"ok": false, "reason": "A standard table requires all 15 unique original R48 sections."}
	var used: Dictionary = {}
	var orientation: float = 0.0
	var translation := Vector2.ZERO
	var elevation: float = 0.0
	var found_anchor: bool = false
	for rec in pieces:
		var asset: String = str(rec.get("asset_id", ""))
		if not template.has(asset) or used.has(asset):
			return {"ok": false, "reason": "Unknown or duplicated standard table section: " + asset}
		used[asset] = true
		for forbidden in ["warp", "ramp", "opening", "branch", "procedural_pocket"]:
			var param: Variant = rec.get(forbidden, {})
			if param is Dictionary and not param.is_empty():
				return {"ok": false, "reason": "Modified R48 source section is not a standard table: " + asset}
		var src: Dictionary = template[asset]
		if not found_anchor:
			orientation = wrapf(float(rec.get("yaw_deg", 0.0)) - float(src.get("yaw_deg", 0.0)), -180.0, 180.0)
			var canonical := Vector2(float(src["x_cm"]), float(src["y_cm"]))
			translation = Vector2(float(rec.get("x_cm", 0.0)), float(rec.get("y_cm", 0.0))) - canonical.rotated(deg_to_rad(orientation))
			elevation = float(rec.get("z_cm", 0.0)) - float(src.get("z_cm", 0.0))
			found_anchor = true
		var wanted_xy: Vector2 = Vector2(float(src["x_cm"]), float(src["y_cm"])).rotated(deg_to_rad(orientation)) + translation
		var actual_xy := Vector2(float(rec.get("x_cm", 0.0)), float(rec.get("y_cm", 0.0)))
		if wanted_xy.distance_to(actual_xy) > XY_EPSILON_CM:
			return {"ok": false, "reason": "Section displaced from original cut: " + asset}
		if absf(float(rec.get("z_cm", 0.0)) - float(src.get("z_cm", 0.0)) - elevation) > HEIGHT_EPSILON_CM:
			return {"ok": false, "reason": "Section height mismatch: " + asset}
		var wanted_angle: float = wrapf(orientation + float(src.get("yaw_deg", 0.0)), -180.0, 180.0)
		if absf(wrapf(float(rec.get("yaw_deg", 0.0)) - wanted_angle, -180.0, 180.0)) > ANGLE_EPSILON_DEG:
			return {"ok": false, "reason": "Section rotation mismatch: " + asset}
	return {"ok": true, "offset_xy_cm": translation, "offset_z_cm": elevation, "yaw_deg": orientation}

static func is_complete(pieces: Array) -> bool:
	return bool(transform_of(pieces).get("ok", false))

static func is_formed_model(pieces: Array) -> bool:
	return pieces.size() == 1 and str(pieces[0].get("asset_id", "")) == "PGF_R48_FormedTable"

static func is_standard(pieces: Array) -> bool:
	return is_complete(pieces) or is_formed_model(pieces)

static func stage_transform(pieces: Array) -> Dictionary:
	if is_formed_model(pieces):
		var record: Dictionary = pieces[0]
		return {"ok": true, "offset_xy_cm": Vector2(float(record.get("x_cm", 0.0)),float(record.get("y_cm", 0.0))), "offset_z_cm": float(record.get("z_cm", 0.0)), "yaw_deg": float(record.get("yaw_deg", 0.0))}
	return transform_of(pieces)

static func place_part(existing_pieces: Array, asset_id: String, new_id: String) -> Dictionary:
	var template: Dictionary = parts_by_asset()
	if not template.has(asset_id):
		return {"error": "Not an original R48 table section"}
	for rec in existing_pieces:
		if str(rec.get("asset_id", "")) == asset_id:
			return {"error": "This exact original table section is already in place"}
		if not str(rec.get("asset_id", "")).begins_with("PB48_"):
			return {"error": "The source table must contain only matching R48 sections"}
	var src: Dictionary = template[asset_id]
	var new_rec: Dictionary = {"id": new_id, "asset_id": asset_id, "x_cm": float(src["x_cm"]), "y_cm": float(src["y_cm"]), "z_cm": float(src.get("z_cm", 0)), "yaw_deg": float(src.get("yaw_deg", 0))}
	# If the first tile was positioned away from the original table origin,
	# calculate the whole-table rigid transform from that tile, rather than
	# forcing subsequent pieces back to world (0,0). This also allows rotation.
	if not existing_pieces.is_empty():
		var first: Dictionary = existing_pieces[0]
		var src_first: Dictionary = template[str(first["asset_id"])]
		var yaw: float = float(first.get("yaw_deg", 0)) - float(src_first.get("yaw_deg", 0))
		var delta: Vector2 = Vector2(float(first.get("x_cm", 0)), float(first.get("y_cm", 0))) - Vector2(float(src_first["x_cm"]), float(src_first["y_cm"])).rotated(deg_to_rad(yaw))
		var pos: Vector2 = Vector2(float(src["x_cm"]), float(src["y_cm"])).rotated(deg_to_rad(yaw)) + delta
		new_rec["x_cm"] = pos.x
		new_rec["y_cm"] = pos.y
		new_rec["z_cm"] = float(src.get("z_cm", 0)) + float(first.get("z_cm", 0)) - float(src_first.get("z_cm", 0))
		new_rec["yaw_deg"] = wrapf(yaw + float(src.get("yaw_deg", 0)), -180.0, 180.0)
	return new_rec

static func add_baked_physics(parent: Node3D, pieces: Array) -> Node3D:
	var transform_info: Dictionary = stage_transform(pieces)
	if not bool(transform_info.get("ok", false)):
		return null
	var scene: PackedScene = load(PHYSICS_MODEL) as PackedScene
	if scene == null:
		push_error("R48 standard-table physics GLB is missing; refusing silent flat-floor fallback")
		return null
	var offset: Vector2 = transform_info["offset_xy_cm"]
	var pivot := Node3D.new()
	pivot.name = "R48_OneCertifiedTableCollision"
	pivot.position = Vector3(offset.x * 0.01, float(transform_info["offset_z_cm"]) * 0.01, -offset.y * 0.01)
	pivot.rotation.y = deg_to_rad(float(transform_info["yaw_deg"]))
	parent.add_child(pivot)
	var native_axis := Node3D.new()
	native_axis.name = "OriginalSourceZUp"
	native_axis.rotation.x = -PI / 2.0
	pivot.add_child(native_axis)
	var source_node: Node = scene.instantiate()
	source_node.name = "SameColliders_ForPlacedReferenceAndEditableBuild"
	native_axis.add_child(source_node)
	_make_physics_bodies(source_node)
	_hide_collision_visuals(source_node)
	pivot.set_meta("standard_table_collision_asset", PHYSICS_MODEL)
	pivot.set_meta("standard_table_formed_edit_parity", true)
	return pivot

static func _make_physics_bodies(node: Node) -> void:
	if node is MeshInstance3D:
		var instance: MeshInstance3D = node
		if instance.mesh != null:
			var body := StaticBody3D.new()
			body.name = "OneTable_Collider"
			body.collision_layer = 1
			body.collision_mask = 0
			var phys := PhysicsMaterial.new()
			var role: String = instance.name
			if role.contains("Felt"):
				phys.friction = 0.20
				phys.rough = true
				phys.bounce = 0.94
				phys.absorbent = true
			elif role.contains("Cushions"):
				phys.friction = 0.20
				phys.rough = true
				phys.bounce = 0.11
				phys.absorbent = true
			elif role.contains("Receivers"):
				phys.friction = 0.20
				phys.rough = true
				phys.bounce = 0.84
				phys.absorbent = true
			else:
				phys.friction = 0.20
				phys.rough = true
				phys.bounce = 0.80
				phys.absorbent = true
			body.physics_material_override = phys
			instance.add_child(body)
			var shape_node := CollisionShape3D.new()
			var shape: ConcavePolygonShape3D
			if role.contains("Felt"):
				# R41F physics-only retopology; original collision GLB, visual felt, and pocket outline are preserved.
				shape = _physics_only_felt_shape()
			else:
				shape = instance.mesh.create_trimesh_shape()
			shape.backface_collision = true
			shape_node.shape = shape
			body.add_child(shape_node)
	for child in node.get_children():
		if not child is StaticBody3D:
			_make_physics_bodies(child)

static func _hide_collision_visuals(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).visible = false
	for child in node.get_children():
		_hide_collision_visuals(child)

static func _physics_only_felt_shape() -> ConcavePolygonShape3D:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://Data/R41F_PhysicsFeltTriangles.json"))
	var raw: Array = data.get("coordinates",[])
	assert(raw.size() % 9 == 0 and raw.size() > 0, "R41F floor mesh is missing")
	var faces := PackedVector3Array()
	for i in range(0,raw.size(),3):
		faces.append(Vector3(float(raw[i]),float(raw[i+1]),float(raw[i+2])))
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	return shape
