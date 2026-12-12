extends Node3D
## Poolgot R42A — a PLAYER-SIDE in-game course builder with real raised decks and sculptable felt.
## Imports unmodified R48/R49 glTFs. No browser handoff, no Unreal dependencies.
const SourceTilesScript = preload("res://Scripts/SourceTiles.gd")
const StrokeTestScript = preload("res://Scripts/StrokeTest.gd")
const ProceduralTileScript = preload("res://Scripts/ProceduralTile.gd")
const ParametricRampScript = preload("res://Scripts/ParametricRamp.gd")
const StandardTable = preload("res://Scripts/R48TableAssembly.gd")
const ModularKit = preload("res://Scripts/ModularBilliardsKit.gd")
const ModularFactory = preload("res://Scripts/ModularCourseFactory.gd")
const PoolgotLighting = preload("res://Scripts/PoolgotLighting.gd")
const PoolgotBarLighting = preload("res://Scripts/PoolgotBarLighting.gd")
const PoolgotMenuScript = preload("res://Scripts/PoolgotMenu.gd")
const OldBarVisualScript = preload("res://Scripts/OldBarEnvironment.gd")
const FIVE_LEVEL_PACK := "res://Data/level_packs/FiveLevelTest.json"
const FULL_COURSE_PACK := "res://Data/level_packs/Championship18.json"
const CATALOG_PATH := "res://Data/tile_catalog.json"
const PROPOSALS_PATH := "res://DesignReview/proposal_catalog.json"
const BUILTIN_TABLE := "res://Data/layouts/R48_FullTable.json"
const FORMED_TABLE := "res://Data/layouts/R10_FormedR48_OnePlacedModel.json"
const EDITOR_BUILT_TABLE := "res://Data/layouts/R10_EditorBuilt15_StandardTable.json"
const COURSE_DIR := "user://courses"

var tile_catalog: Dictionary = {}
var catalog_order: Array[String] = []
var course: Dictionary = {}
var active_index := 0
var tile_layer # SourceTiles.gd script instance: runtime-typed, custom methods
var stroke_test # StrokeTest.gd script instance: runtime-typed, custom methods/signal
var camera: Camera3D
var ghost_root: Node3D
var selection_lines: MeshInstance3D
var grid_lines: MeshInstance3D
var goal_marker: MeshInstance3D
var lighting_rig: Dictionary = {}
var bar_lighting_rig: Dictionary = {}
var _bar_light_active := false
var old_bar_visual: Node3D
var world: Node3D
var hud: CanvasLayer
var ui_root: Control
var left_panel: PanelContainer
var right_panel: PanelContainer
var library_list: ItemList
var library_group: OptionButton
var proposal_image: TextureRect
var proposal_description: Label
var quickbar: HBoxContainer
var view_tool_button: Button
var view_toggle_button: Button
var socket_hint: Label
var pending_socket_from := ""
var pending_socket_to := ""
var pending_attach_record: Dictionary = {}
var socket_choice_index := 0
var search_field: LineEdit
var course_field: LineEdit
var file_choice: OptionButton
var status_label: Label
var info_label: Label
var inspector_title: Label
var hole_label: Label
var par_spin: SpinBox
var hole_name_edit: LineEdit
var play_button: Button
var snap_toggle: CheckButton
var axis_edits: Dictionary = {}
var warp_edits: Dictionary = {}
var module_size_edits: Dictionary = {}
var ramp_edits: Dictionary = {}
var ramp_toggle: CheckButton
var sculpt_choice: OptionButton
var brush_radius: SpinBox
var brush_strength: SpinBox
var elevation_rise: SpinBox
var floor_target: OptionButton
var brush_preview: MeshInstance3D
var sculpt_dragging := false
var sculpt_last_local := Vector2(INF,INF)
var sculpt_last_update_ms := 0
var sculpt_preview_active := false
var opening_edits: Dictionary = {}
var opening_toggle: CheckButton
var opening_side: OptionButton
var pocket_toggle: CheckButton
var branch_toggle: CheckButton
var pocket_edits: Dictionary = {}
var suppress_shape_input := false
var library_asset_id := ""
var selected_piece_id := ""
var multi_selected_ids: Array[String] = []
var place_mode := false
var play_mode := false
var grid_visible := false
var show_proposals := true
var auto_socket_placement := true
var socket_markers: MeshInstance3D
var hover_snap_label: Label
var snap_to_centimeter := false
var drag_piece := false
var drag_changed := false
var right_mouse := false
var drag_offset_cm := Vector2.ZERO
var pointer_world := Vector3.ZERO
var yaw_for_new_piece := 0.0
var cam_focus := Vector3.ZERO
var cam_distance := 4.7
var cam_yaw := 0.15
var cam_pitch := 1.05
var original_play_focus := Vector3.ZERO
var undo_stack: Array[String] = []
var redo_stack: Array[String] = []
var play_result := ""
# R32: editor camera and in-game aiming camera are independent.
var play_return_camera: Dictionary = {}
var play_pitch: float = 0.40
var play_camera_target: Vector3 = Vector3.ZERO
var play_camera_initialized: bool = false
var play_layer: CanvasLayer
var play_ui: Control
var play_strokes: Label
var play_status: Label
var play_power_bar: ProgressBar
var play_boost_bar: ProgressBar
var play_aim_dot: Label
var front_menu: CanvasLayer
var pack_playing := false
var pack_strokes: Array[int] = []
var pack_run_id := 0
var pack_level_count := 0
var pack_paused := false


func _ready() -> void:
	var loaded = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if not loaded is Dictionary:
		push_error("Poolgot cannot load authenticated R50 catalog")
		return
	tile_catalog = loaded.get("assets", {})
	# Keep functional builder tools ahead of unfinished source experiments:
	# F01 playing area, S01 wall, corners, then receivers.
	for module_index in range(ModularKit.MODULE_IDS.size()-1,-1,-1):
		var module_id: String=ModularKit.MODULE_IDS[module_index]
		tile_catalog[module_id] = ModularKit.catalog_entry(module_id)
		catalog_order.insert(0,module_id)
	# Lean modular build: the library holds ONLY the modular kit pieces
	# (F01 S01 iC01 oC01 P01 P02 iP01 R01 B01). No pre-assembled table or
	# 15-section R48 pieces are offered.
	_setup_world()
	_build_ui()
	_build_play_hud()
	_new_modular_map()
	_refresh_saved_files()
	_build_front_menu()
	_status("R41S: Load an 18-hole championship or build your own complete billiards course.")

func _build_front_menu() -> void:
	front_menu = PoolgotMenuScript.new()
	front_menu.name = "R38_RealTableFrontMenu"
	add_child(front_menu)
	front_menu.pack_requested.connect(_start_five_level_pack)
	front_menu.full_pack_requested.connect(_start_eighteen_hole_pack)
	front_menu.replay_requested.connect(_replay_previous_pack)
	front_menu.builder_requested.connect(_open_builder_from_menu)
	front_menu.quit_requested.connect(func(): get_tree().quit())
	front_menu.resume_requested.connect(_resume_pack)
	front_menu.restart_requested.connect(_restart_pack_hole)
	front_menu.back_to_packs_requested.connect(func(): _leave_pack(true))
	front_menu.back_to_main_requested.connect(func(): _leave_pack(false))
	ui_root.visible = false
	front_menu.show_main()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _open_builder_from_menu() -> void:
	_resume_tree_if_paused()
	pack_playing = false
	pack_run_id += 1
	if play_mode:
		_end_play()
	_new_modular_map()
	ui_root.visible = true
	front_menu.visible = false
	if old_bar_visual != null:
		old_bar_visual.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_status("Builder mode — choose PLAY TEST to preview the current hole.")

func _replay_previous_pack() -> void:
	if pack_level_count == 18:
		_start_eighteen_hole_pack()
	else:
		_start_five_level_pack()

func _start_eighteen_hole_pack() -> void:
	_resume_tree_if_paused()
	if play_mode:_end_play()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FULL_COURSE_PACK))
	if not parsed is Dictionary or not parsed.get("holes",[]) is Array or parsed["holes"].size() != 18:
		push_error("R41S eighteen-hole course is missing or malformed")
		front_menu.show_packs()
		return
	course=(parsed as Dictionary).duplicate(true)
	active_index=0
	course["active_hole"]=0
	pack_strokes.clear()
	pack_level_count=18
	pack_run_id+=1
	pack_playing=true
	_start_pack_hole()

func _start_five_level_pack() -> void:
	_resume_tree_if_paused()
	if play_mode:
		_end_play()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIVE_LEVEL_PACK))
	if not parsed is Dictionary or not parsed.get("holes", []) is Array or parsed["holes"].size() != 5:
		push_error("R38 five-level pack is missing or malformed")
		front_menu.show_packs()
		return
	course = (parsed as Dictionary).duplicate(true)
	active_index = 0
	course["active_hole"] = 0
	pack_strokes.clear()
	pack_level_count = 5
	pack_run_id += 1
	pack_playing = true
	_start_pack_hole()

func _start_pack_hole() -> void:
	if not pack_playing:
		return
	selected_piece_id = ""
	place_mode = false
	_remove_ghost()
	if old_bar_visual != null:
		old_bar_visual.visible = true
	_rebuild()
	_frame_hole()
	front_menu.visible = false
	_begin_play()
	if not play_mode:
		pack_playing = false
		front_menu.show_packs()
		return
	_update_pack_stroke_caption()

func _update_pack_stroke_caption() -> void:
	if pack_playing and play_strokes != null and stroke_test != null:
		play_strokes.text = "HOLE %d / %d   •   STROKE %d" % [active_index + 1, pack_level_count, stroke_test.shot_count]

func _on_scoring_ball_pocketed(strokes: int) -> void:
	if not pack_playing:
		# In editor playtests the existing scoring behavior remains unchanged.
		return
	call_deferred("_show_pack_score_and_advance", strokes)

func _show_pack_score_and_advance(strokes: int) -> void:
	if not pack_playing or not play_mode:
		return
	var token := pack_run_id
	pack_strokes.append(strokes)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	front_menu.show_hole_complete(active_index + 1, strokes, pack_level_count)
	await get_tree().create_timer(1.55).timeout
	if not pack_playing or pack_run_id != token or not is_inside_tree():
		return
	_end_play()
	if active_index + 1 >= pack_level_count:
		pack_playing = false
		ui_root.visible = false
		front_menu.show_pack_complete(pack_strokes)
		return
	active_index += 1
	course["active_hole"] = active_index
	_start_pack_hole()

func _pause_pack() -> void:
	if not pack_playing or not play_mode:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pack_paused = true
	front_menu.show_pause()
	get_tree().paused = true

func _resume_tree_if_paused() -> void:
	if pack_paused:
		get_tree().paused = false
		pack_paused = false

func _resume_pack() -> void:
	_resume_tree_if_paused()
	front_menu.visible = false
	if play_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _restart_pack_hole() -> void:
	_resume_tree_if_paused()
	pack_run_id += 1
	if play_mode:
		_end_play()
	_start_pack_hole()

func _leave_pack(to_packs: bool) -> void:
	_resume_tree_if_paused()
	pack_run_id += 1
	pack_playing = false
	if play_mode:
		_end_play()
	ui_root.visible = false
	if old_bar_visual != null:
		old_bar_visual.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if to_packs:
		front_menu.show_packs()
	else:
		front_menu.show_main()

func _setup_world() -> void:
	world = Node3D.new()
	world.name = "PlayerCourseWorld"
	add_child(world)
	tile_layer = SourceTilesScript.new()
	tile_layer.name = "AuthenticSourceTiles"
	tile_layer.configure(tile_catalog)
	world.add_child(tile_layer)
	stroke_test = StrokeTestScript.new()
	stroke_test.name = "RealRigidBodyPlaytest"
	world.add_child(stroke_test)
	stroke_test.status_changed.connect(_status)
	stroke_test.goal_scored.connect(_on_scoring_ball_pocketed)
	camera = Camera3D.new()
	camera.name = "CourseCamera"
	camera.current = true
	camera.fov = 48
	add_child(camera)
	_update_camera(0)
	lighting_rig = PoolgotLighting.install(self)
	bar_lighting_rig = PoolgotBarLighting.install(self)
	# The original R48 table's surface shader uses its own optical boost.
	# R41S's correctly PBR-lit F01 cloth needs a practical overhead bounce
	# when the warm bar is active, not a permanent emissive/unshaded floor.
	var modular_fill:=OmniLight3D.new()
	modular_fill.name="R41S_ModularCloth_OverheadDiffuseOnly"
	modular_fill.position=Vector3(0,2.0,0)
	modular_fill.light_color=Color(1.0,0.94,0.84)
	modular_fill.light_energy=1.15
	modular_fill.omni_range=6.0
	modular_fill.light_specular=0.0
	modular_fill.shadow_enabled=false
	modular_fill.visible=false
	(bar_lighting_rig["root"] as Node3D).add_child(modular_fill)
	old_bar_visual = OldBarVisualScript.new()
	add_child(old_bar_visual)
	socket_markers = MeshInstance3D.new()
	socket_markers.name = "VisibleSocketHints"
	world.add_child(socket_markers)
	selection_lines = MeshInstance3D.new()
	selection_lines.name = "EditorSelectionOutline"
	world.add_child(selection_lines)
	grid_lines = MeshInstance3D.new()
	grid_lines.name = "OptionalGrid_NotCourseGeometry"
	world.add_child(grid_lines)
	_build_grid()
	grid_lines.visible = false
	goal_marker = MeshInstance3D.new()
	goal_marker.name = "EditorGoalMarker_NotPocketGeometry"
	var marker_mesh := CylinderMesh.new()
	marker_mesh.top_radius = 0.041
	marker_mesh.bottom_radius = 0.041
	marker_mesh.height = 0.001
	goal_marker.mesh = marker_mesh
	var marker_mat := StandardMaterial3D.new()
	marker_mat.albedo_color = Color(0.98, 0.77, 0.21, 0.50)
	marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	goal_marker.material_override = marker_mat
	world.add_child(goal_marker)
	goal_marker.visible = false

