extends RefCounted
## R27 — consistent world illumination for the player editor and native review.
## No additional visible geometry, texture-based metal or changed table materials.
## Forward+ enables SDFGI and SSIL; Compatibility preserves procedural sky IBL
## and soft wide fill. SSR and local probes were rejected to avoid dark outlines.

static func install(parent: Node3D, center: Vector3 = Vector3.ZERO) -> Dictionary:
	var light_root := Node3D.new()
	light_root.name = "Poolgot_R27_StudioIllumination"
	parent.add_child(light_root)
	light_root.position = center

	var enode := WorldEnvironment.new()
	enode.name = "R27_IndirectEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.12, 0.15)
	var sky := Sky.new()
	# Procedural HDR studio environment. It changes *lighting* and reflections,
	# not the graphite or wood material maps. Two broad luminous panels give
	# surfaces structured reflections; an elevated lower hemisphere supplies
	# softer physically-plausible environmental bounce.
	var sky_shader := Shader.new()
	sky_shader.code = """shader_type sky;
void sky() {
    vec3 d = normalize(EYEDIR);
    float horizon = smoothstep(-0.55, 0.60, d.y);
    vec3 ambient = mix(vec3(0.24,0.27,0.32), vec3(0.37,0.46,0.56), horizon);
    vec3 softbox_a = normalize(vec3(-0.55, 0.73, 0.36));
    vec3 softbox_b = normalize(vec3(0.62, 0.53, -0.55));
    float key = pow(max(0.0, dot(d,softbox_a)), 23.0);
    float bounce = pow(max(0.0, dot(d,softbox_b)), 15.0);
    COLOR = ambient + vec3(0.63,0.69,0.73)*key + vec3(0.24,0.23,0.20)*bounce;
}
"""
	var skymat := ShaderMaterial.new()
	skymat.shader = sky_shader
	sky.sky_material = skymat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 1.02
	env.ambient_light_sky_contribution = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# Tone down over-aggressive black contact occlusion at the pocket lip.
	env.ssao_enabled = true
	env.ssao_radius = 0.42
	env.ssao_intensity = 0.62
	env.ssao_power = 1.3

	# Forward+ indirect-lighting effects; disabled in Compatibility rendering.
	# Scene dimensions are ~2.3m, so default 0.2m SDFGI voxels would lose
	# every thin rail / receiver surface. Use a finer 0.045m cascade cell.
	var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
	# R50: SDFGI turned the whole zero-thickness felt black once its cascades
	# converged (verified: felt RGB 5,4,2 with it on, 66,108,51 with it off). SSIL/SSAO,
	# reflections and the lamps carry the lighting instead, and it is far cheaper.
	env.sdfgi_enabled = false
	env.sdfgi_min_cell_size = 0.045
	env.sdfgi_cascades = 3
	env.sdfgi_use_occlusion = true
	env.sdfgi_read_sky_light = true
	env.sdfgi_energy = 1.12
	env.sdfgi_bounce_feedback = 0.55
	env.ssil_enabled = forward_plus
	env.ssil_radius = 0.7
	env.ssil_intensity = 0.85
	env.ssil_normal_rejection = 1.0
	env.ssr_enabled = false
	enode.environment = env
	light_root.add_child(enode)

	var sun := DirectionalLight3D.new()
	sun.name = "R27_SoftStudioKey"
	sun.rotation_degrees = Vector3(-56, 33, 0)
	sun.light_energy = 1.08
	sun.light_indirect_energy = 1.35
	sun.shadow_enabled = true
	sun.light_angular_distance = 1.0 if forward_plus else 0.0
	light_root.add_child(sun)

	var top_fill := OmniLight3D.new()
	top_fill.name = "R27_LargeOverheadFill"
	top_fill.position = Vector3(-1.25, 2.70, -0.70)
	top_fill.light_color = Color(0.92, 0.95, 1.0)
	top_fill.light_energy = 0.19
	top_fill.light_specular = 0.0
	top_fill.light_indirect_energy = 1.25
	top_fill.omni_range = 7.0
	top_fill.shadow_enabled = false
	top_fill.light_size = 0.65
	light_root.add_child(top_fill)

	var warm_bounce := OmniLight3D.new()
	warm_bounce.name = "R27_WarmOppositeSideBounce"
	warm_bounce.position = Vector3(1.15, 1.65, 1.60)
	warm_bounce.light_color = Color(1.0, 0.91, 0.80)
	warm_bounce.light_energy = 0.10
	warm_bounce.light_specular = 0.0
	warm_bounce.light_indirect_energy = 1.0
	warm_bounce.omni_range = 5.0
	warm_bounce.shadow_enabled = false
	warm_bounce.light_size = 0.55
	light_root.add_child(warm_bounce)

	# A local reflection probe was evaluated but rejected: on this open table it
	# captures dark table undersides and introduces false black outlines around
	# polished pocket rims. Retain sky-based IBL; Forward+ adds SDFGI/SSIL.
	return {"root": light_root, "environment": env}

static func move_to(rig: Dictionary, center: Vector3) -> void:
	if rig.has("root"):
		(rig["root"] as Node3D).position = center

static func refresh_after_geometry_edit(rig: Dictionary) -> void:
	# SDFGI treats course geometry as static per update. An editor rebuild moves
	# or replaces it, so force the cached distance field to rebuild afterward.
	if not rig.has("environment"):
		return
	var env: Environment = rig["environment"]
	if env.sdfgi_enabled:
		env.sdfgi_enabled = false
		env.sdfgi_enabled = true
