extends CanvasLayer
## R38 — on-table menu, pack selection and inter-hole progress overlays.
## Only presentation and navigation. Actual table/course/gameplay stay in Main.gd.
signal pack_requested
signal full_pack_requested
signal replay_requested
signal builder_requested
signal quit_requested
signal resume_requested
signal restart_requested
signal back_to_packs_requested
signal back_to_main_requested

var backdrop: ColorRect
var main_page: VBoxContainer
var packs_page: VBoxContainer
var pause_page: VBoxContainer
var finish_page: VBoxContainer
var hole_page: VBoxContainer
var result_label: Label
var finish_score: Label
var finish_title: Label
var hole_caption: Label
var detail_caption: Label
var _aa_buttons: Array[Button] = []
var _temporal_choice := 1 # default TAA; 0 Off, 1 TAA, 2 FSR2 native
const AA_CONFIG := "user://poolgot_render.cfg"


const CREAM = Color(0.93, 0.89, 0.79)
const MUTED = Color(0.64, 0.68, 0.67)
const ACCENT = Color(0.64, 0.85, 0.72)

func _panel_style() -> StyleBoxFlat:
    var s := StyleBoxFlat.new()
    s.bg_color = Color(0.038,0.057,0.057,0.95)
    s.border_color = Color(0.29,0.40,0.36,0.58)
    s.set_border_width_all(1)
    s.corner_radius_top_left = 12
    s.corner_radius_top_right = 12
    s.corner_radius_bottom_left = 12
    s.corner_radius_bottom_right = 12
    s.content_margin_left = 38
    s.content_margin_right = 38
    s.content_margin_top = 32
    s.content_margin_bottom = 35
    return s

func _heading(box: Node, title: String, size: int, color: Color = CREAM) -> Label:
    var l := Label.new()
    l.text = title
    l.add_theme_font_size_override('font_size',size)
    l.add_theme_color_override('font_color',color)
    l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    box.add_child(l)
    return l

func _button(box: Node, label: String, fn: Callable, primary: bool = false) -> Button:
    var b := Button.new()
    b.text = label
    b.custom_minimum_size = Vector2(390,55)
    b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    b.add_theme_font_size_override('font_size',18)
    b.add_theme_color_override('font_color', Color(0.045,0.085,0.07) if primary else CREAM)
    var n := StyleBoxFlat.new()
    n.bg_color = ACCENT if primary else Color(0.12,0.19,0.17,0.96)
    n.set_corner_radius_all(7)
    n.content_margin_left = 18
    n.content_margin_right = 18
    b.add_theme_stylebox_override('normal',n)
    var hov := n.duplicate()
    hov.bg_color = Color(0.79,0.94,0.82) if primary else Color(0.21,0.32,0.27)
    b.add_theme_stylebox_override('hover',hov)
    b.add_theme_stylebox_override('pressed',hov)
    b.pressed.connect(fn)
    box.add_child(b)
    return b

func _spacer(box: Node, y: float) -> void:
    var c := Control.new()
    c.custom_minimum_size = Vector2(1,y)
    box.add_child(c)

func _make_page(panel: PanelContainer, name: String) -> VBoxContainer:
    var b := VBoxContainer.new()
    b.name = name
    b.add_theme_constant_override('separation', 13)
    panel.add_child(b)
    b.visible = false
    return b