func _build_ui() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	ui_root = Control.new()
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(ui_root)
	var top := _panel(16, 12, -16, 66, true, false)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top.anchor_left = 0.0
	top.anchor_right = 1.0
	top.add_child(top_row)
	_add_label(top_row, "POOLGOT  /  R42A  •  BUILD", 16, true)
	play_button = _button(top_row, "PLAY TEST", _toggle_play)
	_button(top_row, "Undo", _undo)
	_button(top_row, "Redo", _redo)
	_button(top_row, "Check joins", _validate_pressed)
	_button(top_row, "Frame hole [F]", _frame_hole)
	_button(top_row, "New blank", _new_blank_course)
	_button(top_row, "Save", _save_course)
	course_field = LineEdit.new()
	course_field.placeholder_text = "Course name"
	course_field.custom_minimum_size.x = 170
	course_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(course_field)
	left_panel = _panel(16, 82, 352, -16, false, true)
	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_panel.add_child(left_scroll)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 5)
	left_scroll.add_child(left)
	_add_label(left, "BUILD LIBRARY", 15, true)
	_add_label(left, "Select a piece, preview, then click the course", 11, false)
	library_group = OptionButton.new()
	library_group.add_item("MODULAR KIT + NEW DESIGNS • review", 0)
	library_group.add_item("R48 / R49 • original source", 1)
	library_group.add_item("All pieces", 2)
	library_group.item_selected.connect(_group_selected)
	left.add_child(library_group)
	search_field = LineEdit.new()
	search_field.placeholder_text = "Search pieces..."
	search_field.text_changed.connect(_refresh_library)
	left.add_child(search_field)
	library_list = ItemList.new()
	library_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	library_list.custom_minimum_size.y = 150
	library_list.item_selected.connect(_library_selected)
	left.add_child(library_list)
	proposal_image = TextureRect.new()
	proposal_image.custom_minimum_size = Vector2(270, 145)
	proposal_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	proposal_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	left.add_child(proposal_image)
	proposal_description = _add_label(left, "", 10, false)
	proposal_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	socket_hint = _add_label(left, "", 11, true)
	socket_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var lib_actions := GridContainer.new()
	lib_actions.columns=2
	left.add_child(lib_actions)
	_button(lib_actions, "Place [1-8]", _begin_placement)
	_button(lib_actions, "Extend from socket [T]", _attach_piece)
	_button(lib_actions, "Next socket [C]", _cycle_socket)
	_add_label(left, "MODULAR POOL TABLE  /  R48-CUT TILESET", 12, true)
	_button(left, "NEW RESIZABLE BILLIARDS MAP", _new_modular_map)
	_button(left, "AUTO-FIT PERIMETER TO F01", _fit_modular_perimeter)
	_add_label(left, "ELEVATIONS • ramps, bridges, layered tables", 12, true)
	_button(left, "ADD UPPER TABLE PLATFORM (+70 cm)", _add_upper_platform)
	floor_target=OptionButton.new()
	floor_target.tooltip_text="Select which other F01 platform the selected floor should join"
	left.add_child(floor_target)
	_button(left, "CONNECT FLOORS: RAMP OR BRIDGE", _connect_selected_floors)
	_button(left, "LOAD SCULPT + ELEVATION SHOWCASE",func(): _load_builtin("res://Data/layouts/R42A_TwoTierSculpted_RampShowcase.json"))
	_add_label(left, "R01 / B01 are also available as freeform pieces in the library. Select a floor and a target for a real opened-rail connection.", 10, false)
	_button(left, "LOAD CHAMPIONSHIP 18-HOLE COURSE", func(): _open_course_path(FULL_COURSE_PACK))
	var shortrow := HBoxContainer.new()
	left.add_child(shortrow)
	_button(shortrow, "New Hole", _new_hole)
	_button(shortrow, "<", _previous_hole)
	_button(shortrow, ">", _next_hole)
	hole_label = _add_label(left, "Hole 1 / 1", 12, true)
	var hole_details:=HBoxContainer.new()
	left.add_child(hole_details)
	_add_label(hole_details,"Hole",11,false)
	hole_name_edit=LineEdit.new()
	hole_name_edit.custom_minimum_size.x=130
	hole_name_edit.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	hole_name_edit.text_submitted.connect(_hole_name_submitted)
	hole_details.add_child(hole_name_edit)
	_add_label(hole_details,"Par",11,false)
	par_spin=SpinBox.new()
	par_spin.min_value=0;par_spin.max_value=20;par_spin.value=3
	par_spin.custom_minimum_size.x=60
	par_spin.value_changed.connect(_hole_par_changed)
	hole_details.add_child(par_spin)
	var hole_tools:=HBoxContainer.new()
	left.add_child(hole_tools)
	_button(hole_tools,"Copy Hole",_duplicate_hole)
	_button(hole_tools,"Move Hole ←",func(): _move_hole(-1))
	_button(hole_tools,"Move Hole →",func(): _move_hole(1))
	var saved_label := _add_label(left, "SAVED COURSE FILES", 12, true)
	file_choice = OptionButton.new()
	file_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(file_choice)
	_button(left, "Load selected saved course", _load_selected_file)
	var transfer_row := HBoxContainer.new()
	left.add_child(transfer_row)
	_button(transfer_row, "Export JSON", _export_course)
	_button(transfer_row, "Import JSON", _import_course)
	right_panel = _panel(-305, 82, -16, -16, true, true)
	var inspect_scroll := ScrollContainer.new()
	inspect_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inspect_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_child(inspect_scroll)
	var inspector := VBoxContainer.new()
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspect_scroll.add_child(inspector)
	_add_label(inspector, "PIECE INSPECTOR", 15, true)
	inspector_title = _add_label(inspector, "Click a placed tile to select", 12, false)
	for axis in ["x_cm", "y_cm", "z_cm", "yaw_deg"]:
		var item_row := HBoxContainer.new()
		inspector.add_child(item_row)
		var title := _add_label(item_row, axis.replace("_", " "), 11, false)
		title.custom_minimum_size.x = 70
		var field := SpinBox.new()
		field.min_value = -100000
		field.max_value = 100000
		field.step = 0.01 if axis != "yaw_deg" else 1.0
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.value_changed.connect(_inspector_changed.bind(axis))
		item_row.add_child(field)
		axis_edits[axis] = field
	_add_label(inspector, "MODULAR BILLIARDS — real dimensions / repeated PBR", 12, true)
	for size_key in ["length", "width"]:
		var size_row := HBoxContainer.new()
		inspector.add_child(size_row)
		var size_lbl := _add_label(size_row,size_key,11,false)
		size_lbl.custom_minimum_size.x=80
		var size_spin:=SpinBox.new()
		size_spin.min_value=22.0 if size_key=="length" else 25.0
		size_spin.max_value=800.0
		size_spin.step=1.0
		size_spin.suffix=" cm"
		size_spin.value_changed.connect(_module_size_changed.bind(size_key))
		size_row.add_child(size_spin)
		module_size_edits[size_key]=size_spin
	_add_label(inspector, "SHAPE FUNCTIONS • socket ends stay flat", 12, true)
	for shape_key in ["bend_cm", "flare_cm", "camber_cm", "heave_cm"]:
		var shape_row := HBoxContainer.new()
		inspector.add_child(shape_row)
		var shape_title := _add_label(shape_row, shape_key.replace("_cm", ""), 11, false)
		shape_title.custom_minimum_size.x = 70
		var shape_field := SpinBox.new()
		shape_field.min_value = -35.0 if shape_key != "flare_cm" else -30.0
		shape_field.max_value = 55.0
		shape_field.step = 0.5
		shape_field.suffix = " cm"
		shape_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shape_field.value_changed.connect(_warp_changed.bind(shape_key))
		shape_row.add_child(shape_field)
		warp_edits[shape_key] = shape_field
	_add_label(inspector, "TERRAIN SCULPT • select F01 floor first", 12, true)
	sculpt_choice=OptionButton.new()
	for name in ["Select / move (no sculpt)","Raise felt", "Lower / dip", "Smooth slopes", "Flatten to floor level"]:
		sculpt_choice.add_item(name)
	inspector.add_child(sculpt_choice)
	var brush_row:=HBoxContainer.new()
	inspector.add_child(brush_row)
	_add_label(brush_row,"Brush radius",11,false)
	brush_radius=SpinBox.new()
	brush_radius.min_value=8;brush_radius.max_value=90;brush_radius.value=30;brush_radius.step=1;brush_radius.suffix=" cm"
	brush_row.add_child(brush_radius)
	var force_row:=HBoxContainer.new()
	inspector.add_child(force_row)
	_add_label(force_row,"Depth / strength",11,false)
	brush_strength=SpinBox.new()
	brush_strength.min_value=0.5;brush_strength.max_value=22;brush_strength.value=8;brush_strength.step=0.5;brush_strength.suffix=" cm"
	force_row.add_child(brush_strength)
	_button(inspector,"Clear selected floor sculpt",_clear_floor_sculpt)
	_add_label(inspector, "Click or drag on the selected F01 to sculpt. Edge & pocket mouths fade back to flat so physical joins stay level. Undo/redo and save/load preserve strokes.", 10, false)
	_add_label(inspector, "R01 RAMP • endpoint height relative to entrance", 12, true)
	var rise_row:=HBoxContainer.new()
	inspector.add_child(rise_row)
	_add_label(rise_row,"Elevation rise",11,false)
	elevation_rise=SpinBox.new()
	elevation_rise.min_value=-180;elevation_rise.max_value=180;elevation_rise.value=60;elevation_rise.step=1;elevation_rise.suffix=" cm"
	elevation_rise.value_changed.connect(_elevation_changed)
	rise_row.add_child(elevation_rise)
	_add_label(inspector, "RAMP PATH • ONE TILE → LOOP", 12, true)
	ramp_toggle = CheckButton.new()
	ramp_toggle.text = "Enable 3D path / curve this ramp"
	ramp_toggle.toggled.connect(_ramp_enabled)
	inspector.add_child(ramp_toggle)
	for spec in [
		["front_curve_deg","Frontside curve",-360.0,360.0,1.0,"°"],
		["side_curve_deg","Side curve",-180.0,180.0,1.0,"°"],
		["radius_cm","Loop radius",85.0,300.0,1.0," cm"],
		["entry_cm","Entry runway",45.0,260.0,1.0," cm"],
		["exit_cm","Exit runway",45.0,260.0,1.0," cm"],
		["camber_deg","Camber",-65.0,65.0,1.0,"°"],
		["flare_cm","Middle flare",-32.0,32.0,1.0," cm"],
		["loop_offset_cm","Loop lateral offset",0.0,400.0,1.0," cm"]]:
		var row := HBoxContainer.new()
		inspector.add_child(row)
		var title := _add_label(row,str(spec[1]),11,false)
		title.custom_minimum_size.x = 107
		var spinner := SpinBox.new()
		spinner.min_value = float(spec[2]); spinner.max_value = float(spec[3]); spinner.step = float(spec[4])
		spinner.suffix = str(spec[5]); spinner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spinner.value_changed.connect(_ramp_changed.bind(str(spec[0])))
		row.add_child(spinner)
		ramp_edits[str(spec[0])] = spinner
	_button(inspector,"Set frontside to 360° (full loop)",_ramp_full_loop)
	_add_label(inspector,"360° brings the outlet flat. Lateral offset separates entrance/exit; side curve turns the path. Partial pitch cannot snap to flat.",10,false)
	_add_label(inspector, "JUNCTION • same track, optional 3rd socket", 12, true)
	branch_toggle = CheckButton.new()
	branch_toggle.text = "Enable curved T branch"
	branch_toggle.toggled.connect(_branch_enabled)
	inspector.add_child(branch_toggle)
	_add_label(inspector, "RAIL OPENING • changes real guard + collision", 12, true)
	opening_toggle = CheckButton.new()
	opening_toggle.text = "Cut rail opening"
	opening_toggle.toggled.connect(_opening_enabled)
	inspector.add_child(opening_toggle)
	var gap_side_row := HBoxContainer.new()
	inspector.add_child(gap_side_row)
	_add_label(gap_side_row, "Side", 11, false)
	opening_side = OptionButton.new()
	for name in ["left","right","both","bottom","all"]:
		opening_side.add_item(name)
	opening_side.item_selected.connect(_opening_side_changed)
	gap_side_row.add_child(opening_side)
	for key in ["start_pct","end_pct"]:
		var row := HBoxContainer.new()
		inspector.add_child(row)
		var lbl := _add_label(row, key.replace("_pct", ""),11,false)
		lbl.custom_minimum_size.x = 65
		var spin := SpinBox.new()
		spin.min_value = 12
		spin.max_value = 88
		spin.step = 1
		spin.suffix = "%"
		spin.value_changed.connect(_opening_range_changed.bind(key))
		row.add_child(spin)
		opening_edits[key] = spin
	_add_label(inspector, "POCKET • removes surface and adds physical well", 12, true)
	pocket_toggle = CheckButton.new()
	pocket_toggle.text = "Cut a scoring pocket"
	pocket_toggle.toggled.connect(_pocket_enabled)
	inspector.add_child(pocket_toggle)
	for key in ["x_cm","y_cm"]:
		var row := HBoxContainer.new()
		inspector.add_child(row)
		var lbl := _add_label(row, key.replace("_cm", ""),11,false)
		lbl.custom_minimum_size.x = 65
		var spin := SpinBox.new()
		spin.min_value = -250
		spin.max_value = 300
		spin.step = 1
		spin.suffix = "cm"
		spin.value_changed.connect(_pocket_position_changed.bind(key))
		row.add_child(spin)
		pocket_edits[key] = spin
	var move_row := HBoxContainer.new()
	inspector.add_child(move_row)
	_button(move_row, "Rotate 90°", _rotate_selected)
	_button(move_row, "Duplicate", _duplicate_selected)
	_add_label(inspector, "GROUPS • Shift+click selects multiple standalone pieces", 10, true)
	var group_row:=HBoxContainer.new()
	inspector.add_child(group_row)
	_button(group_row,"Group selected",_group_selection)
	_button(group_row,"Ungroup",_ungroup_selection)
	_button(inspector,"Duplicate selected object group",_duplicate_group)
	_button(inspector,"Rotate selected group 90°",_rotate_group)
	_button(inspector, "Disconnect selected tile's socket links", _disconnect_selected)
	_button(inspector, "Delete selected tile", _delete_selected)
	_button(inspector, "Set selected pocket as GOAL", _assign_goal)
	_button(inspector, "Move cue-ball START to cursor", _move_start)
	_button(inspector, "Move score-ball START to cursor", _move_score_start)
	_add_label(inspector, "R07: all source socket rings pinned; full rail/collision and pocket topology regenerated", 10, false)
	snap_toggle = CheckButton.new()
	snap_toggle.text = "1 cm grid snap (off by default)"
	snap_toggle.toggled.connect(func(is_on: bool): snap_to_centimeter = is_on)
	inspector.add_child(snap_toggle)
	var grid_check := CheckButton.new()
	grid_check.text = "Show construction grid (G)"
	grid_check.toggled.connect(func(is_on: bool): grid_visible = is_on; grid_lines.visible = is_on and not play_mode)
	inspector.add_child(grid_check)
	info_label = _add_label(inspector, "", 12, false)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var footer := PanelContainer.new()
	footer.anchor_left = 0.225
	footer.anchor_right = 0.79
	footer.anchor_top = 1
	footer.anchor_bottom = 1
	footer.offset_top = -52
	footer.offset_bottom = -12
	footer.add_theme_stylebox_override("panel", _style())
	ui_root.add_child(footer)
	status_label = _add_label(footer, "", 12, false)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A player-facing bottom construction belt: never requires opening the Godot editor.
	var quick_background := PanelContainer.new()
	quick_background.anchor_left = 0.25
	quick_background.anchor_right = 0.75
	quick_background.anchor_top = 1
	quick_background.anchor_bottom = 1
	quick_background.offset_top = -118
	quick_background.offset_bottom = -60
	quick_background.add_theme_stylebox_override("panel", _style())
	ui_root.add_child(quick_background)
	quickbar = HBoxContainer.new()
	quickbar.alignment = BoxContainer.ALIGNMENT_CENTER
	quickbar.add_theme_constant_override("separation", 3)
	quick_background.add_child(quickbar)
	_refresh_library("")
	_refresh_quickbar()

func _build_play_hud() -> void:
	play_layer = CanvasLayer.new()
	play_layer.name = "R32_PlayHUD_NotEditorUI"
	play_layer.layer = 4
	add_child(play_layer)
	play_ui = Control.new()
	play_ui.name = "GolfStylePlayingHUD"
	play_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	play_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_layer.add_child(play_ui)
	var top_left := PanelContainer.new()
	top_left.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top_left.offset_left = 24
	top_left.offset_top = 22
	top_left.offset_right = 290
	top_left.offset_bottom = 104
	top_left.add_theme_stylebox_override("panel", _style())
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_ui.add_child(top_left)
	var layout := VBoxContainer.new()
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(layout)
	play_strokes = _add_label(layout, "STROKE 0  •  TWO BALLS", 16, true)
	_add_label(layout, "Pocket the RED scoring ball", 12, false)
	var bottom := PanelContainer.new()
	bottom.anchor_left = 0.0
	bottom.anchor_right = 0.0
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = 24
	bottom.offset_right = 396
	bottom.offset_top = -146
	bottom.offset_bottom = -18
	bottom.add_theme_stylebox_override("panel", _style())
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_ui.add_child(bottom)
	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 5)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(bars)
	play_status = _add_label(bars, "Pull back with left click • Release to shoot", 11, true)
	play_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	play_power_bar = ProgressBar.new()
	play_power_bar.max_value = 100
	play_power_bar.show_percentage = false
	play_power_bar.custom_minimum_size.y = 13
	play_power_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.add_child(play_power_bar)
	_add_label(bars, "POWER • A/D steer • S brake • W boost", 10, false)
	play_boost_bar = ProgressBar.new()
	play_boost_bar.max_value = 100
	play_boost_bar.value = 100
	play_boost_bar.show_percentage = false
	play_boost_bar.custom_minimum_size.y = 7
	play_boost_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.add_child(play_boost_bar)
	play_aim_dot = Label.new()
	play_aim_dot.text = "+"
	play_aim_dot.add_theme_font_size_override("font_size", 22)
	play_aim_dot.add_theme_color_override("font_color", Color(0.98, 0.98, 0.88, 0.8))
	play_aim_dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	play_aim_dot.offset_left = -8
	play_aim_dot.offset_top = -12
	play_aim_dot.offset_right = 14
	play_aim_dot.offset_bottom = 14
	play_aim_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_ui.add_child(play_aim_dot)
	play_layer.visible = false

func _panel(left: float, top: float, right: float, bottom: float, align_right: bool, stretch_down: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0 if align_right else 0.0
	panel.anchor_right = 1.0 if align_right else 0.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0 if stretch_down else 0.0
	panel.offset_left = left
	panel.offset_right = right
	panel.offset_top = top
	panel.offset_bottom = bottom
	panel.add_theme_stylebox_override("panel", _style())
	ui_root.add_child(panel)
	return panel

func _style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.045, 0.062, 0.085, 0.93)
	s.border_color = Color(0.22, 0.32, 0.39, 0.95)
	s.set_border_width_all(1)
	s.set_corner_radius_all(8)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s

func _add_label(parent: Node, label_text: String, pt: int, strong: bool) -> Label:
	var label := Label.new()
	label.text = label_text
	if pt <= 10:
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", pt)
	label.add_theme_color_override("font_color", Color(0.97, 0.97, 0.97) if strong else Color(0.74, 0.84, 0.90))
	parent.add_child(label)
	return label

