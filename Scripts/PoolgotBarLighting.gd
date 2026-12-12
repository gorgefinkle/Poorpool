extends RefCounted
## R41C indoor-only warm practical and bounce rig. This intentionally retains
## the existing supplied bar/table materials and the editor's separate neutral
## studio rig. It is lighting, not a recolor or art-asset replacement.
## Forward+ can provide SDFGI/SSIL bounce; fallback uses multiple weak, warm
## shadowless local fills rather than one harsh fluorescent-like key.
static func install(parent: Node3D) -> Dictionary:
    var root := Node3D.new()
    root.name = "R41C_Bar_WarmPracticalsAndBounce"
    parent.add_child(root)
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.030, 0.020, 0.015)
    var sky := Sky.new()
    var shader := Shader.new()
    shader.code = """shader_type sky;
void sky() {
    vec3 d = normalize(EYEDIR);
    float elevation = smoothstep(-0.45, 0.85, d.y);
    vec3 room = mix(vec3(0.17, 0.135, 0.103), vec3(0.26, 0.212, 0.17), elevation);
    // Very wide amber ceiling bounce: reflections, not a blue photographic sky.
    float ceiling = pow(max(0.0, dot(d,normalize(vec3(-0.34,0.86,0.38)))), 10.0);
    // Low-level soft neutral doorway light preserves a natural mix of tones.
    float doorway = pow(max(0.0, dot(d,normalize(vec3(0.60,0.24,-0.76)))), 12.0);
    // Large pool-table lantern panels reflected in polished enamel/resin.
    // Broad reflection geometry is sky-based, not costly live point specular.
    vec3 panel_direction=normalize(vec3(0.30,0.60,0.76));
    vec3 right_axis=normalize(vec3(panel_direction.z,0.0,-panel_direction.x));
    vec3 up_axis=normalize(cross(panel_direction,right_axis));
    float look=dot(d,panel_direction);
    vec2 panel_uv=vec2(dot(d,right_axis),dot(d,up_axis))/max(0.22,look);
    float broad_panel=(1.0-smoothstep(0.295,0.315,abs(panel_uv.x)))
                      *(1.0-smoothstep(0.170,0.187,abs(panel_uv.y)))
                      *smoothstep(0.58,0.77,look);
    COLOR = room + vec3(0.18,0.13,0.092)*ceiling + vec3(0.070,0.065,0.060)*doorway
          + vec3(0.87,0.76,0.62)*broad_panel;
}"""
    var sky_mat := ShaderMaterial.new()
    sky_mat.shader = shader
    sky.sky_material = sky_mat
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    env.ambient_light_energy = 0.79
    env.ambient_light_sky_contribution = 1.0
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
    # R50: SDFGI blacks out the felt after its cascades converge; keep it off.
    env.sdfgi_enabled = false
    env.sdfgi_min_cell_size = 0.08
    env.sdfgi_cascades = 3
    env.sdfgi_use_occlusion = true
    env.sdfgi_read_sky_light = true
    env.sdfgi_energy = 1.0
    env.sdfgi_bounce_feedback = 0.48
    env.ssil_enabled = forward
    env.ssil_radius = 0.42
    env.ssil_intensity = 0.48
    env.ssao_enabled = true
    env.ssao_radius = 0.26
    env.ssao_intensity = 0.24
    env.ssr_enabled = false
    # Layered incandescent pendants, moderate power: tabletop light doesn't
    # behave like a single studio spotlight. Only one fixture casts shadows;
    # the others mimic diffusion within shade glass / reflected warm surfaces.
    _spot(root,"Table_Pendant_AmbientAmber",Vector3(-1.06,2.65,-0.35),Vector3(-0.42,-0.09,0.0),Color(1.0,0.82,0.65),1.15,78.0,6.2,false,0.10)
    _spot(root,"Table_Pendant_KeyWarmWhite",Vector3(0.28,2.7,0.05),Vector3(0.10,-0.08,0.0),Color(1.0,0.88,0.73),1.17,76.0,6.3,true,0.14)
    _spot(root,"Table_Pendant_BackAmber",Vector3(1.34,2.52,-0.95),Vector3(0.40,0.0,-0.4),Color(1.0,0.77,0.57),0.88,81.0,6.0,false,0.08)
    # Broad diffuse fill models multiple wood/wall bounce paths, without
    # flattening everything into cold green or overexposing the hand.
    _omni(root,"WallBounce_AmberBar",Vector3(-2.5,2.15,-2.7),Color(1.0,0.77,0.57),0.58,6.0)
    _omni(root,"WallBounce_SoftGold",Vector3(1.8,1.5,1.5),Color(1.0,0.83,0.71),0.28,5.5)
    _omni(root,"LowRoomBounce_NearFloor",Vector3(-0.6,0.75,0.75),Color(0.92,0.84,0.75),0.25,4.7)
    _omni(root,"Doorway_MutedNeutralContrast",Vector3(2.4,1.95,1.75),Color(0.92,0.88,0.82),0.16,6.2)
    _spot(root,"BackBar_ShelfWarm",Vector3(-1.6,2.35,-2.5),Vector3(-1.1,1.1,-2.5),Color(1.0,0.79,0.61),0.66,83.0,4.9,false,0.05)
    _spot(root,"Counter_EdgeReflectedGlow",Vector3(1.75,1.85,-2.15),Vector3(0.1,0.8,-1.8),Color(1.0,0.85,0.68),0.52,78.0,5.4,false,0.03)
    root.visible = false
    return {"root":root,"environment":env}

static func _spot(root:Node3D, label:String, pos:Vector3, target:Vector3, tint:Color, energy:float, spread:float, reach:float, shadow:bool, specular:float) -> void:
    var light := SpotLight3D.new()
    light.name=label
    light.position=pos
    light.light_color=tint
    light.light_energy=energy
    light.light_indirect_energy=1.25
    light.spot_range=reach
    light.spot_angle=spread
    light.spot_attenuation=1.65
    light.shadow_enabled=shadow
    light.light_size=0.45
    light.light_specular=specular
    root.add_child(light)
    light.look_at(target,Vector3.UP)

static func _omni(root:Node3D, label:String, pos:Vector3, tint:Color, energy:float, reach:float) -> void:
    var light:=OmniLight3D.new()
    light.name=label
    light.position=pos
    light.light_color=tint
    light.light_energy=energy
    light.light_indirect_energy=1.1
    light.omni_range=reach
    light.light_specular=0.08
    light.shadow_enabled=false
    root.add_child(light)