func _ready() -> void:
    layer = 12
    process_mode = Node.PROCESS_MODE_ALWAYS
    var frame := Control.new()
    frame.name = 'FrontEnd'
    frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    frame.mouse_filter = Control.MOUSE_FILTER_STOP
    add_child(frame)
    backdrop = ColorRect.new()
    backdrop.name = 'DarkenActualTable'
    backdrop.color = Color(0.012,0.027,0.029,0.44)
    backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    frame.add_child(backdrop)
    var panel := PanelContainer.new()
    panel.name = 'Navigation'
    panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
    panel.anchor_top = 0.5
    panel.anchor_bottom = 0.5
    panel.offset_left = 80
    panel.offset_right = 615
    panel.offset_top = -365
    panel.offset_bottom = 365
    panel.add_theme_stylebox_override('panel', _panel_style())
    frame.add_child(panel)
    main_page = _make_page(panel,'MainMenu')
    _heading(main_page,'POOL BOY',55)
    _heading(main_page,'TWO BALLS  /  ONE CUE  /  ONE GOAL',13,ACCENT)
    _spacer(main_page,28)
    _heading(main_page,'POOL GOLF',25)
    _heading(main_page,'Pocket the scoring ball. Guide the Q-ball after the shot.',15,MUTED)
    _spacer(main_page,25)
    _button(main_page,'LEVEL PACKS',func():show_packs(),true)
    _button(main_page,'COURSE BUILDER',func():builder_requested.emit())
    _aa_buttons.append(_button(main_page,'TEMPORAL AA',func():_cycle_aa()))
    _button(main_page,'QUIT',func():quit_requested.emit())
    _spacer(main_page,15)
    _heading(main_page,'R41S  /  18-HOLE MODULAR CHAMPIONSHIP',12,MUTED)

    packs_page = _make_page(panel,'LevelPacks')
    _heading(packs_page,'LEVEL PACKS',36)
    _heading(packs_page,'AVAILABLE PACKS  /  01',12,ACCENT)
    _button(packs_page,'PLAY 18-HOLE CHAMPIONSHIP',func():full_pack_requested.emit(),true)
    _heading(packs_page,'18 separately constructed playable layouts, with bank-shot obstacles, varied table dimensions, six physical pocket mouths and automatic scoring progression.',14,MUTED)
    _button(packs_page,'BACK',func():show_main())

    pause_page = _make_page(panel,'Paused')
    _heading(pause_page,'PAUSED',39)
    _heading(pause_page,'Your shot is waiting.',16,MUTED)
    _spacer(pause_page,27)
    _button(pause_page,'RESUME',func():resume_requested.emit(),true)
    _button(pause_page,'RESTART HOLE',func():restart_requested.emit())
    _aa_buttons.append(_button(pause_page,'TEMPORAL AA',func():_cycle_aa()))
    _button(pause_page,'LEVEL PACKS',func():back_to_packs_requested.emit())
    _button(pause_page,'MAIN MENU',func():back_to_main_requested.emit())

    hole_page = _make_page(panel,'HoleComplete')
    _heading(hole_page,'HOLE COMPLETE',37,ACCENT)
    hole_caption = _heading(hole_page,'',21)
    detail_caption = _heading(hole_page,'',16,MUTED)
    _heading(hole_page,'Loading the next hole…',16,MUTED)

    finish_page = _make_page(panel,'PackComplete')
    _heading(finish_page,'PACK COMPLETE',38,ACCENT)
    finish_title = _heading(finish_page,'COURSE COMPLETE',21)
    _spacer(finish_page,18)
    finish_score = _heading(finish_page,'',18)
    _heading(finish_page,'Build and share custom courses from the in-game builder.',13,MUTED)
    _spacer(finish_page,26)
    _button(finish_page,'PLAY AGAIN — SAME PACK',func():replay_requested.emit(),true)
    _button(finish_page,'LEVEL PACKS',func():show_packs())
    _button(finish_page,'MAIN MENU',func():show_main())
    _load_aa()
    show_main()

func _load_aa() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(AA_CONFIG) == OK:
        _temporal_choice = clampi(int(cfg.get_value("graphics", "temporal_aa", 1)), 0, 2)
    _apply_aa()

func _cycle_aa() -> void:
    if RenderingServer.get_current_rendering_method() != "forward_plus":
        return
    _temporal_choice = (_temporal_choice + 1) % 3
    _apply_aa()
    var cfg := ConfigFile.new()
    cfg.set_value("graphics", "temporal_aa", _temporal_choice)
    var err := cfg.save(AA_CONFIG)
    if err != OK:
        push_warning("Poolgot: could not save temporal AA preference")

func _apply_aa() -> void:
    var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
    var vp := get_viewport()
    if forward:
        # Mutually exclusive temporal histories. Never combine FSR2 with TAA.
        vp.scaling_3d_scale = 1.0
        vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if _temporal_choice == 2 else Viewport.SCALING_3D_MODE_BILINEAR
        vp.use_taa = _temporal_choice == 1
        vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
    else:
        vp.use_taa = false
    var options := ["OFF (fast)", "TAA (balanced)", "FSR2 NATIVE (quality)"]
    var label: String = "TEMPORAL AA: " + (options[_temporal_choice] if forward else "UNAVAILABLE (Forward+ only)")
    for b in _aa_buttons:
        b.text = label
        b.disabled = not forward

func _page(page: VBoxContainer) -> void:
    visible = true
    for p in [main_page,packs_page,pause_page,hole_page,finish_page]:
        p.visible = p == page

func show_main() -> void:
    _page(main_page)

func show_packs() -> void:
    _page(packs_page)

func show_pause() -> void:
    _page(pause_page)

func show_hole_complete(number: int, strokes: int, count: int = 5) -> void:
    hole_caption.text = 'HOLE %d / %d' % [number,count]
    detail_caption.text = '%d STROKES   •   SCORING BALL POCKETED' % strokes
    _page(hole_page)

func show_pack_complete(totals: Array[int]) -> void:
    finish_title.text = "%d OUT OF %d" % [totals.size(),totals.size()]
    var sum := 0
    for value in totals:
        sum += value
    finish_score.text = 'TOTAL: %d STROKES  •  %s' % [sum,str(totals)]
    _page(finish_page)