func _button(parent: Node, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _group_selected(index: int) -> void:
	show_proposals = index == 0
	library_asset_id = ""
	_refresh_library("")
	_refresh_quickbar()

func _visible_library_ids() -> Array[String]:
	var found: Array[String] = []
	for id in catalog_order:
		var record: Dictionary = tile_catalog.get(id, {})
		var proposal: bool = record.get("approval_status", "") in ["PENDING_INDIVIDUAL_APPROVAL","FUNCTIONAL_REVIEW_PENDING"]
		if library_group != null and library_group.selected == 0 and not proposal:
			continue
		if library_group != null and library_group.selected == 1 and proposal:
			continue
		found.append(id)
	return found

func _refresh_library(_filter: String = "") -> void:
	if library_list == null:
		return
	library_list.clear()
	var search: String = search_field.text.to_lower().strip_edges() if search_field != null else ""
	for id in _visible_library_ids():
		var info: Dictionary = tile_catalog.get(id, {})
		var title: String = str(info.get("display", id))
		if search != "" and not (title.to_lower().contains(search) or id.to_lower().contains(search)):
			continue
		var idx: int = library_list.item_count
		library_list.add_item(title)
		library_list.set_item_metadata(idx, id)
		if id == library_asset_id:
			library_list.select(idx)
	if library_list.item_count > 0 and (library_asset_id == "" or library_list.get_selected_items().is_empty()):
		library_list.select(0)
		library_asset_id = str(library_list.get_item_metadata(0))
	_update_design_card()

func _library_selected(index: int) -> void:
	library_asset_id = str(library_list.get_item_metadata(index))
	_update_design_card()
	if place_mode:
		pending_attach_record.clear()
		_make_ghost()

func _update_design_card() -> void:
	if proposal_image == null:
		return
	var d: Dictionary = tile_catalog.get(library_asset_id, {})
	if ModularKit.is_module(library_asset_id):
		proposal_image.texture=null
		proposal_image.visible=false
		proposal_description.text="R42B SOURCE TABLE KIT: R48 carved walnut and real corner/side pockets, R49 sculpted bends. S01 repeats unscaled source profile. F01/R01/B01 remain editable physical surfaces. Visual approval pending."
	elif d.get("approval_status", "") == "PENDING_INDIVIDUAL_APPROVAL":
		var preview: String = "res://DesignReview/Previews/MaterialsR06/%s_R06_PBR_iso.png" % library_asset_id
		if library_asset_id == "PGF_Track210":
			preview = "res://DesignReview/Previews/MaterialsR06/PGP_06_ForkT_R06_PBR_iso.png"
		# The lightweight distribution does not contain older generated preview images.
		# Missing review art is not a gameplay resource or an engine error.
		proposal_image.texture = load(preview) if ResourceLoader.exists(preview) else null
		proposal_image.visible = proposal_image.texture != null
		proposal_description.text = ("FUNCTIONAL BASE — preview shows its optional T state, not default straight run  |  " if library_asset_id=="PGF_Track210" else "CURVED T GEOMETRY APPROVED / NEW SOCKET CUT PENDING  |  " if str(d.get("geometry_review", "")).begins_with("APPROVED") else "DESIGN LIKED / NEW SOCKET CUT PENDING  |  ") + str(d.get("description", ""))
	else:
		proposal_image.texture = null
		proposal_image.visible = false
		proposal_description.text = "ORIGINAL SOURCE  |  The R48/R49 shape is unchanged."
	_refresh_socket_label()

func _refresh_socket_label() -> void:
	if socket_hint == null:
		return
	var d: Dictionary = tile_catalog.get(library_asset_id, {})
	var sockets: Dictionary = d.get("sockets", {})
	var titles: Array[String] = []
	for k in sockets.keys():
		titles.append(str(k) + ": " + str(sockets[k].get("profile", "unknown")))
	socket_hint.text = "Connectors: " + ("none" if titles.is_empty() else " / ".join(PackedStringArray(titles)))

func _refresh_quickbar() -> void:
	if quickbar == null:
		return
	for child in quickbar.get_children():
		child.queue_free()
	var ids := _visible_library_ids()
	for i in range(mini(8, ids.size())):
		var id: String = ids[i]
		var tile: Dictionary = tile_catalog[id]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(62, 40)
		var short_name: String = str(tile.get("kind", "Tile"))
		btn.text = "%d\n%s" % [i + 1, short_name.substr(0, 9)]
		btn.tooltip_text = str(tile.get("display", id)) + " — click to pick up a placement ghost"
		btn.pressed.connect(_hotbar_select.bind(id))
		quickbar.add_child(btn)

func _hotbar_select(id: String) -> void:
	library_asset_id = id
	for index in range(library_list.item_count):
		if str(library_list.get_item_metadata(index)) == id:
			library_list.select(index)
	_update_design_card()
	_begin_placement()

func _load_builtin(path: String) -> void:
	if play_mode:
		_end_play()
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		_status("Could not open preset: " + path)
		return
	course = {"format": "PoolgotCourse/v1", "name": str(parsed.get("name", "Untitled")), "next_id": 100, "holes": [parsed], "active_hole": 0, "origin": "source R48/R49 R50 unmodified catalog"}
	var hole: Dictionary = _hole()
	var q_start: Dictionary = hole.get("start", {"x_cm": 0, "y_cm": 0, "z_cm": 0})
	if hole.get("score_start", null) == null:
		hole["score_start"] = {"x_cm": float(q_start.get("x_cm", 0)), "y_cm": float(q_start.get("y_cm", 0)) + 18.0, "z_cm": float(q_start.get("z_cm", 0))}
	if bool(hole.get("source_table_reassembly", false)) and (hole.get("goal_piece_id", null) == null or str(hole.get("goal_piece_id", "")) == ""):
		# R48 old preset may omit the score goal, but R10 editor-built preset has
		# its own generated IDs. Match by asset instead of hardcoding any ID.
		for part in hole.get("pieces",[]):
			if str(part.get("asset_id", "")) == "PB48_North_Center_SidePocket":
				hole["goal_piece_id"] = str(part["id"])
				break
	active_index = 0
	undo_stack.clear()
	redo_stack.clear()
	selected_piece_id = ""
	place_mode = false
	_remove_ghost()
	_rebuild()
	_frame_hole()
	_status("Loaded construction preset: " + str(course["name"]) + ("  [UNAPPROVED PROTOTYPE GEOMETRY]" if _hole_has_prototype() else ""))

func _hole() -> Dictionary:
	return course["holes"][active_index]

func _pieces() -> Array:
	return _hole()["pieces"]

func _find_piece(id: String) -> Dictionary:
	for item in _pieces():
		if str(item["id"]) == id:
			return item
	return {}

func _rebuild() -> void:
	if bool(_hole().get("table_assembly_mode", false)):
		_hole()["source_table_reassembly"] = StandardTable.is_complete(_pieces())
	tile_layer.build_layout(_pieces())
	if not lighting_rig.is_empty():
		PoolgotLighting.move_to(lighting_rig, cam_focus)
		PoolgotLighting.refresh_after_geometry_edit(lighting_rig)
	_refresh_selection()
	_update_goal_marker()
	_refresh_floor_targets()
	if course_field != null:
		course_field.text = str(course.get("name", "Untitled"))
	if hole_label != null:
		hole_label.text = "Hole %d / %d" % [active_index + 1, course["holes"].size()]
	if hole_name_edit!=null:hole_name_edit.set_text(str(_hole().get("name","Hole %d" % (active_index+1))))
	if par_spin!=null:par_spin.set_value_no_signal(float(_hole().get("par",3)))

func _next_id() -> String:
	var serial: int = int(course.get("next_id", 1))
	course["next_id"] = serial + 1
	return "placed_%04d" % serial

func _history() -> void:
	undo_stack.append(JSON.stringify(course))
	if undo_stack.size() > 100:
		undo_stack.pop_front()
	redo_stack.clear()

func _undo() -> void:
	if play_mode or undo_stack.is_empty():
		return
	redo_stack.append(JSON.stringify(course))
	course = JSON.parse_string(undo_stack.pop_back())
	active_index = clampi(int(course.get("active_hole", 0)), 0, course["holes"].size() - 1)
	_rebuild()

func _redo() -> void:
	if play_mode or redo_stack.is_empty():
		return
	undo_stack.append(JSON.stringify(course))
	course = JSON.parse_string(redo_stack.pop_back())
	active_index = clampi(int(course.get("active_hole", 0)), 0, course["holes"].size() - 1)
	_rebuild()

func _begin_placement() -> void:
	if play_mode or library_asset_id == "":
		return
	if library_asset_id == "PGF_R48_FormedTable" and not _pieces().is_empty():
		_status("The source-formed table occupies its own hole. Start a blank hole before placing it.")
		return
	pending_attach_record.clear()
	pending_socket_from = ""
	pending_socket_to = ""
	if bool(_hole().get("table_assembly_mode",false)):
		if not library_asset_id.begins_with("PB48_"):
			_status("Standard table construction accepts original R48 sections only")
			return
		var next: Dictionary = StandardTable.place_part(_pieces(),library_asset_id,"preview")
		if next.has("error"):
			_status(str(next["error"]))
			return
		pending_attach_record = next
	place_mode = true
	_make_ghost()
	_status("Source-cut preview: click to confirm the EXACT original R48 position." if bool(_hole().get("table_assembly_mode",false)) else "Free placement: %s. Left-click to place; Esc cancels. R rotates." % library_asset_id)

func _disable_preview_collisions(node:Node) -> void:
	# Ghosts are editor-only, never blockers in the actual ball physics world.
	if node is CollisionObject3D:(node as CollisionObject3D).collision_layer=0
	if node is CollisionShape3D:(node as CollisionShape3D).disabled=true
	for child in node.get_children():_disable_preview_collisions(child)

func _make_ghost() -> void:
	_remove_ghost()
	var info: Dictionary = tile_catalog.get(library_asset_id, {})
	if info.is_empty():
		return
	ghost_root = Node3D.new()
	ghost_root.name = "ActualMeshGhost_NotCommitted"
	world.add_child(ghost_root)
	var axis := Node3D.new()
	axis.rotation.x = -PI / 2.0
	ghost_root.add_child(axis)
	if ModularKit.is_module(library_asset_id):
		var demo:Node3D
		if library_asset_id in ["S01","P01","P02","iP01","iC01","oC01"]:
			# The in-game placement ghost must show the ORIGINAL source sculpt,
			# not the obsolete procedural box wall and cylindrical pocket.
			demo=Node3D.new()
			ghost_root.add_child(demo)
			if not tile_layer.r42b_original_builder.build(tile_layer,{"asset_id":library_asset_id,"size_cm":{"length":100.0}},demo):
				push_error("R42B source preview failed: "+library_asset_id)
			_disable_preview_collisions(demo)
		else:
			var mats:Dictionary={"felt":tile_layer._modular_felt_material(),"walnut":tile_layer._r35_world_material("wood"),"metal":tile_layer._r35_world_material("metal"),"rubber":tile_layer._candidate_material("rubber"),"well":tile_layer._r35_world_material("metal")}
			demo=ModularKit.create({"asset_id":library_asset_id,"x_cm":0,"y_cm":0,"yaw_deg":0},mats,[],false)
			ghost_root.add_child(demo)
		_override_preview_meshes(demo)
	elif library_asset_id=="PGF_R48_FormedTable":
		# Preview the REAL 15 original source meshes as one model; this is not a
		# flat box placeholder. Ghost has no collision and is not yet in physics.
		for src in StandardTable.source_parts():
			var src_info: Dictionary = tile_catalog.get(str(src["asset_id"]),{})
			var sub_anchor := Node3D.new()
			sub_anchor.position = tile_layer.to_world(float(src["x_cm"]),float(src["y_cm"]),float(src.get("z_cm",0)))
			ghost_root.add_child(sub_anchor)
			var sub_axis := Node3D.new()
			sub_axis.rotation.x = -PI/2.0
			sub_anchor.add_child(sub_axis)
			var part_scene: PackedScene = load(tile_layer.resource_path(src_info,"visual_path")) as PackedScene
			if part_scene != null:
				var preview: Node = part_scene.instantiate()
				sub_axis.add_child(preview)
				_override_preview_meshes(preview)
	elif library_asset_id=="PGF_Track210":
		var mats: Dictionary = {}
		for role in ["walnut","felt","rubber","brass","well"]:
			mats[role] = tile_layer._candidate_material("rubber" if role=="well" else role)
		var mesh: Dictionary = ProceduralTileScript.new().build(info,{"asset_id":library_asset_id},mats)
		var new_model: Node3D = mesh["visual"]
		axis.add_child(new_model)
		_override_preview_meshes(new_model)
	else:
		var scene: PackedScene = load(tile_layer.resource_path(info, "visual_path"))
		if scene != null:
			var model := scene.instantiate()
			axis.add_child(model)
			_override_preview_meshes(model)
	_update_ghost()

func _override_preview_meshes(parent: Node) -> void:
	if parent is MeshInstance3D:
		var mesh_item: MeshInstance3D = parent
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(0.22, 0.94, 0.82, 0.42)
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mesh_item.material_override = material
	for child in parent.get_children():
		_override_preview_meshes(child)

func _update_ghost() -> void:
	if ghost_root == null:
		return
	if not pending_attach_record.is_empty():
		ghost_root.position = tile_layer.to_world(float(pending_attach_record.get("x_cm", 0)), float(pending_attach_record.get("y_cm", 0)), float(pending_attach_record.get("z_cm", 0)))
		ghost_root.rotation.y = deg_to_rad(float(pending_attach_record.get("yaw_deg", 0)))
	else:
		ghost_root.position = Vector3(pointer_world.x,float(_find_piece(selected_piece_id).get("z_cm",0.0))*0.01 if selected_piece_id!="" and ModularKit.is_module(library_asset_id) else 0.0,pointer_world.z)
		ghost_root.rotation.y = deg_to_rad(yaw_for_new_piece)

func _remove_ghost() -> void:
	if ghost_root != null:
		ghost_root.queue_free()
		ghost_root = null

func _place_selected_asset() -> void:
	if library_asset_id == "" or play_mode:
		return
	if library_asset_id == "PGF_R48_FormedTable" and not _pieces().is_empty():
		_status("The single formed table occupies a complete hole; use an empty hole.")
		return
	if bool(_hole().get("table_assembly_mode", false)):
		if library_asset_id.begins_with("PB48_"):
			_place_standard_part(library_asset_id)
		else:
			_status("Standard-table assembly uses the 15 original R48 sections only. Start a blank course for freeform modules.")
		return
	_history()
	var was_attach := not pending_attach_record.is_empty()
	var parent_id: String = selected_piece_id
	var record: Dictionary = {}
	if was_attach:
		record = pending_attach_record.duplicate(true)
	else:
		var x_cm: float = pointer_world.x * 100
		var y_cm: float = -pointer_world.z * 100
		if snap_to_centimeter:
			x_cm = roundf(x_cm)
			y_cm = roundf(y_cm)
		record = {"x_cm": x_cm, "y_cm": y_cm, "z_cm": float(_find_piece(selected_piece_id).get("z_cm",0.0)) if ModularKit.is_module(library_asset_id) and selected_piece_id!="" else 0.0, "yaw_deg": yaw_for_new_piece}
	record["id"] = _next_id()
	record["asset_id"] = library_asset_id
	_pieces().append(record)
	if was_attach:
		_hole()["links"].append({"from_id":parent_id,"from_socket":pending_socket_from,"to_id":record["id"],"to_socket":pending_socket_to})
	if library_asset_id == "PGF_R48_FormedTable" or ModularKit.is_module(library_asset_id):
		if bool(tile_catalog.get(library_asset_id,{}).get("pocket",false)) and str(_hole().get("goal_piece_id",""))=="":
			_hole()["goal_piece_id"]=str(record["id"])
		_rebuild()
	else:
		tile_layer.add_piece(record)
	selected_piece_id = str(record["id"])
	pending_attach_record.clear()
	pending_socket_from = ""
	pending_socket_to = ""
	if was_attach:
		place_mode = false
		_remove_ghost()
	_refresh_selection()
	_status(("PLACED REVIEW-ONLY DESIGN %s (not approved)." if _hole_has_prototype() else "Placed original source %s. Check ends/caps.") % library_asset_id)

func _socket_occupied(piece_id: String, socket_name: String) -> bool:
	for link in _hole().get("links", []):
		if str(link.get("from_id", "")) == piece_id and str(link.get("from_socket", "")) == socket_name:
			return true
		if str(link.get("to_id", "")) == piece_id and str(link.get("to_socket", "")) == socket_name:
			return true
	return false

func _piece_is_linked(piece_id: String) -> bool:
	for link in _hole().get("links", []):
		if str(link.get("from_id", "")) == piece_id or str(link.get("to_id", "")) == piece_id:
			return true
	return false

func _outward_socket_angle(socket: Dictionary, port: String) -> float:
	return wrapf(float(socket.get("yaw_deg", 0.0)) + (180.0 if port == "in" else 0.0), -180.0, 180.0)

func _linked_sockets_match(link: Dictionary, before: Dictionary, after: Dictionary) -> bool:
	var from_name: String = str(link.get("from_socket", ""))
	var to_name: String = str(link.get("to_socket", ""))
	var a: Dictionary = tile_layer.socket_in_world(before, from_name)
	var b: Dictionary = tile_layer.socket_in_world(after, to_name)
	if a.is_empty() or b.is_empty() or a.get("profile") != b.get("profile"):
		return false
	if (a["xy_cm"] as Vector2).distance_to(b["xy_cm"] as Vector2) > 0.05:
		return false
	if absf(float(a.get("z_cm",0.0)) - float(b.get("z_cm",0.0))) > 0.05:
		return false
	if absf(float(a.get("pitch_deg",0.0))) > 0.05 or absf(float(b.get("pitch_deg",0.0))) > 0.05:
		return false
	var delta: float = wrapf(_outward_socket_angle(a,from_name) - _outward_socket_angle(b,to_name), -180.0, 180.0)
	return absf(absf(delta) - 180.0) <= 0.05

func _possible_attaches(from_piece: Dictionary, next_asset_id: String) -> Array:
	var options: Array = []
	var current: Dictionary = tile_catalog.get(str(from_piece.get("asset_id", "")), {})
	var source_sockets: Dictionary = tile_layer.record_sockets(from_piece)
	var future: Dictionary = tile_catalog.get(next_asset_id, {})
	for source_socket in source_sockets.keys():
		if _socket_occupied(str(from_piece["id"]), str(source_socket)):
			continue
		for dest_socket in future.get("sockets", {}).keys():
			var src: Dictionary = source_sockets[source_socket]
			var dest: Dictionary = future["sockets"][dest_socket]
			if str(src.get("profile", "")) != str(dest.get("profile", "")):
				continue
			var computed: Dictionary = tile_layer.attach_transform(from_piece,next_asset_id,str(source_socket),str(dest_socket))
			if computed.has("error"):
				continue
			options.append({"from_socket":str(source_socket),"to_socket":str(dest_socket),"transform":computed})
	return options

func _cycle_socket() -> void:
	socket_choice_index += 1
	_refresh_selection()
	if not pending_attach_record.is_empty():
		_attach_piece()
	else:
		_status("Socket choice %d. Use Extend from socket to preview an attachment." % (socket_choice_index+1))

func _attach_piece() -> void:
	if play_mode or selected_piece_id == "" or library_asset_id == "":
		_status("Select a placed tile, choose a compatible tile in the library, then Extend from socket.")
		return
	var base: Dictionary = _find_piece(selected_piece_id)
	if base.is_empty():
		return
	var options: Array = _possible_attaches(base, library_asset_id)
	if options.is_empty():
		_status("No matching UNCONSUMED socket. Rail types, widths and turns must match; no fake auto-join.")
		return
	var next: Dictionary = options[socket_choice_index % options.size()]
	pending_attach_record = next["transform"].duplicate(true)
	pending_socket_from = str(next["from_socket"])
	pending_socket_to = str(next["to_socket"])
	place_mode = true
	_make_ghost()
	_status("ATTACH PREVIEW %s -> %s: click anywhere in the 3D view to confirm, C changes port, Esc cancels. Heights and tangent pre-aligned." % [pending_socket_from, pending_socket_to])

func _snap_dragged_to_socket() -> void:
	var moved: Dictionary = _find_piece(selected_piece_id)
	if moved.is_empty():
		return
	var best: Dictionary = {}
	var closest_cm := 12.0
	if _piece_is_linked(selected_piece_id):
		_status("Disconnect this piece before moving or re-snapping it; existing joins are protected.")
		return
	for neighbor in _pieces():
		if str(neighbor["id"]) == selected_piece_id:
			continue
		for option in _possible_attaches(neighbor, str(moved["asset_id"])):
			if _socket_occupied(selected_piece_id, str(option["to_socket"])):
				continue
			var proposed: Dictionary = option["transform"]
			var d := Vector2(float(proposed["x_cm"])-float(moved["x_cm"]), float(proposed["y_cm"])-float(moved["y_cm"])).length()
			var angle := absf(wrapf(float(proposed["yaw_deg"])-float(moved["yaw_deg"]),-180,180))
			if d < closest_cm and angle < 12.0 and absf(float(proposed["z_cm"])-float(moved["z_cm"])) < 2.0:
				closest_cm = d
				best = {"proposed":proposed,"from_id":str(neighbor["id"]),"from_socket":option["from_socket"],"to_socket":option["to_socket"]}
	if best.is_empty():
		return
	for key in ["x_cm","y_cm","z_cm","yaw_deg"]:
		moved[key] = best["proposed"][key]
	tile_layer.move_piece(moved)
	_hole()["links"].append({"from_id":best["from_id"],"from_socket":best["from_socket"],"to_id":selected_piece_id,"to_socket":best["to_socket"]})
	_refresh_selection()
	_status("Magnetic typed-socket join to %s; z and tangent matched." % best["from_id"])

func _disconnect_selected() -> void:
	if play_mode or selected_piece_id == "" or not _piece_is_linked(selected_piece_id):
		_status("Select a tile with at least one socket link to disconnect.")
		return
	_history()
	var keep: Array = []
	for link in _hole().get("links", []):
		if str(link.get("from_id", "")) != selected_piece_id and str(link.get("to_id", "")) != selected_piece_id:
			keep.append(link)
	_hole()["links"] = keep
	_refresh_selection()
	_status("Links disconnected without moving the geometry. You can now reshape, move or rotate the selected tile.")

func _group_members() -> Array:
	var selected:Dictionary=_find_piece(selected_piece_id)
	if selected.is_empty():return []
	var id:String=str(selected.get("group_id",""))
	var result:Array=[]
	if id!="":
		for rec in _pieces():
			if str(rec.get("group_id",""))==id:result.append(rec)
	else:
		for rec in _pieces():
			if str(rec.get("id","")) in multi_selected_ids:result.append(rec)
		if result.is_empty():result.append(selected)
	return result

func _group_piece_safe(rec:Dictionary) -> bool:
	var id:String=str(rec.get("id",""))
	if id.begins_with("perim_") or id.begins_with("floorrail_"):return false
	if bool(rec.get("perimeter_managed",false)) or str(rec.get("platform_from",""))!="":return false
	if _piece_is_linked(id):return false
	for part in _pieces():
		if str(part.get("platform_from",""))==id or str(part.get("platform_to",""))==id:return false
	return true

func _group_selection() -> void:
	if play_mode:return
	var members:Array=_group_members()
	if members.size()<2:
		_status("Shift+click two or more standalone pieces to group them")
		return
	for rec in members:
		if not _group_piece_safe(rec):
			_status("This piece is part of a protected table perimeter or connection; grouped transforms would break its real joins")
			return
	_history()
	var new_group_id:String="grp_"+_next_id()
	for rec in members:rec["group_id"]=new_group_id
	_refresh_selection()
	_status("Grouped %d objects. Move or rotate their inspector pivot to transform them together" % members.size())

func _ungroup_selection() -> void:
	if play_mode:return
	var members:Array=_group_members()
	if members.is_empty():return
	_history()
	for rec in members:rec.erase("group_id")
	multi_selected_ids.clear()
	_refresh_selection()
	_status("Objects ungrouped; all visible geometry and collision preserved")

func _group_transform(field:String,value:float) -> bool:
	var selected:Dictionary=_find_piece(selected_piece_id)
	if selected.is_empty() or str(selected.get("group_id",""))=="":return false
	var members:Array=_group_members()
	if members.size()<2:return false
	for rec in members:
		if not _group_piece_safe(rec):
			_status("Group includes a protected connection; break the group before moving it")
			return true
	var previous:float=float(selected.get(field,0))
	var delta:float=value-previous
	if absf(delta)<0.0001:return true
	_history()
	var pivot:Vector2=Vector2(float(selected.get("x_cm",0)),float(selected.get("y_cm",0)))
	for rec in members:
		if field=="yaw_deg":
			var position:Vector2=Vector2(float(rec.get("x_cm",0)),float(rec.get("y_cm",0)))
			position=pivot+(position-pivot).rotated(deg_to_rad(delta))
			rec["x_cm"]=position.x;rec["y_cm"]=position.y
			rec["yaw_deg"]=wrapf(float(rec.get("yaw_deg",0))+delta,-180,180)
		else:
			rec[field]=float(rec.get(field,0))+delta
	_rebuild()
	_status("Moved/rotated %d grouped pieces with real collision geometry" % members.size())
	return true

func _rotate_group() -> void:
	if play_mode:return
	var rec:Dictionary=_find_piece(selected_piece_id)
	if rec.is_empty():return
	if not _group_transform("yaw_deg",float(rec.get("yaw_deg",0))+90.0):
		_rotate_selected()

func _duplicate_group() -> void:
	if play_mode:return
	var members:Array=_group_members()
	if members.size()<2:
		_duplicate_selected();return
	for rec in members:
		if not _group_piece_safe(rec):
			_status("Cannot duplicate protected perimeter sections or connected surfaces as an independent group")
			return
	_history()
	var newid:String="grp_"+_next_id()
	var new_selection:String=""
	for rec in members:
		var copy:Dictionary=rec.duplicate(true)
		copy["id"]=_next_id()
		copy["group_id"]=newid
		copy["x_cm"]=float(copy.get("x_cm",0))+35.0
		copy["y_cm"]=float(copy.get("y_cm",0))+35.0
		_pieces().append(copy)
		new_selection=str(copy["id"])
	selected_piece_id=new_selection
	_rebuild()
	_status("Duplicated %d grouped pieces, including editable properties and real physics" % members.size())

func _rotate_selected() -> void:
	var record: Dictionary = _find_piece(selected_piece_id)
	if record.is_empty() or play_mode:
		return
	if _piece_is_linked(selected_piece_id):
		_status("Cannot rotate a linked tile independently. Disconnect it first.")
		return
	_history()
	record["yaw_deg"] = wrapf(float(record["yaw_deg"]) + 90, -180, 180)
	if str(record.get("asset_id", "")).begins_with("PB48_") or str(record.get("asset_id", "")) == "PGF_R48_FormedTable":
		_rebuild()
	else:
		tile_layer.move_piece(record)
	_refresh_selection()

func _duplicate_selected() -> void:
	var record: Dictionary = _find_piece(selected_piece_id)
	if record.is_empty() or play_mode:
		return
	if str(record.get("asset_id","")) == "PGF_R48_FormedTable":
		_status("Use a new hole for a second complete formed table. This table has one whole-surface collision bake.")
		return
	_history()
	var copy: Dictionary = record.duplicate(true)
	copy["id"] = _next_id()
	# Never spawn a duplicate nearly on top of its parent.  Move by at least
	# one source-local AABB length plus a safety margin, honoring piece yaw.
	var bounds: Array = _record_bounds(record)
	var width_along_track_cm: float = absf(float(bounds[1][0]) - float(bounds[0][0]))
	var offset: Vector2 = tile_layer.rotate_xy(Vector2(width_along_track_cm + 45.0, 0.0),float(record.get("yaw_deg",0.0)))
	copy["x_cm"] = float(copy["x_cm"]) + offset.x
	copy["y_cm"] = float(copy["y_cm"]) + offset.y
	_pieces().append(copy)
	if str(copy.get("asset_id", "")).begins_with("PB48_"):
		_rebuild()
	else:
		tile_layer.add_piece(copy)
	selected_piece_id = str(copy["id"])
	_refresh_selection()

func _delete_selected() -> void:
	if selected_piece_id == "" or play_mode:
		return
	var deleted:Dictionary=_find_piece(selected_piece_id)
	for part in _pieces():
		if str(part.get("platform_from",""))==selected_piece_id or str(part.get("platform_to",""))==selected_piece_id:
			_status("Delete the connected ramp/bridge first. Attached tables cannot be left with holes in their guards.")
			return
	_history()
	var remaining: Array = []
	for record in _pieces():
		if str(record["id"]) != selected_piece_id:
			remaining.append(record)
	_hole()["pieces"] = remaining
	var remaining_links: Array = []
	for link in _hole().get("links", []):
		if str(link["from_id"]) != selected_piece_id and str(link["to_id"]) != selected_piece_id:
			remaining_links.append(link)
	_hole()["links"] = remaining_links
	if str(_hole().get("goal_piece_id", "")) == selected_piece_id:
		_hole()["goal_piece_id"] = null
	# Removing an automatic deck restores both actual guard rails, so there
	# cannot be an exposed unprotected opening left behind by a deletion.
	if str(deleted.get("platform_from",""))!="":
		for field in ["platform_from","platform_to"]:
			var floor_rec:Dictionary=_find_piece(str(deleted.get(field,"")))
			if floor_rec.is_empty():continue
			var side:String=str(deleted.get("exit_from" if field=="platform_from" else "exit_to",""))
			var exits:Dictionary=floor_rec.get("edge_exits",{}).duplicate(true)
			exits.erase(side)
			floor_rec["edge_exits"]=exits
			_apply_modular_perimeter(floor_rec)
	selected_piece_id = ""
	_rebuild()

func _inspector_changed(value: float, field: String) -> void:
	if play_mode or selected_piece_id == "":
		return
	var record: Dictionary = _find_piece(selected_piece_id)
	if record.is_empty():
		return
	if absf(float(record.get(field, 0)) - value) < 0.0001:
		return
	if field in ["x_cm", "y_cm", "z_cm", "yaw_deg"] and _piece_is_linked(selected_piece_id):
		_status("Disconnect the linked tile before changing its position or rotation.")
		_refresh_selection()
		return
	if field in ["x_cm","y_cm","z_cm","yaw_deg"] and _group_transform(field,value):
		return
	if str(record.get("asset_id",""))=="F01" and field in ["x_cm","y_cm","z_cm","yaw_deg"]:
		for part in _pieces():
			if str(part.get("platform_from",""))==selected_piece_id or str(part.get("platform_to",""))==selected_piece_id:
				_status("Disconnect/delete the connecting bridge before moving a whole platform")
				_refresh_selection();return
	if str(record.get("asset_id",""))=="F01" and field in ["x_cm","y_cm","z_cm","yaw_deg"] and bool(record.get("perimeter_managed",false)):
		_history()
		record[field]=value
		_apply_modular_perimeter(record)
		_rebuild()
		_refresh_selection()
		return
	_history()
	record[field] = value
	if str(record.get("asset_id", "")).begins_with("PB48_") or str(record.get("asset_id", "")) == "PGF_R48_FormedTable":
		_rebuild()
	else:
		tile_layer.move_piece(record)
	_refresh_selection()


func _branch_enabled(enabled: bool) -> void:
	_set_topology("branch", "enabled", enabled)

func _opening_enabled(enabled: bool) -> void:
	_set_topology("opening","enabled",enabled)

func _opening_side_changed(index: int) -> void:
	_set_topology("opening","side",opening_side.get_item_text(index))

func _opening_range_changed(value: float, field: String) -> void:
	_set_topology("opening",field,value)

func _pocket_enabled(enabled: bool) -> void:
	_set_topology("procedural_pocket","enabled",enabled)

func _pocket_position_changed(value: float, field: String) -> void:
	_set_topology("procedural_pocket",field,value)

func _set_topology(group: String, key: String, value: Variant) -> void:
	if suppress_shape_input or play_mode or selected_piece_id=="":
		return
	var record: Dictionary = _find_piece(selected_piece_id)
	var asset: String = str(record.get("asset_id",""))
	if record.is_empty() or not (asset.begins_with("PGP_") or asset=="PGF_Track210"):
		return
	var info: Dictionary = tile_catalog.get(asset, {})
	if group=="branch" and asset not in ["PGF_Track210","PGP_06_ForkT"]:
		return
	if group=="branch" and not bool(value) and _socket_occupied(selected_piece_id,"branch"):
		_status("Cannot delete an occupied T branch. Disconnect the adjoining tile first.")
		_refresh_selection()
		return
	if group=="opening" and str(record.get("asset_id", ""))=="PGP_01_OpenDeck":
		_status("Open deck already has no rails to cut.")
		return
	var edited: Dictionary = record.get(group, {}).duplicate(true)
	if group=="branch" and edited.is_empty():
		edited = {"enabled":asset=="PGP_06_ForkT"}
	if group=="procedural_pocket" and edited.is_empty():
		edited = ProceduralTileScript.default_pocket(info)
	if group=="opening" and edited.is_empty():
		edited = {"enabled":false,"side":"left","start_pct":30,"end_pct":70}
	if group=="opening" and key=="side" and value in ["bottom","all"] and not (asset=="PGP_06_ForkT" and bool(record.get("branch",{}).get("enabled",true)) or asset=="PGF_Track210" and bool(record.get("branch",{}).get("enabled",false))):
		_status("Bottom/all-perimeter opening is available on the three-way T; straight and curved tracks use left/right/both.")
		_refresh_selection()
		return
	if edited.get(key) == value:
		return
	edited[key] = value
	if group=="opening" and float(edited.get("end_pct",70)) - float(edited.get("start_pct",30)) < 8.0:
		_status("Rail openings must be at least 8% of the run; the socket approach stays guarded.")
		_refresh_selection()
		return
	var check_info: Dictionary = info.duplicate(true)
	check_info["_branch_enabled"] = bool(record.get("branch", {}).get("enabled", asset=="PGP_06_ForkT"))
	if group=="branch":
		check_info["_branch_enabled"] = bool(value)
		var placed_pocket: Dictionary = record.get("procedural_pocket",{})
		if not ProceduralTileScript.pocket_is_valid(check_info,placed_pocket):
			_status("Branch change rejected: move/remove the existing pocket before changing the footprint.")
			_refresh_selection()
			return
	if group=="procedural_pocket" and bool(edited.get("enabled",false)) and asset=="PGP_03_RiseRamp" and bool(record.get("ramp",{}).get("enabled",false)):
		_status("Pockets on a vertically curving/looped ramp are not supported; use a separate landing/receiver.")
		_refresh_selection()
		return
	if group=="procedural_pocket" and not ProceduralTileScript.pocket_is_valid(check_info,edited):
		_status("Pocket rejected: keep the whole receiver inside the deck and at least 11cm away from rail/socket boundaries.")
		_refresh_selection()
		return
	_history()
	record[group] = edited
	tile_layer.regenerate_piece(record)
	_refresh_selection()
	_update_goal_marker()
	_status("Updated %s %s: real deck/rail topology and static collision regenerated." % [group,key])

func _warp_changed(value: float, field: String) -> void:
	if play_mode or selected_piece_id == "":
		return
	var record: Dictionary = _find_piece(selected_piece_id)
	if record.is_empty() or not tile_layer.can_warp(str(record.get("asset_id", ""))):
		return
	if str(record.get("asset_id",""))=="PGP_03_RiseRamp" and bool(record.get("ramp",{}).get("enabled",false)):
		_status("This ramp uses the full 3D path controls; disable path mode for legacy pinned-end warping.")
		_refresh_selection()
		return
	var params: Dictionary = record.get("warp", {}).duplicate(true)
	if absf(float(params.get(field, 0.0)) - value) < 0.0001:
		return
	_history()
	params[field] = value
	record["warp"] = params
	tile_layer.regenerate_piece(record)  # rebuild both visible geometry AND actual collision
	_refresh_selection()
	_update_goal_marker()
	_status("Warp %s = %.1f cm applied to both mesh + physics; straight, curve, and all T socket ends remain pinned." % [field, value])


func _ramp_enabled(enabled: bool) -> void:
	_ramp_set_value("enabled",enabled)

func _ramp_changed(value: float,field: String) -> void:
	_ramp_set_value(field,value)

func _ramp_full_loop() -> void:
	_ramp_set_value("front_curve_deg",360.0)

func _ramp_set_value(field: String, value: Variant) -> void:
	if suppress_shape_input or play_mode or selected_piece_id=="":return
	var record: Dictionary = _find_piece(selected_piece_id)
	if str(record.get("asset_id",""))!="PGP_03_RiseRamp":return
	var old: Dictionary = record.get("ramp",{}).duplicate(true)
	var edited: Dictionary = old.duplicate(true)
	if edited.is_empty(): edited = ParametricRampScript.settings(record)
	if edited.get(field)==value and bool(edited.get("enabled",false)):return
	if field!="enabled": edited["enabled"] = true
	edited[field] = value
	var prospective: Dictionary = record.duplicate(true)
	prospective["ramp"] = edited
	var error: String = ParametricRampScript.validate(prospective)
	if error!="":
		_status(error);_refresh_selection();return
	if bool(edited.get("enabled",false)) and bool(record.get("procedural_pocket",{}).get("enabled",false)):
		_status("Remove the pocket before turning this ramp into a 3D path; use a separate pocket landing.")
		_refresh_selection();return
	# Do not silently dissolve existing joins when a ramp bends or grows.
	for link in _hole().get("links",[]):
		if str(link.get("from_id","")) != selected_piece_id and str(link.get("to_id","")) != selected_piece_id:continue
		var from_rec: Dictionary = prospective if str(link.get("from_id",""))==selected_piece_id else _find_piece(str(link.get("from_id","")))
		var to_rec: Dictionary = prospective if str(link.get("to_id",""))==selected_piece_id else _find_piece(str(link.get("to_id","")))
		var a: Dictionary = tile_layer.socket_in_world(from_rec,str(link.get("from_socket","out")))
		var b: Dictionary = tile_layer.socket_in_world(to_rec,str(link.get("to_socket","in")))
		if not _linked_sockets_match(link,from_rec,to_rec):
			_status("Ramp edit rejected: its connected snap sockets would separate. Disconnect the outlet before reshaping.")
			_refresh_selection();return
	_history()
	record["ramp"] = edited
	tile_layer.regenerate_piece(record)
	_refresh_selection()
	_status("Ramp updated: frontside %.0f°, side %.0f°. %s" % [float(edited.get("front_curve_deg",0)),float(edited.get("side_curve_deg",0)),"Outlet level" if absf(wrapf(float(edited.get("front_curve_deg",0)),-180,180))<0.01 else "Outlet pitched; no flat socket joins"])

func _record_bounds(rec: Dictionary) -> Array:
	var asset: String = str(rec.get("asset_id",""))
	var data: Dictionary = tile_catalog.get(asset,{})
	if asset=="F01":
		var d:Dictionary=rec.get("size_cm",{})
		return [[-float(d.get("length",300))*0.5,-float(d.get("width",170))*0.5,-65],[float(d.get("length",300))*0.5,float(d.get("width",170))*0.5,65]]
	if asset in ["R01","B01"]:
		var d:Dictionary=rec.get("size_cm",{})
		var h:float=float(rec.get("rise_cm",60.0)) if asset=="R01" else 0.0
		return [[-float(d.get("length",140))*0.5,-float(d.get("width",65))*0.5-6,minf(0.0,h)-4],[float(d.get("length",140))*0.5,float(d.get("width",65))*0.5+6,maxf(0.0,h)+6]]
	if asset=="S01":
		var length:float=float(rec.get("size_cm",{}).get("length",100.0))
		return [[-length*0.5,-3,-8],[length*0.5,12,6]]
	if asset=="PGP_03_RiseRamp" and bool(rec.get("ramp",{}).get("enabled",false)):
		return ParametricRampScript.bounds_for(rec)
	if asset=="PGF_Track210" and bool(rec.get("branch",{}).get("enabled",false)):
		return tile_catalog.get("PGP_06_ForkT",{}).get("local_aabb_cm",[[0,-66.5,-25.43],[210,170,4.5]])
	return data.get("local_aabb_cm",[[-40,-40,-25],[40,40,5]])

func _refresh_selection() -> void:
	selection_lines.visible = false
	if socket_markers != null:
		socket_markers.visible = false
	var record: Dictionary = _find_piece(selected_piece_id)
	if record.is_empty():
		selected_piece_id = ""
		if inspector_title != null:
			inspector_title.text = "Click a placed tile to select"
		return
	var data: Dictionary = tile_catalog.get(str(record["asset_id"]), {})
	if inspector_title != null:
		var count:int=_group_members().size()
		inspector_title.text = str(data.get("display", record["asset_id"])) + (" • %d grouped pieces" % count if count>1 else "")
	for key in axis_edits.keys():
		var spinner: SpinBox = axis_edits[key]
		spinner.set_value_no_signal(float(record.get(key, 0)))
	var modular_id:String=str(record.get("asset_id",""))
	var module_size:Dictionary=record.get("size_cm",{})
	for key in module_size_edits.keys():
		var spin:SpinBox=module_size_edits[key]
		# Changing the range emits value_changed in Godot; do not mutate F01 as we configure its inspector.
		spin.set_block_signals(true)
		spin.editable=modular_id in ["F01","R01","B01"] or modular_id=="S01" and key=="length"
		if modular_id=="F01":
			spin.min_value=160.0 if key=="length" else 90.0
			spin.step=0.01
		else:
			spin.min_value=16.0 if key=="length" and modular_id=="S01" else 22.0 if key=="length" else 25.0
			spin.step=1.0
		var fallback:float=ModularKit.R48_REFERENCE_LENGTH_CM if key=="length" else ModularKit.R48_REFERENCE_WIDTH_CM
		spin.set_value_no_signal(float(module_size.get(key,fallback if modular_id=="F01" else 100.0)))
		spin.set_block_signals(false)
	if elevation_rise!=null:
		elevation_rise.editable=modular_id=="R01" and not play_mode
		elevation_rise.set_value_no_signal(float(record.get("rise_cm",60)))
	var ramp_on: bool = str(record.get("asset_id",""))=="PGP_03_RiseRamp" and bool(record.get("ramp",{}).get("enabled",false))
	var editable_shape: bool = tile_layer.can_warp(str(record.get("asset_id", ""))) and not ramp_on
	var params: Dictionary = record.get("warp", {})
	for key in warp_edits.keys():
		var spinner: SpinBox = warp_edits[key]
		spinner.editable = editable_shape and not play_mode
		spinner.set_value_no_signal(float(params.get(key, 0.0)))
	suppress_shape_input = true
	var asset_id: String = str(record.get("asset_id", ""))
	var is_ramp: bool = asset_id=="PGP_03_RiseRamp"
	ramp_toggle.disabled = not is_ramp or play_mode
	ramp_toggle.set_pressed_no_signal(ramp_on)
	var ramp_values: Dictionary = ParametricRampScript.settings(record)
	for key in ramp_edits.keys():
		var spinner: SpinBox = ramp_edits[key]
		spinner.editable = is_ramp and not play_mode
		spinner.set_value_no_signal(float(ramp_values[key]))
	var editable_topology: bool = asset_id.begins_with("PGP_") or asset_id == "PGF_Track210"
	branch_toggle.disabled = asset_id not in ["PGF_Track210","PGP_06_ForkT"]
	branch_toggle.set_pressed_no_signal(bool(record.get("branch",{}).get("enabled", asset_id=="PGP_06_ForkT")))
	var opened: Dictionary = record.get("opening", {"enabled":false,"side":"left","start_pct":30,"end_pct":70})
	opening_toggle.disabled = not editable_topology or str(record.get("asset_id", ""))=="PGP_01_OpenDeck"
	opening_toggle.set_pressed_no_signal(bool(opened.get("enabled",false)))
	opening_side.disabled = opening_toggle.disabled
	var side_name: String = str(opened.get("side","left"))
	for i in range(opening_side.item_count):
		if opening_side.get_item_text(i)==side_name:
			opening_side.select(i)
	for key in opening_edits.keys():
		var spinner: SpinBox = opening_edits[key]
		spinner.editable = not opening_toggle.disabled
		spinner.set_value_no_signal(float(opened.get(key, 30 if key=="start_pct" else 70)))
	var pocket_meta: Dictionary = record.get("procedural_pocket", {})
	if pocket_meta.is_empty():
		pocket_meta = ProceduralTileScript.default_pocket(data)
	pocket_toggle.disabled = not editable_topology or ramp_on
	pocket_toggle.set_pressed_no_signal(bool(pocket_meta.get("enabled",false)))
	for key in pocket_edits.keys():
		var spinner: SpinBox = pocket_edits[key]
		spinner.editable = editable_topology
		spinner.set_value_no_signal(float(pocket_meta.get(key,0)))
	suppress_shape_input = false
	var bounds: Array = _record_bounds(record)
	var x0: float = float(bounds[0][0])
	var y0: float = float(bounds[0][1])
	var x1: float = float(bounds[1][0])
	var y1: float = float(bounds[1][1])
	var edge := ImmediateMesh.new()
	edge.surface_begin(Mesh.PRIMITIVE_LINES)
	var rect_pts := [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]
	if ramp_on:
		# Tall loops need a genuine 3D selection volume, not a ground-level box.
		for local_z in [float(bounds[0][2]),float(bounds[1][2])]:
			for i in range(4):
				var first: Vector2 = tile_layer.world_xy(record,[rect_pts[i].x,rect_pts[i].y])
				var second: Vector2 = tile_layer.world_xy(record,[rect_pts[(i+1)%4].x,rect_pts[(i+1)%4].y])
				edge.surface_add_vertex(tile_layer.to_world(first.x,first.y,float(record.get("z_cm",0))+local_z))
				edge.surface_add_vertex(tile_layer.to_world(second.x,second.y,float(record.get("z_cm",0))+local_z))
		for i in range(4):
			var xy: Vector2 = tile_layer.world_xy(record,[rect_pts[i].x,rect_pts[i].y])
			edge.surface_add_vertex(tile_layer.to_world(xy.x,xy.y,float(record.get("z_cm",0))+float(bounds[0][2])))
			edge.surface_add_vertex(tile_layer.to_world(xy.x,xy.y,float(record.get("z_cm",0))+float(bounds[1][2])))
	else:
		for i in range(4):
			var first: Vector2 = tile_layer.world_xy(record, [rect_pts[i].x, rect_pts[i].y])
			var second: Vector2 = tile_layer.world_xy(record, [rect_pts[(i + 1) % 4].x, rect_pts[(i + 1) % 4].y])
			edge.surface_add_vertex(tile_layer.to_world(first.x, first.y, float(record.get("z_cm", 0.0)) + 9.0))
			edge.surface_add_vertex(tile_layer.to_world(second.x, second.y, float(record.get("z_cm", 0.0)) + 9.0))
	edge.surface_end()
	selection_lines.mesh = edge
	var outline := StandardMaterial3D.new()
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.albedo_color = Color(0.9, 0.69, 0.20, 1.0)
	selection_lines.material_override = outline
	selection_lines.visible = not play_mode
	var markers := ImmediateMesh.new()
	markers.surface_begin(Mesh.PRIMITIVE_LINES)
	var sockets: Dictionary = tile_layer.record_sockets(record)
	if sockets.is_empty():
		socket_markers.mesh = null
		socket_markers.visible = false
		return
	for socket_name in sockets.keys():
		var p: Dictionary = tile_layer.socket_in_world(record, str(socket_name))
		if p.is_empty():
			continue
		var xy: Vector2 = p["xy_cm"]
		var z_cm: float = float(p.get("z_cm", 0)) + 7.0
		var center: Vector3 = tile_layer.to_world(xy.x, xy.y, z_cm)
		var arm: float = .035 if not _socket_occupied(str(record["id"]),str(socket_name)) else .012
		markers.surface_add_vertex(center + Vector3(-arm,0,0))
		markers.surface_add_vertex(center + Vector3(arm,0,0))
		markers.surface_add_vertex(center + Vector3(0,0,-arm))
		markers.surface_add_vertex(center + Vector3(0,0,arm))
	markers.surface_end()
	socket_markers.mesh = markers
	var conn_mat := StandardMaterial3D.new()
	conn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	conn_mat.albedo_color = Color(0.11,0.98,0.82)
	socket_markers.material_override = conn_mat
	socket_markers.visible = not play_mode

func _build_grid() -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for index in range(-25, 26):
		var x := float(index) * 0.1
		mesh.surface_add_vertex(Vector3(x, 0.002, -2.5))
		mesh.surface_add_vertex(Vector3(x, 0.002, 2.5))
		mesh.surface_add_vertex(Vector3(-2.5, 0.002, x))
		mesh.surface_add_vertex(Vector3(2.5, 0.002, x))
	mesh.surface_end()
	grid_lines.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.32, 0.55, 0.65, 0.50)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grid_lines.material_override = mat

