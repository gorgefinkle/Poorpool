shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Full image-based PBR on original source geometry. Mesh silhouettes and
// collisions are untouched. Height map drives conservative view parallax;
// no claim of physical vertex displacement or self-shadowing is made.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D height_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metalness_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float metallic_factor : hint_range(0.0, 1.0) = 0.0;
uniform float normal_strength : hint_range(0.0,1.0) = 0.15;
uniform float uv_tiling : hint_range(0.01,12.0) = 1.0;
uniform float blend_sharpness : hint_range(1.0,8.0) = 2.0;
uniform float parallax_depth : hint_range(0.0,0.02) = 0.001;
uniform bool use_ao = false;
uniform float ao_strength : hint_range(0.0,1.0) = 0.25;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 w = pow(abs(normalize(wn)),vec3(blend_sharpness));
	w /= max(w.x+w.y+w.z,0.0001);
	vec3 p = wp*uv_tiling;
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec2 uvx = vec2(p.z * sign(n.x), p.y);
	vec2 uvy = vec2(p.x * sign(n.y), p.z);
	vec2 uvz = vec2(p.x * -sign(n.z), p.y);
	// One conservative view-dependent offset per plane. Unlike native
	// StandardMaterial3D height, this works with triplanar texturing.
	float hx = texture(height_tex,uvx).r - 0.5;
	float hy = texture(height_tex,uvy).r - 0.5;
	float hz = texture(height_tex,uvz).r - 0.5;
	uvx += vec2(v.z * sign(n.x),v.y) * (hx * parallax_depth / max(abs(v.x),0.45));
	uvy += vec2(v.x * sign(n.y),v.z) * (hy * parallax_depth / max(abs(v.y),0.45));
	uvz += vec2(-v.x * sign(n.z),v.y) * (hz * parallax_depth / max(abs(v.z),0.45));
	vec3 c = texture(albedo_tex,uvx).rgb*w.x + texture(albedo_tex,uvy).rgb*w.y + texture(albedo_tex,uvz).rgb*w.z;
	float r = texture(roughness_tex,uvx).r*w.x + texture(roughness_tex,uvy).r*w.y + texture(roughness_tex,uvz).r*w.z;
	float m = texture(metalness_tex,uvx).r*w.x + texture(metalness_tex,uvy).r*w.y + texture(metalness_tex,uvz).r*w.z;
	float a = texture(ao_tex,uvx).r*w.x + texture(ao_tex,uvy).r*w.y + texture(ao_tex,uvz).r*w.z;
	vec3 nx = texture(normal_tex,uvx).rgb*2.0 - 1.0;
	vec3 ny = texture(normal_tex,uvy).rgb*2.0 - 1.0;
	vec3 nz = texture(normal_tex,uvz).rgb*2.0 - 1.0;
	vec3 xx = normalize(vec3(nx.z * sign(n.x),nx.y,nx.x * sign(n.x)));
	vec3 yy = normalize(vec3(ny.x * sign(n.y),ny.z * sign(n.y),ny.y));
	vec3 zz = normalize(vec3(-nz.x * sign(n.z),nz.y,nz.z * sign(n.z)));
	vec3 mapped = normalize(xx*w.x+yy*w.y+zz*w.z);
	vec3 nw = normalize(mix(n,mapped,normal_strength));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw,0.0)).xyz);
	ALBEDO = c*tint.rgb;
	ROUGHNESS = clamp(r,0.07,1.0);
	METALLIC = metallic_factor * m;
	AO = use_ao ? mix(1.0,a,ao_strength) : 1.0;
}
