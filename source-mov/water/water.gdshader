shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.17, 0.46, 0.52, 0.62);
uniform vec3 sky_tint : source_color = vec3(0.56, 0.71, 0.86);
uniform float wave_height : hint_range(0.0, 1.0) = 0.06;
uniform float wave_scale : hint_range(0.01, 5.0) = 0.35;
uniform float wave_speed : hint_range(0.0, 5.0) = 0.8;
uniform float normal_strength : hint_range(0.0, 3.0) = 0.4;
uniform float ripple_scale : hint_range(0.1, 10.0) = 3.0;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.12;
uniform float fresnel_power : hint_range(0.5, 12.0) = 5.0;
uniform float fresnel_boost : hint_range(0.0, 1.0) = 0.5;
uniform float opacity : hint_range(0.0, 1.0) = 0.72;
uniform float roughness_base : hint_range(0.0, 1.0) = 0.07;

varying vec3 world_pos;

float wave_sum(vec2 p, float t) {
	float h = sin(p.x * wave_scale + t * wave_speed);
	h += sin(p.y * wave_scale * 1.7 + t * wave_speed * 1.31) * 0.5;
	h += sin((p.x + p.y) * wave_scale * 2.31 + t * wave_speed * 0.73) * 0.25;
	return h / 1.75;
}

float ripple_sum(vec2 p, float t) {
	float r = sin(p.x * ripple_scale + t * 1.9);
	r += sin(p.y * ripple_scale * 1.23 - t * 1.4) * 0.7;
	return r / 1.7;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = wave_sum(world_pos.xz, TIME) * wave_height;
	VERTEX.y += h;
}

void fragment() {
	vec2 p = world_pos.xz;
	float e = 0.06;

	float h0 = wave_sum(p, TIME) + ripple_sum(p, TIME) * ripple_strength;
	float hx = wave_sum(p + vec2(e, 0.0), TIME) + ripple_sum(p + vec2(e, 0.0), TIME) * ripple_strength;
	float hz = wave_sum(p + vec2(0.0, e), TIME) + ripple_sum(p + vec2(0.0, e), TIME) * ripple_strength;

	vec3 n_world = normalize(vec3(-(hx - h0) / e * normal_strength, 1.0, -(hz - h0) / e * normal_strength));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, fresnel_power);

	ALBEDO = mix(shallow_color.rgb, sky_tint, fresnel * 0.55);
	ALPHA = clamp(opacity + fresnel * fresnel_boost, 0.0, 0.98);
	ROUGHNESS = clamp(roughness_base + fresnel * 0.12, 0.0, 1.0);
	SPECULAR = 0.75;
	METALLIC = 0.0;
	EMISSION = sky_tint * fresnel * 0.22;
}