func _goal_pos() -> Dictionary:
	var goal_id: String = str(_hole().get("goal_piece_id", ""))
	var piece: Dictionary = _find_piece(goal_id)
	if piece.is_empty():
		return {}
	var data: Dictionary = tile_catalog.get(str(piece["asset_id"]), {})
	var center: Vector3
	var cut: Dictionary = piece.get("procedural_pocket", {})
	if bool(cut.get("enabled", false)):
		var check_data: Dictionary = data.duplicate(true)
		check_data["_branch_enabled"] = bool(piece.get("branch",{}).get("enabled", str(piece.get("asset_id",""))=="PGP_06_ForkT"))
		if not ProceduralTileScript.pocket_is_valid(check_data,cut):
			return {}
		var local_pt: Vector3 = ProceduralTileScript.pocket_surface_point(data,piece)
		var wp: Vector2 = tile_layer.world_xy(piece,[local_pt.x,local_pt.y])
		center = tile_layer.to_world(wp.x,wp.y,float(piece.get("z_cm",0))+local_pt.z)
	else:
		if not bool(data.get("pocket", false)):
			return {}
		var local_pocket:Array = ModularKit.pocket_center_local_cm(piece) if ModularKit.is_module(str(piece.get("asset_id",""))) else data["pocket_center_local_cm"]
		var xy: Vector2 = tile_layer.world_xy(piece, local_pocket)
		center = tile_layer.to_world(xy.x, xy.y, float(piece.get("z_cm", 0)) + float(data["pocket_top_local_z_cm"]))
	return {"position": center, "id": goal_id}

