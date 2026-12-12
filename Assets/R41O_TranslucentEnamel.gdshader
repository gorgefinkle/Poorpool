shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;
// R41O: ONE independent curved enamel rendering pass over an opaque red core.
// Soft-edge transparency and mild optical density: NO outer transparent red shell.
uniform sampler2D numeral_mask : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 ivory : source_color = vec3(0.95,0.887,0.775);
uniform vec3 black_pigment : source_color = vec3(0.021,0.015,0.019);
uniform float enamel_opacity : hint_range(0.70,1.0) = 0.952;
uniform float enamel_roughness : hint_range(0.03,0.35) = 0.076;
uniform float ink_roughness : hint_range(0.03,0.35) = 0.061;
uniform float polish_coat_roughness : hint_range(0.03,0.3) = 0.055;
uniform float enamel_specular : hint_range(0.0,1.0) = 0.58;
uniform float ink_specular : hint_range(0.0,1.0) = 0.61;
uniform float diffusion_amount : hint_range(0.0,0.20) = 0.085;
uniform float optical_density : hint_range(0.0,0.2) = 0.13;
varying vec3 p;
varying vec3 eye;
void vertex(){p=VERTEX;eye=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.0)).xyz;}
void fragment(){
    vec3 n = normalize(p);
    vec2 uv = 0.5+vec2(p.x*sign(n.z),p.y)/0.019;
    float raw = texture(numeral_mask,clamp(uv,vec2(0.0),vec2(1.0))).a;
    float aa = max(fwidth(raw)*0.72,0.005);
    float ink = smoothstep(0.5-aa,0.5+aa,raw);
    float diffuse_ink = textureLod(numeral_mask,clamp(uv,vec2(0.0),vec2(1.0)),2.4).a;
    float near_ink = max(0.0,diffuse_ink-ink);
    float angle = atan(length(n.xy),abs(n.z));
    // Feather the final 1% of the curved cap. End alpha ZERO at outermost
    // geometry edge, preventing the previous hard transparency halo/shimmer.
    float edge_fade = 1.0 - smoothstep(0.296,0.309,angle);
    float ndv=clamp(dot(n,normalize(eye-p)),0.0,1.0);
    float optical_path=pow(1.0-ndv,2.2);
    vec3 creamy=ivory*(1.0-optical_density*optical_path);
    // A hint of subsurface ink diffusion inside the ivory. The 3 stays crisp.
    creamy *= (1.0-near_ink*diffusion_amount);
    ALBEDO=mix(creamy,black_pigment,ink);
    ROUGHNESS=mix(enamel_roughness,ink_roughness,ink);
    SPECULAR=mix(enamel_specular,ink_specular,ink);
    CLEARCOAT=mix(0.62,0.80,ink);
    CLEARCOAT_ROUGHNESS=polish_coat_roughness;
    METALLIC=0.0;
    SSS_STRENGTH = 0.025 * (1.0-ink);
    // Ivory has an actual, narrow controlled alpha pass; the black inlay is
    // nearly opaque. No second stacked transparent shell to shimmer with it.
    ALPHA=mix(enamel_opacity,0.996,ink)*edge_fade;
}

// Enamel keeps an independent soft, controlled indoor glint; never shares
// the red body's direct-light response or its opacity.
void light() {
    float nl = max(dot(NORMAL, LIGHT), 0.0);
    DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * nl;
    vec3 h = normalize(LIGHT + VIEW);
    float nh = max(dot(NORMAL, h), 0.0);
    SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * nl *
                      (pow(nh, 215.0)*0.066 + pow(nh, 85.0)*0.012);
}
