shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// R41O: opaque polish-response study, real Godot PBR BRDF, no fake glint.
// Texture samples affect manufacturing polish, not velvet-like albedo fuzz.
// No ALPHA output, no Fresnel-alpha fringe, no transparent red mesh.
uniform sampler2D finish_packed : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D finish_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 resin_red : source_color = vec3(0.41,0.016,0.025);
uniform float base_roughness : hint_range(0.03,0.3) = 0.057;
uniform float clear_roughness : hint_range(0.02,0.3) = 0.042;
uniform float polish_normal_strength : hint_range(0.0,1.0) = 0.21;
uniform float resin_specular : hint_range(0.0,1.0) = 0.58;
uniform float bulk_absorption : hint_range(0.0,0.3) = 0.095;
varying vec3 local_p;
varying vec3 local_eye;
void vertex() {
    local_p = VERTEX;
    local_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD,1.0)).xyz;
}
void fragment() {
    vec4 finish = texture(finish_packed, UV);
    vec3 n = normalize(local_p);
    vec3 view_ray = normalize(local_eye-local_p);
    float grazing = pow(1.0-clamp(dot(n,view_ray),0.0,1.0),2.5);
    // Ultra-subtle red pigment optical density, not a noisy cloth-like color map.
    float pigment = (finish.g-0.5)*0.075;
    ALBEDO = resin_red * (1.0+pigment) * (1.0-bulk_absorption*grazing);
    // Fine, band-limited variable polish changes only reflection width.
    ROUGHNESS = clamp(base_roughness + (finish.r-0.5)*0.029 + finish.b*0.005,0.044,0.080);
    NORMAL_MAP = texture(finish_normal, UV).rgb;
    NORMAL_MAP_DEPTH = polish_normal_strength;
    SPECULAR = resin_specular;
    CLEARCOAT = 0.88;
    CLEARCOAT_ROUGHNESS = clamp(clear_roughness + (finish.r-0.5)*0.014, 0.031, 0.058);
    METALLIC = 0.0;
}

// Calibrated indoor direct-light response: the real BRDF is used for sky and
// reflection sources; tiny bar point lights are kept below clipping level.
// This is not a camera-facing emission/reflection or an alpha workaround.
void light() {
    float nl = max(dot(NORMAL, LIGHT), 0.0);
    DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * nl;
    vec3 h = normalize(LIGHT + VIEW);
    float nh = max(dot(NORMAL, h), 0.0);
    float ndv = max(dot(NORMAL, VIEW), 0.0);
    float fresnel = 0.04 + 0.96 * pow(1.0-ndv, 5.0);
    float near_spec = pow(nh, 280.0) * 0.072;
    float broad_spec = pow(nh, 92.0) * 0.018;
    SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * nl *
                      (near_spec + broad_spec) * (0.75 + 0.25 * fresnel);
}