func _update_goal_marker() -> void:
	var goal: Dictionary = _goal_pos()
	goal_marker.visible = not goal.is_empty() and not play_mode
	if not goal.is_empty():
		goal_marker.position = goal["position"] + Vector3(0.0, 0.067, 0.0)

func _assign_goal() -> void:
	var record: Dictionary = _find_piece(selected_piece_id)
	if record.is_empty():
		return
	var data: Dictionary = tile_catalog.get(str(record["asset_id"]), {})
	var cut: Dictionary = record.get("procedural_pocket", {})
	if not bool(data.get("pocket",false)) and not bool(cut.get("enabled",false)):
		_status("First cut a real pocket into the selected deck, or choose an original physical pocket receiver.")
		return
	_history()
	_hole()["goal_piece_id"] = selected_piece_id
	_update_goal_marker()
	_status("Goal set to physical receiver " + selected_piece_id)

func _move_start() -> void:
	if play_mode:
		return
	_history()
	_hole()["start"] = {"x_cm": pointer_world.x * 100, "y_cm": -pointer_world.z * 100, "z_cm": _height_at_xy(pointer_world.x*100,-pointer_world.z*100), "yaw_deg": 0.0}
	_status("Q-ball spawn moved (only player metadata, not tile geometry).")

func _move_score_start() -> void:
	if play_mode:
		return
	_history()
	_hole()["score_start"] = {"x_cm": pointer_world.x * 100, "y_cm": -pointer_world.z * 100, "z_cm": _height_at_xy(pointer_world.x*100,-pointer_world.z*100)}
	_status("Score-ball spawn moved.")

func _begin_standard_table_build() -> void:
	_new_blank_course()
	course["name"] = "My editable R48 pool table"
	var hole: Dictionary = _hole()
	hole["name"] = "Standard six-pocket table"
	hole["table_assembly_mode"] = true
	hole["source_table_reassembly"] = false
	hole["par"] = 0
	hole["start"] = {"x_cm":-35.0,"y_cm":0.0,"z_cm":0.0,"yaw_deg":0.0}
	hole["score_start"] = {"x_cm":15.0,"y_cm":0.0,"z_cm":0.0}
	hole["goal_piece_id"] = null
	_rebuild()
	_status("Empty standard table: place each of the 15 original R48 sections with the Snap Next button or choose a specific R48 section. All positions and orientations are source-derived.")

func _place_next_standard_part() -> void:
	if play_mode:
		return
	if not bool(_hole().get("table_assembly_mode", false)):
		_status("Choose START EMPTY R48 TABLE BUILD first. The formed reference remains separate.")
		return
	var next: Dictionary = StandardTable.next_missing_part(_pieces())
	if next.is_empty():
		_status("All 15 source sections already placed. Reference-equivalent table complete.")
		return
	_place_standard_part(str(next["asset_id"]))

func _place_selected_standard_part() -> void:
	if not bool(_hole().get("table_assembly_mode", false)):
		_status("Choose START EMPTY R48 TABLE BUILD first.")
		return
	_place_standard_part(library_asset_id)

func _place_standard_part(asset_id: String) -> void:
	if play_mode or not bool(_hole().get("table_assembly_mode", false)):
		return
	var candidate_id: String = "placed_%04d" % int(course.get("next_id",1))
	var record: Dictionary = StandardTable.place_part(_pieces(), asset_id, candidate_id)
	if record.has("error"):
		_status(str(record["error"]))
		return
	_history()
	_next_id()
	_pieces().append(record)
	var complete: bool = StandardTable.is_complete(_pieces())
	_hole()["source_table_reassembly"] = complete
	if complete:
		# Keep a real source R48 pocket rather than an arbitrary circular trigger.
		for part in _pieces():
			if str(part.get("asset_id", "")) == "PB48_North_Center_SidePocket":
				_hole()["goal_piece_id"] = str(part["id"])
				break
	selected_piece_id = str(record["id"])
	place_mode = false
	pending_attach_record.clear()
	_remove_ghost()
	_rebuild()
	_frame_hole()
	if complete and not tile_layer.standard_bake_active:
		_status("TABLE PHYSICS ERROR: complete geometry but source collision bake failed to load. Play must be blocked.")
	else:
		_status("R48 section %d / 15: %s. %s" % [_pieces().size(), asset_id, "COMPLETE: one shared formed/editor collision and six real pockets." if complete else "Next section snaps to the original source cut grid."])

func _new_modular_map() -> void:
	if play_mode:_end_play()
	var hole:Dictionary=ModularFactory.new_modular_hole(0,ModularKit.R48_REFERENCE_LENGTH_CM,ModularKit.R48_REFERENCE_WIDTH_CM,0)
	course={"format":"PoolgotCourse/v1","name":"My modular billiards course","next_id":1000,"holes":[hole],"active_hole":0,"origin":"R42A sculptable multi-height modular playing area"}
	active_index=0
	selected_piece_id="floor"
	undo_stack.clear()
	redo_stack.clear()
	place_mode=false
	_remove_ghost()
	_rebuild()
	_frame_hole()
	_status("Standard R48-size table (192.208 x 102.516 cm); resize F01 for custom oversized courses. All pockets and bumpers have real physics.")

func _refresh_floor_targets() -> void:
	if floor_target==null or not course.has("holes"):return
	var previous:String=""
	if floor_target.selected>=0:previous=str(floor_target.get_item_metadata(floor_target.selected))
	floor_target.clear()
	for rec in _pieces():
		if str(rec.get("asset_id",""))!="F01":continue
		floor_target.add_item("Floor %s • height %.0fcm" % [str(rec.get("id","")),float(rec.get("z_cm",0))])
		floor_target.set_item_metadata(floor_target.item_count-1,str(rec.get("id","")))
		if str(rec.get("id",""))==previous:floor_target.select(floor_target.item_count-1)
	if floor_target.selected<0 and floor_target.item_count>0:floor_target.select(0)

func _add_upper_platform() -> void:
	if play_mode or bool(_hole().get("table_assembly_mode",false)):return
	var source:Dictionary=_find_piece(selected_piece_id)
	if str(source.get("asset_id",""))!="F01":
		for rec in _pieces():
			if str(rec.get("asset_id",""))=="F01":source=rec;break
	if str(source.get("asset_id",""))!="F01":
		_status("Select or place an F01 playing area first")
		return
	_history()
	var length:float=float(source.get("size_cm",{}).get("length",ModularKit.R48_REFERENCE_LENGTH_CM))
	var width:float=float(source.get("size_cm",{}).get("width",ModularKit.R48_REFERENCE_WIDTH_CM))
	var p:Vector2=Vector2(float(source.get("x_cm",0)),float(source.get("y_cm",0)))+Vector2(length+130.0,0.0).rotated(deg_to_rad(float(source.get("yaw_deg",0))))
	var id:String=_next_id()
	var elevated:Dictionary={"id":id,"asset_id":"F01","x_cm":p.x,"y_cm":p.y,"z_cm":float(source.get("z_cm",0))+70.0,"yaw_deg":float(source.get("yaw_deg",0)),"size_cm":{"length":length,"width":width},"perimeter_managed":true,"sculpt_strokes":[]}
	_pieces().append(elevated)
	_apply_modular_perimeter(elevated)
	selected_piece_id=id
	_rebuild();_frame_hole()
	_status("Upper table added at +70 cm with complete real perimeter. Select the source floor, choose the other floor and CONNECT FLOORS.")

func _connect_selected_floors() -> void:
	if play_mode or floor_target==null or floor_target.selected<0:return
	var src:Dictionary=_find_piece(selected_piece_id)
	var dest:Dictionary=_find_piece(str(floor_target.get_item_metadata(floor_target.selected)))
	if str(src.get("asset_id",""))!="F01" or str(dest.get("asset_id",""))!="F01" or src==dest:
		_status("Select one F01, then choose a DIFFERENT floor in the floor picker")
		return
	var yaw:float=float(src.get("yaw_deg",0))
	if absf(wrapf(yaw-float(dest.get("yaw_deg",0)),-180,180))>0.01:
		_status("Auto-connect needs the two floor rectangles facing the same direction; rotate to match or place manual ramp/bridge")
		return
	var direction:Vector2=(Vector2(float(dest.get("x_cm",0)),float(dest.get("y_cm",0)))-Vector2(float(src.get("x_cm",0)),float(src.get("y_cm",0)))).rotated(-deg_to_rad(yaw))
	if absf(direction.y)>2.0:
		_status("Automatic sealed connection requires floors aligned along their length (within 2 cm); freeform R01/B01 supports other orientations")
		return
	var sign_x:float=signf(direction.x)
	var src_length:float=float(src.get("size_cm",{}).get("length",300))
	var dest_length:float=float(dest.get("size_cm",{}).get("length",300))
	var gap:float=absf(direction.x)-(src_length+dest_length)*0.5
	if gap<30.0 or gap>800.0:
		_status("Connector gap must be between 30 and 800 cm; currently %.1f cm" % gap)
		return
	var width_a:float=float(src.get("size_cm",{}).get("width",ModularKit.R48_REFERENCE_WIDTH_CM))
	var width_b:float=float(dest.get("size_cm",{}).get("width",ModularKit.R48_REFERENCE_WIDTH_CM))
	var available_end_cm:float=minf(width_a,width_b)-2.0*ModularFactory.CORNER_END_CM
	# Standard-size R48 end rail provides 70cm between pocket shoulders;
	# narrow the connector instead of silently inflating the whole table.
	var deck_width:float=minf(58.0,available_end_cm-2.0*ModularKit.MIN_WALL_LENGTH_CM-12.5)
	if deck_width<25.0:
		_status("Too narrow for a protected physical opening. Resize both F01 widths to at least 103 cm or use a manual ramp.")
		return
	var a_side:String="east" if sign_x>0 else "west"
	var b_side:String="west" if sign_x>0 else "east"
	if src.get("edge_exits",{}).has(a_side) or dest.get("edge_exits",{}).has(b_side):
		_status("This exit is already occupied by a platform connection. Choose another open edge or manual geometry.")
		return
	var rise:float=float(dest.get("z_cm",0))-float(src.get("z_cm",0))
	_history()
	for pair in [[src,a_side],[dest,b_side]]:
		var floor_rec:Dictionary=pair[0]
		var open:Dictionary=floor_rec.get("edge_exits",{}).duplicate(true)
		# The original end-wall cut terminates at the *outer side* of the
		# actual R01/B01 guard, not 1 cm outside it. This produces a
		# butt joint with no floating strip of unprotected table edge.
		open[str(pair[1])] = {"width_cm":deck_width+2.0*ModularFactory.CONNECTOR_GUARD_OVERHANG_CM}
		floor_rec["edge_exits"]=open
		_apply_modular_perimeter(floor_rec)
	var origin_xy:Vector2=Vector2(float(src.get("x_cm",0)),float(src.get("y_cm",0)))
	var a_xy:Vector2=origin_xy+Vector2(sign_x*src_length*0.5,0).rotated(deg_to_rad(yaw))
	var b_xy:Vector2=Vector2(float(dest.get("x_cm",0)),float(dest.get("y_cm",0)))-Vector2(sign_x*dest_length*0.5,0).rotated(deg_to_rad(yaw))
	var center_xy:Vector2=(a_xy+b_xy)*0.5
	var platform_id:String=_next_id()
	var kind:String="B01" if absf(rise)<0.001 else "R01"
	var bridge:Dictionary={"id":platform_id,"asset_id":kind,"x_cm":center_xy.x,"y_cm":center_xy.y,"z_cm":float(src.get("z_cm",0)),"yaw_deg":wrapf(yaw+(180.0 if sign_x<0 else 0.0),-180,180),"size_cm":{"length":gap,"width":deck_width},"platform_from":str(src.get("id","")),"platform_to":str(dest.get("id","")),"exit_from":a_side,"exit_to":b_side}
	if kind=="R01":bridge["rise_cm"]=rise
	_pieces().append(bridge)
	selected_piece_id=platform_id
	_rebuild();_frame_hole()
	_status("Connected F01 tables with %s (%.0fcm long, %.0fcm rise). Real rails open at both ends; no invisible catches." % [kind,gap,rise])

func _fit_modular_perimeter() -> void:
	if play_mode:return
	var floor_rec:Dictionary={}
	var chosen:Dictionary=_find_piece(selected_piece_id)
	if str(chosen.get("asset_id",""))=="F01":floor_rec=chosen
	else:
		for p in _pieces():
			if str(p.get("asset_id",""))=="F01":
				floor_rec=p
				break
	if floor_rec.is_empty():
		_status("Place an F01 playing area before auto-fitting its pocket/wall perimeter")
		return
	_history()
	_apply_modular_perimeter(floor_rec)
	_rebuild()
	_refresh_selection()

func _apply_modular_perimeter(floor_rec:Dictionary) -> void:
	var fid:String=str(floor_rec.get("id",""))
	var prefix:String="perim_" if fid=="floor" else "floorrail_"+fid+"_"
	var dim:Dictionary=floor_rec.get("size_cm",{})
	var length:float=float(dim.get("length",ModularKit.R48_REFERENCE_LENGTH_CM))
	var width:float=float(dim.get("width",ModularKit.R48_REFERENCE_WIDTH_CM))
	var expected_ids:Dictionary={}
	for name in ["sw","se","ne","nw","south_pocket","north_pocket","south_w","south_e","north_w","north_e","west","east","west_a","west_b","east_a","east_b"]:
		expected_ids[prefix+name]=true
	var existing:Array=[]
	for p in _pieces():
		if not expected_ids.has(str(p.get("id",""))):existing.append(p)
	var added:Array=ModularFactory.perimeter(length,width,prefix,floor_rec.get("edge_exits",{}))
	for rec in added:
		var origin:Vector2=Vector2(float(floor_rec.get("x_cm",0)),float(floor_rec.get("y_cm",0)))
		var rotated:Vector2=Vector2(float(rec["x_cm"]),float(rec["y_cm"])).rotated(deg_to_rad(float(floor_rec.get("yaw_deg",0))))+origin
		rec["x_cm"]=rotated.x
		rec["y_cm"]=rotated.y
		rec["z_cm"]=float(floor_rec.get("z_cm",0))
		rec["yaw_deg"]=wrapf(float(rec["yaw_deg"])+float(floor_rec.get("yaw_deg",0)),-180.0,180.0)
		existing.append(rec)
	_hole()["pieces"]=existing
	floor_rec["perimeter_managed"]=true
	_hole()["perimeter_managed"]=true
	if _find_piece(str(_hole().get("goal_piece_id",""))).is_empty():
		_hole()["goal_piece_id"]=prefix+"north_pocket"

func _module_size_changed(value:float,key:String) -> void:
	if play_mode or selected_piece_id=="":return
	var rec:Dictionary=_find_piece(selected_piece_id)
	var asset:String=str(rec.get("asset_id",""))
	if asset not in ["F01","S01","R01","B01"]:return
	if asset=="S01" and key=="width":return
	if asset=="F01":
		for part in _pieces():
			if str(part.get("platform_from",""))==selected_piece_id or str(part.get("platform_to",""))==selected_piece_id:
				_status("Disconnect the attached ramp/bridge before resizing this table")
				_refresh_selection();return
	if asset in ["R01","B01"] and bool(rec.get("platform_from",false)):
		_status("Automatic platform connections are dimension-locked; delete and rebuild the connection.")
		_refresh_selection();return
	if _piece_is_linked(selected_piece_id):
		_status("Disconnect linked sockets before changing the length")
		_refresh_selection()
		return
	var size:Dictionary=rec.get("size_cm",{}).duplicate(true)
	if is_equal_approx(float(size.get(key,ModularKit.R48_REFERENCE_LENGTH_CM if asset=="F01" and key=="length" else ModularKit.R48_REFERENCE_WIDTH_CM if asset=="F01" and key=="width" else 100)),value):return
	_history()
	size[key]=value
	rec["size_cm"]=size
	if asset=="F01" and bool(rec.get("perimeter_managed",str(rec.get("id",""))=="floor" and _hole().get("perimeter_managed",false))):
		_apply_modular_perimeter(rec)
	_rebuild()
	_refresh_selection()
	_status("Changed %s to %.0f cm: regenerated physical mesh at fixed world-space texture scale." % [key,value])

func _new_blank_course() -> void:
	if play_mode:
		_end_play()
	course = {"format":"PoolgotCourse/v1", "name":"My new course", "next_id":1, "holes":[], "active_hole":0, "origin":"Poolgot R02 player-side build"}
	undo_stack.clear()
	redo_stack.clear()
	active_index = 0
	course["holes"].append({"name":"Hole 1", "pieces":[], "links":[], "start":{"x_cm":0,"y_cm":0,"z_cm":0},"score_start":{"x_cm":40,"y_cm":0,"z_cm":0},"goal_piece_id":null,"par":3})
	selected_piece_id = ""
	_rebuild()
	_status("New blank hole — choose a source tile or a NEW DESIGN review piece using the hotbar.")

func _frame_hole() -> void:
	if _pieces().is_empty():
		cam_focus = Vector3.ZERO
		cam_distance = 4.7
		return
	var low := Vector3(INF, INF, INF)
	var high := Vector3(-INF, -INF, -INF)
	for rec in _pieces():
		var data: Dictionary = tile_catalog.get(str(rec.get("asset_id", "")), {})
		var bounds: Array = _record_bounds(rec)
		for x in [float(bounds[0][0]),float(bounds[1][0])]:
			for y in [float(bounds[0][1]),float(bounds[1][1])]:
				for z in [float(bounds[0][2]),float(bounds[1][2])]:
					var xy: Vector2 = tile_layer.world_xy(rec,[x,y])
					var p: Vector3 = tile_layer.to_world(xy.x,xy.y,float(rec.get("z_cm",0))+z)
					low = low.min(p)
					high = high.max(p)
	cam_focus = (low + high) * .5
	if not lighting_rig.is_empty():
		PoolgotLighting.move_to(lighting_rig, cam_focus)
	cam_distance = clampf((high - low).length() * 1.20, 2.6, 25.0)

func _new_hole() -> void:
	if play_mode:
		return
	_history()
	var next: int = course["holes"].size() + 1
	course["holes"].append({"name": "Hole %d" % next, "pieces": [], "links": [], "start": {"x_cm": 0, "y_cm": 0, "z_cm": 0}, "score_start": {"x_cm": 0, "y_cm": 18, "z_cm": 0}, "goal_piece_id": null, "par": 3})
	active_index = next - 1
	course["active_hole"] = active_index
	selected_piece_id = ""
	_rebuild()

func _hole_name_submitted(value:String) -> void:
	if play_mode or value.strip_edges()=="":return
	if str(_hole().get("name",""))==value.strip_edges():return
	_history()
	_hole()["name"]=value.strip_edges()
	_status("Renamed hole %d to %s" % [active_index+1,value.strip_edges()])

func _hole_par_changed(value:float) -> void:
	if play_mode:return
	if is_equal_approx(float(_hole().get("par",3)),value):return
	_history()
	_hole()["par"]=roundi(value)
	_status("Hole %d par: %d" % [active_index+1,roundi(value)])

func _duplicate_hole() -> void:
	if play_mode:return
	_history()
	var copy:Dictionary=_hole().duplicate(true)
	copy["name"]=str(copy.get("name","Hole"))+" — Copy"
	course["holes"].insert(active_index+1,copy)
	active_index+=1
	course["active_hole"]=active_index
	selected_piece_id=""
	_rebuild();_frame_hole()
	_status("Copied hole, including sculpt, table elevations, pockets and physics-ready geometry")

func _move_hole(direction:int) -> void:
	if play_mode:return
	var to:int=active_index+direction
	if to<0 or to>=course["holes"].size():return
	_history()
	var current:Dictionary=course["holes"].pop_at(active_index)
	course["holes"].insert(to,current)
	active_index=to
	course["active_hole"]=active_index
	_rebuild()

func _previous_hole() -> void:
	if play_mode or active_index <= 0:
		return
	active_index -= 1
	course["active_hole"] = active_index
	selected_piece_id = ""
	_rebuild()

func _next_hole() -> void:
	if play_mode or active_index + 1 >= course["holes"].size():
		return
	active_index += 1
	course["active_hole"] = active_index
	selected_piece_id = ""
	_rebuild()

func _validate_pressed() -> void:
	var report := _validate()
	_status(report)
	info_label.text = report

func any_formed_model_invalid(records: Array) -> bool:
	for rec in records:
		if str(rec.get("asset_id", "")) == "PGF_R48_FormedTable":
			return records.size() != 1
	return false

func _validate() -> String:
	var errors: Array[String] = []
	var notices: Array[String] = []
	var hole: Dictionary = _hole()
	var ids: Dictionary = {}
	for record in _pieces():
		var id: String = str(record.get("id", ""))
		if id == "" or ids.has(id):
			errors.append("Missing or duplicate tile ID: " + id)
		ids[id] = true
		if not tile_catalog.has(str(record.get("asset_id", ""))):
			errors.append("Missing catalog asset " + str(record.get("asset_id", "")))
	var consumed_sockets: Dictionary = {}
	for link in hole.get("links", []):
		for side in ["from", "to"]:
			var port_key: String = str(link.get(side + "_id", "")) + ":" + str(link.get(side + "_socket", ""))
			if consumed_sockets.has(port_key):
				errors.append("Socket linked more than once: " + port_key)
			consumed_sockets[port_key] = true
		var before: Dictionary = _find_piece(str(link.get("from_id", "")))
		var after: Dictionary = _find_piece(str(link.get("to_id", "")))
		if before.is_empty() or after.is_empty():
			errors.append("Socket link references missing tile")
			continue
		var a: Dictionary = tile_layer.socket_in_world(before, str(link.get("from_socket", "out")))
		var b: Dictionary = tile_layer.socket_in_world(after, str(link.get("to_socket", "in")))
		if a.is_empty() or b.is_empty() or a.get("profile") != b.get("profile"):
			errors.append("Uncertified socket profile: %s -> %s" % [before["id"], after["id"]])
			continue
		if (a["xy_cm"] as Vector2).distance_to(b["xy_cm"] as Vector2) > 0.05:
			errors.append("Socket offset > 0.05 cm: %s -> %s" % [before["id"], after["id"]])
		var a_facing: float = _outward_socket_angle(a, str(link.get("from_socket","")))
		var b_facing: float = _outward_socket_angle(b, str(link.get("to_socket","")))
		var facing_difference: float = absf(wrapf(a_facing - b_facing, -180.0, 180.0))
		if absf(facing_difference - 180.0) > 0.05:
			errors.append("Socket outward normals do not oppose: %s -> %s" % [before["id"], after["id"]])
		if absf(float(a.get("pitch_deg",0.0)))>0.05 or absf(float(b.get("pitch_deg",0.0)))>0.05:
			errors.append("Non-level socket join: complete the loop or flatten the ramp outlet")
		if absf(float(a.get("z_cm", 0)) - float(b.get("z_cm", 0))) > 0.05:
			errors.append("Socket vertical mismatch > 0.05 cm: %s -> %s" % [before["id"], after["id"]])
	for i in range(_pieces().size()):
		var one: Dictionary = _pieces()[i]
		for j in range(i+1, _pieces().size()):
			var two: Dictionary = _pieces()[j]
			if str(one.get("asset_id", "")) != str(two.get("asset_id", "")):
				continue
			var delta_xy: Vector2 = Vector2(float(one.get("x_cm", 0)),float(one.get("y_cm", 0))) - Vector2(float(two.get("x_cm", 0)),float(two.get("y_cm", 0)))
			if delta_xy.length() < 0.05 and absf(float(one.get("z_cm", 0))-float(two.get("z_cm",0))) < 0.05 and absf(wrapf(float(one.get("yaw_deg",0))-float(two.get("yaw_deg",0)),-180.0,180.0)) < 0.05:
				errors.append("Duplicate overlapping tiles: %s and %s" % [one.get("id",""),two.get("id","")])
	if bool(hole.get("perimeter_managed",false)):
		var kit_errors: Array[String] = ModularFactory.validate_perimeter(_pieces())
		errors.append_array(kit_errors)
		errors.append_array(ModularFactory.validate_overlaps(_pieces()))
	if any_formed_model_invalid(_pieces()):
		errors.append("A placed formed R48 table cannot be mixed with other geometry on this hole")
	if bool(hole.get("source_table_reassembly", false)) and not StandardTable.is_complete(_pieces()):
		errors.append("Original formed table section layout has changed. Standard-table parity is no longer valid.")
	if bool(hole.get("table_assembly_mode", false)):
		var exact: Dictionary = StandardTable.transform_of(_pieces())
		if not bool(exact.get("ok", false)):
			errors.append("Incomplete or misaligned standard table: " + str(exact.get("reason", "unknown")))
		elif not tile_layer.standard_bake_active:
			errors.append("Standard table physics bake missing; per-tile floor is not a valid substitute")
	if _goal_pos().is_empty() and not _hole_has_prototype():
		errors.append("No physical pocket receiver is assigned as this hole's goal")
	elif _goal_pos().is_empty():
		notices.append("No scoring pocket: prototype collision-only playtest")
	for record in _pieces():
		if str(record.get("asset_id","")) in ["R01","B01"]:
			var width:float=float(record.get("size_cm",{}).get("width",65))
			var length:float=float(record.get("size_cm",{}).get("length",140))
			if width<25.0 or length<30.0:errors.append("Elevation deck is undersized")
			if str(record.get("platform_from",""))!="":
				var origin:Dictionary=_find_piece(str(record.get("platform_from","")))
				var target:Dictionary=_find_piece(str(record.get("platform_to","")))
				if origin.is_empty() or target.is_empty():errors.append("Platform connector references missing floor")
				else:
					var src_center:Vector2=Vector2(float(origin.get("x_cm",0)),float(origin.get("y_cm",0)))
					var dst_center:Vector2=Vector2(float(target.get("x_cm",0)),float(target.get("y_cm",0)))
					var diff:Vector2=(dst_center-src_center).rotated(-deg_to_rad(float(origin.get("yaw_deg",0))))
					var expected_gap:float=absf(diff.x)-(float(origin.get("size_cm",{}).get("length",300))+float(target.get("size_cm",{}).get("length",300)))*0.5
					var expected_center:Vector2=(src_center+dst_center)*0.5
					var deck_center:Vector2=Vector2(float(record.get("x_cm",0)),float(record.get("y_cm",0)))
					if absf(float(record.get("rise_cm",0))-(float(target.get("z_cm",0))-float(origin.get("z_cm",0))))>0.1 and str(record.get("asset_id",""))=="R01":
						errors.append("Platform ramp rise no longer matches table levels")
					if str(record.get("asset_id",""))=="B01" and absf(float(target.get("z_cm",0))-float(origin.get("z_cm",0)))>0.1:
						errors.append("Level bridge connects different heights")
					if expected_center.distance_to(deck_center)>0.1 or absf(float(record.get("size_cm",{}).get("length",140))-expected_gap)>0.1:
						errors.append("Connected ramp/bridge ends detached from table edges")
					errors.append_array(ModularFactory.validate_deck_joint(record,origin,target))
		if str(record.get("asset_id",""))=="F01":
			if record.get("sculpt_strokes",[]).size()>550:errors.append("F01 has too many sculpt strokes; clear/flatten the field")
		if str(record.get("asset_id",""))=="PGP_03_RiseRamp" and bool(record.get("ramp",{}).get("enabled",false)):
			var ramp_issue: String = ParametricRampScript.validate(record)
			if ramp_issue!="": errors.append("Invalid ramp: "+ramp_issue)
			if bool(record.get("procedural_pocket",{}).get("enabled",false)):
				errors.append("Looped ramp cannot contain a pocket cutout; use separate landing")
		var cut: Dictionary = record.get("procedural_pocket", {})
		var chk: Dictionary = tile_catalog.get(str(record.get("asset_id", "")), {}).duplicate(true)
		chk["_branch_enabled"] = bool(record.get("branch",{}).get("enabled",str(record.get("asset_id",""))=="PGP_06_ForkT"))
		if bool(cut.get("enabled",false)) and not ProceduralTileScript.pocket_is_valid(chk,cut):
			errors.append("Invalid pocket boundary on " + str(record.get("id","")))
		var op: Dictionary = record.get("opening",{})
		if bool(op.get("enabled",false)) and float(op.get("end_pct",70))-float(op.get("start_pct",30))<8:
			errors.append("Invalid guard opening interval on " + str(record.get("id","")))
	if hole.get("start", null) == null:
		errors.append("No Q-ball start marker")
	if _pieces().is_empty():
		errors.append("No tiles placed")
	if _hole_has_prototype():
		notices.append("UNAPPROVED CANDIDATES: 3D design and collision geometry test only; no final course certification")
	if StandardTable.is_standard(_pieces()):
		if not tile_layer.standard_bake_active:
			errors.append("Shared standard-table physics bake failed to load")
		notices.append("R48 standard table: source-derived single-table collision shared by formed reference and editor, six real pocket cutouts")
	elif bool(hole.get("perimeter_managed",false)):
		notices.append("R42A physical perimeters checked for each managed F01 platform; pocket mouths and connecting ramp/bridge edge exits use actual generated geometry")
	else:
		notices.append("Custom course closure and pocket approach NOT automatically certified")
	notices.append("R42A automated physics-ray tests cover sculpted surfaces, deck tops and underside; complete ball traversal and pocket scoring still require gameplay verification")
	return "%d error(s): %s  |  %s" % [errors.size(), "; ".join(PackedStringArray(errors)) if not errors.is_empty() else "Catalog + recorded socket links checked", "; ".join(PackedStringArray(notices))]

func _safe_filename(source: String) -> String:
	var result := ""
	for chr in source.to_lower():
		if chr in "abcdefghijklmnopqrstuvwxyz0123456789_-":
			result += chr
		elif chr == " ":
			result += "_"
	if result == "":
		result = "untitled"
	return result.substr(0, 96)

func _save_course() -> void:
	if course_field != null and course_field.text.strip_edges() != "":
		course["name"] = course_field.text.strip_edges()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(COURSE_DIR))
	var file_name: String = _safe_filename(str(course.get("name", "Untitled"))) + ".json"
	var path: String = COURSE_DIR.path_join(file_name)
	var stream := FileAccess.open(path, FileAccess.WRITE)
	if stream == null:
		_status("Could not save: " + path)
		return
	stream.store_string(JSON.stringify(course, "  "))
	stream.close()
	_refresh_saved_files()
	_status("Saved complete %d-hole course locally to %s" % [course["holes"].size(), ProjectSettings.globalize_path(path)])

func _refresh_saved_files() -> void:
	if file_choice == null:
		return
	file_choice.clear()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(COURSE_DIR))
	var names: PackedStringArray = DirAccess.get_files_at(COURSE_DIR)
	for filename in names:
		if filename.ends_with(".json"):
			file_choice.add_item(filename)
	if file_choice.item_count > 0:
		file_choice.select(0)

func _load_selected_file() -> void:
	if file_choice.item_count == 0:
		_status("No locally saved courses found yet.")
		return
	_open_course_path(COURSE_DIR.path_join(file_choice.get_item_text(file_choice.selected)))

func _open_course_path(path: String) -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or str(data.get("format", "")) != "PoolgotCourse/v1" or not data.has("holes") or data["holes"].is_empty():
		_status("Unsupported course format (expected PoolgotCourse/v1)")
		return
	if play_mode:
		_end_play()
	course = data
	active_index = clampi(int(course.get("active_hole", 0)), 0, course["holes"].size() - 1)
	undo_stack.clear()
	redo_stack.clear()
	selected_piece_id = ""
	_rebuild()
	_status("Loaded course: %s (%d holes)." % [course.get("name", "Course"), course["holes"].size()])

func _export_course() -> void:
	if course_field.text.strip_edges() != "":
		course["name"] = course_field.text.strip_edges()
	_file_dialog(FileDialog.FILE_MODE_SAVE_FILE, _write_export, "Export complete multi-hole Poolgot course")

func _write_export(path: String) -> void:
	var stream := FileAccess.open(path, FileAccess.WRITE)
	if stream != null:
		stream.store_string(JSON.stringify(course, "  "))
		stream.close()
		_status("Exported complete course to: " + path)

func _import_course() -> void:
	_file_dialog(FileDialog.FILE_MODE_OPEN_FILE, _open_course_path, "Import Poolgot course JSON")

func _file_dialog(mode: int, callback: Callable, prompt: String) -> void:
	var dlg := FileDialog.new()
	dlg.title = prompt
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.file_mode = mode
	dlg.add_filter("*.json", "Poolgot course")
	dlg.use_native_dialog = false
	dlg.size = Vector2i(840, 540)
	ui_root.add_child(dlg)
	dlg.file_selected.connect(callback)
	dlg.close_requested.connect(func(): dlg.queue_free())
	dlg.file_selected.connect(func(_path: String): dlg.queue_free())
	dlg.popup_centered()

func _toggle_play() -> void:
	if play_mode:
		_end_play()
	else:
		_begin_play()

func _hole_has_prototype() -> bool:
	for rec in _pieces():
		if tile_catalog.get(str(rec.get("asset_id", "")), {}).get("approval_status", "") in ["PENDING_INDIVIDUAL_APPROVAL","FUNCTIONAL_REVIEW_PENDING"]:
			return true
	return false

func _begin_play() -> void:
	_rebuild()
	var validity: String = _validate()
	if not validity.begins_with("0 error(s):"):
		_status("PLAY BLOCKED: " + validity)
		return
	if _goal_pos().is_empty() and (not _hole_has_prototype() or bool(_hole().get("perimeter_managed",false))):
		_status("Assign a physical scoring pocket before playing.")
		return
	_remove_ghost()
	place_mode = false
	play_return_camera = {"focus": cam_focus, "distance": cam_distance, "yaw": cam_yaw, "pitch": cam_pitch, "fov": camera.fov}
	play_mode = true
	if old_bar_visual != null:
		old_bar_visual.visible = true
	if front_menu != null:
		front_menu.visible = false
	ui_root.visible = false
	play_layer.visible = true
	selection_lines.visible = false
	socket_markers.visible = false
	grid_lines.visible = false
	goal_marker.visible = false
	var hole: Dictionary = _hole()
	var start: Dictionary = hole.get("start", {"x_cm": 0, "y_cm": 0, "z_cm": 0})
	var scoring: Dictionary = hole.get("score_start", {"x_cm": 0, "y_cm": 18, "z_cm": 0})
	var q_pos: Vector3 = tile_layer.to_world(float(start.get("x_cm", 0)), float(start.get("y_cm", 0)), float(start.get("z_cm", 0)))
	var score_pos: Vector3 = tile_layer.to_world(float(scoring.get("x_cm", 0)), float(scoring.get("y_cm", 0)), float(scoring.get("z_cm", 0)))
	var toward: Vector3 = score_pos - q_pos
	toward.y = 0.0
	if toward.length_squared() < 0.0001:
		toward = Vector3(1, 0, 0)
	toward = toward.normalized()
	cam_yaw = atan2(-toward.x, -toward.z)
	play_pitch = 0.40
	camera.fov = 53.0
	play_camera_initialized = false
	var goal: Dictionary = _goal_pos()
	var loop_test := false
	for piece in _pieces():
		if str(piece.get("asset_id", "")) == "PGP_03_RiseRamp" and bool(piece.get("ramp", {}).get("enabled", false)) and absf(float(piece.get("ramp", {}).get("front_curve_deg", 0))) >= 270:
			loop_test = true
	stroke_test.begin(q_pos, score_pos, goal.get("position", Vector3.ZERO), not goal.is_empty(), loop_test)
	stroke_test.set_pocket_positions(_playable_pocket_positions())
	stroke_test.camera_yaw = cam_yaw
	stroke_test.visual_initial_yaw = cam_yaw
	if stroke_test.score_visual != null:
		stroke_test.score_visual.rotation.y = cam_yaw
	play_power_bar.value = 0.0
	play_boost_bar.value = 100.0
	play_strokes.text = "STROKE 0  •  TWO BALLS"
	play_status.text = "WAIT — balls must land and settle"
	play_aim_dot.visible = false
	play_power_bar.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_camera(0)

func _playable_pocket_positions() -> Array[Vector3]:
	var pockets: Array[Vector3] = []
	for part in _pieces():
		var data: Dictionary = tile_catalog.get(str(part.get("asset_id", "")), {})
		var center: Vector3 = Vector3.ZERO
		var enabled := false
		var pocket: Dictionary = part.get("procedural_pocket", {})
		if bool(pocket.get("enabled", false)):
			var local_pt: Vector3 = ProceduralTileScript.pocket_surface_point(data, part)
			var xy: Vector2 = tile_layer.world_xy(part, [local_pt.x, local_pt.y])
			center = tile_layer.to_world(xy.x, xy.y, float(part.get("z_cm", 0)) + local_pt.z)
			enabled = true
		elif bool(data.get("pocket", false)):
			# R50: modular corner pockets are mirrored per corner, so use the same per-piece
			# centre as the goal marker. The catalog's single offset was ~4cm off the real
			# pocket well on two of the four corners (SE and NW).
			var local_pocket: Array = ModularKit.pocket_center_local_cm(part) if ModularKit.is_module(str(part.get("asset_id", ""))) else data["pocket_center_local_cm"]
			var xy: Vector2 = tile_layer.world_xy(part, local_pocket)
			center = tile_layer.to_world(xy.x, xy.y, float(part.get("z_cm", 0)) + float(data["pocket_top_local_z_cm"]))
			enabled = true
		if enabled:
			pockets.append(center)
	return pockets

func _end_play() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	play_mode = false
	if old_bar_visual != null and not pack_playing:
		old_bar_visual.visible = false
	stroke_test.clear()
	ui_root.visible = true
	play_layer.visible = false
	selection_lines.visible = selected_piece_id != ""
	socket_markers.visible = selected_piece_id != ""
	grid_lines.visible = grid_visible
	_update_goal_marker()
	cam_focus = play_return_camera.get("focus", Vector3.ZERO)
	cam_distance = float(play_return_camera.get("distance", 4.7))
	cam_yaw = float(play_return_camera.get("yaw", 0.15))
	cam_pitch = float(play_return_camera.get("pitch", 1.05))
	camera.fov = float(play_return_camera.get("fov", 48.0))
	_update_camera(0)
	_status("Returned to course editor. Two-ball gameplay and all table assets retained.")

func _status(value: String) -> void:
	play_result = value
	if status_label != null:
		status_label.text = value
	if play_mode and play_status != null:
		play_status.text = value

func _update_camera(delta: float) -> void:
	if camera == null:
		return
	if play_mode and stroke_test.q_ball != null and is_instance_valid(stroke_test.q_ball):
		var forward := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
		var q_pos: Vector3 = stroke_test.render_position(stroke_test.q_ball)
		# A close over-the-Q-ball golf camera, aimed forward toward the scoring ball.
		var target: Vector3 = q_pos + Vector3.UP * 0.010
		if not play_camera_initialized:
			play_camera_target = target
			play_camera_initialized = true
		else:
			play_camera_target = play_camera_target.lerp(target, 1.0 - exp(-delta * (20.0 if stroke_test.charging else 12.0)))
		var behind: Vector3 = -forward * (0.56 * cos(play_pitch)) + Vector3.UP * (0.56 * sin(play_pitch))
		camera.global_position = play_camera_target + behind
		camera.look_at(play_camera_target + forward * 0.038, Vector3.UP)
		return
	var dir := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch))
	camera.position = cam_focus + dir * cam_distance
	camera.look_at(cam_focus, Vector3.UP)

func _sync_room_lighting() -> void:
	if lighting_rig.is_empty() or bar_lighting_rig.is_empty():
		return
	var bar_active := old_bar_visual != null and old_bar_visual.visible
	var modular_floor_active:=false
	if course.has("holes") and active_index>=0 and active_index<course["holes"].size():
		for item in _pieces():
			if str(item.get("asset_id",""))=="F01":
				modular_floor_active=true
				break
	var room_root:Node3D=bar_lighting_rig["root"]
	var cloth_fill:OmniLight3D=room_root.get_node_or_null("R41S_ModularCloth_OverheadDiffuseOnly") as OmniLight3D
	if cloth_fill!=null:
		cloth_fill.visible=bar_active and modular_floor_active
	if bar_active == _bar_light_active:
		return
	_bar_light_active = bar_active
	var studio_root: Node3D = lighting_rig["root"]
	var studio_env: WorldEnvironment = studio_root.get_node("R27_IndirectEnvironment")
	var bar_root: Node3D = bar_lighting_rig["root"]
	# Only one WorldEnvironment is installed; switch its actual resource.
	studio_env.environment = bar_lighting_rig["environment"] if bar_active else lighting_rig["environment"]
	# Studio-only lamps are siblings of the environment node.
	for child in studio_root.get_children():
		if child is Light3D:
			child.visible = not bar_active
	bar_root.visible = bar_active

func _process(delta: float) -> void:
	_sync_room_lighting()
	if camera == null:
		return
	if play_mode:
		if stroke_test.charging:
			if Input.is_action_pressed("move_left"):
				cam_yaw += delta * 0.10
			if Input.is_action_pressed("move_right"):
				cam_yaw -= delta * 0.10
		stroke_test.camera_yaw = cam_yaw
		if pack_playing:
			_update_pack_stroke_caption()
		else:
			play_strokes.text = "STROKE %d  •  TWO BALLS" % stroke_test.shot_count
		play_power_bar.value = stroke_test.shot_power * 100.0
		play_power_bar.visible = stroke_test.can_aim()
		play_boost_bar.value = stroke_test.boost_remaining * 100.0
		play_aim_dot.visible = stroke_test.can_aim() and not stroke_test.charging
	else:
		var speed: float = cam_distance * delta * 0.50
		var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
		var forward := Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
		if Input.is_action_pressed("move_left"):
			cam_focus -= right * speed
		if Input.is_action_pressed("move_right"):
			cam_focus += right * speed
		if Input.is_action_pressed("move_forward"):
			cam_focus += forward * speed
		if Input.is_action_pressed("move_back"):
			cam_focus -= forward * speed
	_update_camera(delta)

func _input(event: InputEvent) -> void:
	if not play_mode:
		return
	if event is InputEventKey:
		if event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			if pack_playing:
				_pause_pack()
			else:
				_end_play()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if stroke_test.charging:
			# Pull straight back for power; camera and cue alignment are locked.
			stroke_test.pull_back(event.relative.y)
		elif stroke_test.active:
			cam_yaw -= event.relative.x * 0.00215
			play_pitch = clampf(play_pitch + event.relative.y * 0.0019, 0.29, 0.63)
		stroke_test.camera_yaw = cam_yaw
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				stroke_test.begin_charge()
			else:
				stroke_test.release_charge()
			get_viewport().set_input_as_handled()

func _mouse_on_ground(screen: Vector2) -> Variant:
	var origin: Vector3 = camera.project_ray_origin(screen)
	var direction: Vector3 = camera.project_ray_normal(screen)
	return Plane(Vector3.UP, 0.0).intersects_ray(origin, direction)

func _sculpt_active() -> bool:
	if play_mode or sculpt_choice==null or sculpt_choice.selected==0 or place_mode:return false
	return str(_find_piece(selected_piece_id).get("asset_id",""))=="F01"

func _surface_pointer(screen:Vector2,rec:Dictionary) -> Variant:
	var origin:Vector3=camera.project_ray_origin(screen)
	var direction:Vector3=camera.project_ray_normal(screen)
	# Raycast the real sculpted collider first: the cursor actually follows dips.
	var hit:Dictionary=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin,origin+direction*300.0,1))
	if not hit.is_empty() and hit.get("collider")!=null and hit["collider"].has_meta("piece_id") and str(hit["collider"].get_meta("piece_id"))==str(rec.get("id","")):
		return hit["position"]
	return Plane(Vector3.UP,float(rec.get("z_cm",0))*0.01).intersects_ray(origin,direction)

func _floor_local(rec:Dictionary,world_point:Vector3) -> Vector2:
	var xy:=Vector2(world_point.x*100.0,-world_point.z*100.0)
	return (xy-Vector2(float(rec.get("x_cm",0)),float(rec.get("y_cm",0)))).rotated(-deg_to_rad(float(rec.get("yaw_deg",0))))

func _sculpt_hover(screen:Vector2) -> void:
	var rec:Dictionary=_find_piece(selected_piece_id)
	if rec.is_empty():return
	var hit=_surface_pointer(screen,rec)
	if hit==null:
		_hide_sculpt_preview();return
	var pos:Vector2=_floor_local(rec,hit)
	var dim:Dictionary=rec.get("size_cm",{})
	if absf(pos.x)>float(dim.get("length",300))*0.5 or absf(pos.y)>float(dim.get("width",170))*0.5:
		_hide_sculpt_preview();return
	if brush_preview==null:
		brush_preview=MeshInstance3D.new()
		brush_preview.name="EditorSculptCircle_NotPhysics"
		world.add_child(brush_preview)
		var ink:=StandardMaterial3D.new()
		ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.albedo_color=Color(0.28,0.93,0.65)
		brush_preview.material_override=ink
	var mesh:=ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var radius:float=float(brush_radius.value)
	for i in range(48):
		for j in [i,i+1]:
			var p:Vector2=pos+Vector2.from_angle(TAU*float(j)/48.0)*radius
			var wp:Vector2=Vector2(float(rec.get("x_cm",0)),float(rec.get("y_cm",0)))+p.rotated(deg_to_rad(float(rec.get("yaw_deg",0))))
			mesh.surface_add_vertex(tile_layer.to_world(wp.x,wp.y,float(rec.get("z_cm",0))+ModularKit.height_cm(rec,p.x,p.y)+2.0))
	mesh.surface_end()
	brush_preview.mesh=mesh
	brush_preview.visible=true

func _hide_sculpt_preview() -> void:
	if brush_preview!=null:brush_preview.visible=false

func _sculpt_paint(screen:Vector2) -> void:
	var rec:Dictionary=_find_piece(selected_piece_id)
	if rec.is_empty():return
	var hit=_surface_pointer(screen,rec)
	if hit==null:return
	var pos:Vector2=_floor_local(rec,hit)
	var dim:Dictionary=rec.get("size_cm",{})
	var edge:float=minf(float(dim.get("length",300))*0.5-absf(pos.x),float(dim.get("width",170))*0.5-absf(pos.y))
	if edge<16.0:return
	var radius:float=float(brush_radius.value)
	var spacing:float=maxf(5.0,radius*0.33)
	if sculpt_last_local.distance_to(pos)<spacing:return
	var strokes:Array=rec.get("sculpt_strokes",[])
	if strokes.size()>=550:
		_status("Sculpt stroke budget reached: undo or clear terrain first")
		return
	var mode:String=["","raise","lower","smooth","flatten"][sculpt_choice.selected]
	var stroke:Dictionary={"x_cm":snappedf(pos.x,0.5),"y_cm":snappedf(pos.y,0.5),"radius_cm":radius,"mode":mode}
	if mode in ["raise","lower"]:stroke["delta_cm"]=float(brush_strength.value)*(1.0 if mode=="raise" else -1.0)
	elif mode=="flatten":
		stroke["blend"]=clampf(float(brush_strength.value)/22.0,0.05,1.0)
		stroke["target_cm"]=0.0
	else:
		var avg:float=0.0
		for i in range(8):
			var nearby:Vector2=pos+Vector2.from_angle(TAU*float(i)/8.0)*radius*0.40
			avg+=ModularKit.height_cm(rec,nearby.x,nearby.y)
		stroke["target_cm"]=avg/8.0
		stroke["blend"]=clampf(float(brush_strength.value)/22.0,0.05,1.0)
	strokes.append(stroke)
	rec["sculpt_strokes"]=strokes
	sculpt_last_local=pos
	var now:int=Time.get_ticks_msec()
	if now-sculpt_last_update_ms>230:
		tile_layer.regenerate_piece(rec)
		sculpt_last_update_ms=now
	_status("%s sculpt on %s • %d brush samples • real collider updates" % [mode,rec.get("id","floor"),strokes.size()])

func _clear_floor_sculpt() -> void:
	var rec:Dictionary=_find_piece(selected_piece_id)
	if play_mode or str(rec.get("asset_id",""))!="F01":return
	if not rec.get("sculpt_strokes",[]).is_empty():
		_history();rec["sculpt_strokes"]=[];tile_layer.regenerate_piece(rec)
		_status("Selected floor restored to a level physical felt surface")

func _elevation_changed(value:float) -> void:
	if suppress_shape_input or play_mode:return
	var rec:Dictionary=_find_piece(selected_piece_id)
	if str(rec.get("asset_id",""))!="R01":return
	if str(rec.get("platform_from",""))!="":
		_status("Auto-connected ramps are locked to their table elevations")
		_refresh_selection();return
	if absf(float(rec.get("rise_cm",60))-value)<0.001:return
	if _piece_is_linked(selected_piece_id):
		_status("Disconnect R01 sockets before editing its rise")
		_refresh_selection();return
	_history();rec["rise_cm"]=value;tile_layer.regenerate_piece(rec);_refresh_selection()

func _height_at_xy(x:float,y:float) -> float:
	var chosen:float=-INF
	for rec in _pieces():
		var kind:String=str(rec.get("asset_id",""))
		if kind not in ["F01","R01","B01"]:continue
		var local:Vector2=(Vector2(x,y)-Vector2(float(rec.get("x_cm",0)),float(rec.get("y_cm",0)))).rotated(-deg_to_rad(float(rec.get("yaw_deg",0))))
		var size:Dictionary=rec.get("size_cm",{})
		var length:float=float(size.get("length",300 if kind=="F01" else 140))
		var width:float=float(size.get("width",170 if kind=="F01" else 65))
		if absf(local.x)>length*0.5 or absf(local.y)>width*0.5:continue
		var h:float=float(rec.get("z_cm",0))
		if kind=="F01":h+=ModularKit.height_cm(rec,local.x,local.y)
		else:h+=ModularKit.deck_height_cm(rec,local.x)
		chosen=maxf(chosen,h)
	return 0.0 if chosen==-INF else chosen

func _pick_piece(screen: Vector2) -> String:
	var from: Vector3 = camera.project_ray_origin(screen)
	var to: Vector3 = from + camera.project_ray_normal(screen) * 200
	# The exact R48 table uses one baked physical playing surface, with
	# invisible source-section picking proxies on editor-only collision layer 4.
	var query := PhysicsRayQueryParameters3D.create(from, to, 4)
	var result: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		query.collision_mask = 1
		result = get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return ""
	var body: Object = result.get("collider")
	if body != null and body.has_meta("piece_id"):
		return str(body.get_meta("piece_id"))
	return ""

func _unhandled_input(event: InputEvent) -> void:
	if play_mode:
		return
	if event is InputEventMouseMotion:
		if _sculpt_active():
			_sculpt_hover(event.position)
			if sculpt_dragging:_sculpt_paint(event.position)
			if right_mouse:
				cam_yaw -= event.relative.x*0.006
				cam_pitch = clampf(cam_pitch+event.relative.y*0.005,0.23,1.52)
			return
		var target = _mouse_on_ground(event.position)
		if target != null:
			pointer_world = target
			if place_mode:
				_update_ghost()
			if drag_piece and not play_mode and selected_piece_id != "":
				var record: Dictionary = _find_piece(selected_piece_id)
				if not record.is_empty():
					if not drag_changed:
						_history()
						drag_changed = true
					var at: Vector2 = Vector2(pointer_world.x * 100, -pointer_world.z * 100) + drag_offset_cm
					if snap_to_centimeter:
						at = at.round()
					record["x_cm"] = at.x
					record["y_cm"] = at.y
					tile_layer.move_piece(record)
					_refresh_selection()
		if right_mouse:
			cam_yaw -= event.relative.x * 0.006
			cam_pitch = clampf(cam_pitch + event.relative.y * 0.005, 0.23, 1.52)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			right_mouse = event.pressed
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			cam_distance = maxf(0.65, cam_distance * 0.9)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			cam_distance = minf(20.0, cam_distance * 1.1)
		if event.button_index == MOUSE_BUTTON_LEFT:
			if _sculpt_active():
				if event.pressed:
					_history()
					sculpt_dragging=true
					sculpt_last_local=Vector2(INF,INF)
					_sculpt_paint(event.position)
				else:
					sculpt_dragging=false
					tile_layer.regenerate_piece(_find_piece(selected_piece_id))
					_refresh_selection()
				return
			if event.pressed and not play_mode:
				var point = _mouse_on_ground(event.position)
				if point != null:
					pointer_world = point
				if place_mode:
					_place_selected_asset()
				else:
					var clicked_id:String=_pick_piece(event.position)
					if event.shift_pressed and clicked_id!="":
						if clicked_id in multi_selected_ids:multi_selected_ids.erase(clicked_id)
						else:multi_selected_ids.append(clicked_id)
						selected_piece_id=clicked_id
						_refresh_selection()
						_status("Selected %d objects; choose Group selected to bind transforms" % multi_selected_ids.size())
						return
					selected_piece_id=clicked_id
					multi_selected_ids.clear()
					if clicked_id!="":multi_selected_ids.append(clicked_id)
					_refresh_selection()
					if selected_piece_id != "" and point != null:
						if _piece_is_linked(selected_piece_id):
							_status("This piece is attached. Disconnect its links before dragging.")
						else:
							var record: Dictionary = _find_piece(selected_piece_id)
							drag_offset_cm = Vector2(float(record["x_cm"]), float(record["y_cm"])) - Vector2(point.x * 100, -point.z * 100)
							drag_piece = true
							drag_changed = false
			elif not event.pressed:
				if drag_piece and drag_changed:
					_snap_dragged_to_socket()
					# Rebuild the standard-table collision if a section was moved.
					_rebuild()
			drag_piece = false
			drag_changed = false
	elif event is InputEventKey:
		if play_mode:
			if event.keycode == KEY_Q:
				if event.pressed and not event.echo:
					stroke_test.begin_charge()
				elif not event.pressed:
					stroke_test.release_charge()
			if event.pressed and event.keycode == KEY_ESCAPE:
				_end_play()
			return
		if not event.pressed or event.echo:
			return
		if event.ctrl_pressed and event.keycode == KEY_Z:
			_undo()
		elif event.ctrl_pressed and event.keycode == KEY_Y:
			_redo()
		elif event.keycode == KEY_ESCAPE:
			if sculpt_choice!=null:sculpt_choice.select(0)
			_hide_sculpt_preview()
			place_mode = false
			pending_attach_record.clear()
			_remove_ghost()
		elif event.keycode == KEY_R:
			if place_mode and pending_attach_record.is_empty():
				yaw_for_new_piece = wrapf(yaw_for_new_piece + 90, -180, 180)
				_update_ghost()
			elif place_mode:
				_cycle_socket()
			else:
				_rotate_selected()
		elif event.keycode == KEY_DELETE:
			_delete_selected()
		elif event.keycode == KEY_G:
			grid_visible = not grid_visible
			grid_lines.visible = grid_visible
		elif event.keycode == KEY_F:
			_frame_hole()
		elif event.keycode == KEY_T:
			_attach_piece()
		elif event.keycode == KEY_C:
			_cycle_socket()
		elif event.keycode >= KEY_1 and event.keycode <= KEY_8:
			var i: int = event.keycode - KEY_1
			var ids: Array[String] = _visible_library_ids()
			if i < ids.size():
				_hotbar_select(ids[i])
