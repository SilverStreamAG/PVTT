shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// PVTT Gemstone Polyhedral Dice Shader (inspired by Cetus optical ray-volume design)
// 5-layer optical model:
// 1. Analytic convex polyhedron internal ray-exit (2-bounce refraction + TIR)
// 2. Beer-Lambert spectral absorption + back-facet edge fillet & dispersion
// 3. 3 internal iridescent crystal cleavage leaves + 10 drifting micro-inclusions
// 4. Crisp fwidth-antialiased studio softbox catchlights on polished facets
// 5. Metallic beveled edge trim + clearcoat gloss

uniform vec3 gem_dark : source_color = vec3(0.015, 0.045, 0.110);
uniform vec3 gem_body : source_color = vec3(0.040, 0.165, 0.340);
uniform vec3 gem_vein : source_color = vec3(0.110, 0.560, 0.720);
uniform vec3 gem_light : source_color = vec3(0.680, 0.930, 1.000);
uniform vec3 edge_metal_color : source_color = vec3(0.840, 0.680, 0.360);
uniform float edge_metal_strength : hint_range(0.0, 1.0) = 0.78;
uniform float gem_core : hint_range(0.1, 2.0) = 0.65;
uniform float gem_power : hint_range(0.0, 2.0) = 0.25;
uniform int plane_count = 20;
uniform vec4 gem_planes[20]; // xyz = outward unit normal, w = plane distance dot(center, n)

varying vec3 v_local_pos;
varying vec3 v_local_eye;
varying vec3 v_local_normal;
varying vec3 v_axis_x;
varying vec3 v_axis_y;
varying vec3 v_axis_z;
varying float v_edge_dist;
varying float v_bevel_mask;

struct GemWall {
	float t;
	vec3 n;
	float edge;
};

void vertex() {
	v_local_pos = VERTEX;
	v_local_normal = normalize(NORMAL);
	v_edge_dist = COLOR.r;
	v_bevel_mask = COLOR.g;

	v_axis_x = normalize(MODEL_MATRIX[0].xyz);
	v_axis_y = normalize(MODEL_MATRIX[1].xyz);
	v_axis_z = normalize(MODEL_MATRIX[2].xyz);

	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam_world = INV_VIEW_MATRIX[3].xyz;
	vec3 world_eye = cam_world - world_pos;
	mat3 inv_rot = transpose(mat3(v_axis_x, v_axis_y, v_axis_z));
	v_local_eye = inv_rot * world_eye;
}

GemWall gem_exit(vec3 origin, vec3 ray) {
	GemWall best;
	best.t = 20.0;
	best.n = vec3(0.0, 1.0, 0.0);
	best.edge = 20.0;
	float second_t = 20.0;

	for (int i = 0; i < 20; i++) {
		if (i >= plane_count) {
			break;
		}
		vec4 pl = gem_planes[i];
		float a = dot(pl.xyz, ray);
		if (a > 0.0001) {
			float dist = (pl.w - dot(origin, pl.xyz)) / a;
			if (dist < best.t) {
				second_t = best.t;
				best.t = dist;
				best.n = pl.xyz;
			} else {
				second_t = min(second_t, dist);
			}
		}
	}
	best.edge = max(0.0, second_t - best.t) * max(0.18, dot(best.n, ray));
	return best;
}

float gem_fresnel(float nv) {
	return 0.049 + 0.951 * pow(1.0 - clamp(nv, 0.0, 1.0), 5.0);
}

float gem_fillet(float d, float width) {
	return 1.0 - smoothstep(width, width + max(0.002, fwidth(d)), d);
}

vec3 gem_studio(vec3 local_dir, float blur) {
	vec3 w = normalize(mat3(v_axis_x, v_axis_y, v_axis_z) * local_dir);
	// Overhead warm studio dome + cool rim band + deep tabletop bounce
	float up = smoothstep(-0.25, 0.92, w.y);
	vec3 dome = mix(vec3(0.04, 0.06, 0.10), vec3(0.72, 0.84, 0.96), up);
	// Warm softbox lobe
	float key_lobe = pow(max(0.0, dot(w, normalize(vec3(0.45, 0.78, 0.42)))), mix(26.0, 6.0, blur));
	// Cool arcane rim lobe
	float rim_lobe = pow(max(0.0, dot(w, normalize(vec3(-0.72, 0.45, -0.52)))), mix(18.0, 5.0, blur));
	// Warm candle accent lobe
	float warm_lobe = pow(max(0.0, dot(w, normalize(vec3(0.68, 0.25, -0.68)))), mix(14.0, 4.0, blur));
	return dome + vec3(1.15, 0.98, 0.82) * key_lobe * 1.15
		+ vec3(0.58, 0.86, 1.05) * rim_lobe * 0.85
		+ vec3(1.05, 0.72, 0.38) * warm_lobe * 0.55;
}

// Sharp rectangular studio softbox reflections for cut-gem facet contrast
vec3 gem_catchlight(vec3 local_n, vec3 local_eye) {
	vec3 local_r = reflect(-local_eye, local_n);
	vec3 r = normalize(mat3(v_axis_x, v_axis_y, v_axis_z) * local_r);
	vec3 sum = vec3(0.0);

	// Softbox 1: Main warm overhead-right key card
	vec3 c1_n = normalize(vec3(0.36, 0.86, 0.35));
	vec3 c1_r = normalize(cross(vec3(0.0, 0.0, 1.0), c1_n));
	vec3 c1_u = cross(c1_n, c1_r);
	float f1 = max(dot(r, c1_n), 0.001);
	float d1 = max(abs(dot(r, c1_r)) / (0.34 * f1), abs(dot(r, c1_u)) / (0.24 * f1));
	float aa1 = max(0.035, fwidth(d1));
	sum += vec3(1.05, 0.97, 0.86) * (1.0 - smoothstep(1.0 - aa1, 1.0 + aa1, d1)) * step(0.55, f1) * 0.75;

	// Softbox 2: Cool left-back strip light
	vec3 c2_n = normalize(vec3(-0.62, 0.62, -0.48));
	vec3 c2_r = normalize(cross(vec3(0.0, 1.0, 0.0), c2_n));
	vec3 c2_u = cross(c2_n, c2_r);
	float f2 = max(dot(r, c2_n), 0.001);
	float d2 = max(abs(dot(r, c2_r)) / (0.42 * f2), abs(dot(r, c2_u)) / (0.14 * f2));
	float aa2 = max(0.035, fwidth(d2));
	sum += vec3(0.62, 0.88, 1.05) * (1.0 - smoothstep(1.0 - aa2, 1.0 + aa2, d2)) * step(0.55, f2) * 0.65;

	// Softbox 3: Small warm specular kicker
	vec3 c3_n = normalize(vec3(-0.22, 0.92, 0.32));
	vec3 c3_r = normalize(cross(vec3(1.0, 0.0, 0.0), c3_n));
	vec3 c3_u = cross(c3_n, c3_r);
	float f3 = max(dot(r, c3_n), 0.001);
	float d3 = max(abs(dot(r, c3_r)) / (0.18 * f3), abs(dot(r, c3_u)) / (0.18 * f3));
	float aa3 = max(0.035, fwidth(d3));
	sum += vec3(1.10, 0.92, 0.70) * (1.0 - smoothstep(1.0 - aa3, 1.0 + aa3, d3)) * step(0.62, f3) * 0.55;

	return sum;
}

// Internal mineral cleavage foil leaf with sweeping specular sheen
vec3 gem_leaf(vec3 origin, vec3 ray, float limit, vec3 center, vec3 long_axis,
		vec3 normal_hint, vec2 sz, float phase, vec3 absorption) {
	vec3 axis = normalize(long_axis);
	vec3 side = normalize(cross(axis, normal_hint));
	vec3 n = cross(side, axis);
	float alignment = dot(n, ray);
	if (abs(alignment) < 0.035) {
		return vec3(0.0);
	}
	float t = dot(center - origin, n) / alignment;
	if (t <= 0.0 || t >= limit) {
		return vec3(0.0);
	}
	vec3 hit = origin + ray * t - center;
	vec2 coord = vec2(dot(hit, side) / sz.x, dot(hit, axis) / sz.y);
	float v = coord.y;
	float u = coord.x;
	float width = max(0.0, 1.0 - abs(v)) * (0.91 - 0.23 * v);
	float ledge = floor(v * 8.7 + 1.45 * sin(4.1 * v + phase));
	width *= 0.83 + 0.20 * fract(sin(ledge * 40.63 + phase) * 2371.72);
	u += 0.12 * sin(v * 4.7 + phase) + 0.058 * sin(v * 12.5 + phase);
	float gap = width - abs(u);
	float aa = max(0.015, fwidth(u) * 0.75);
	float mask = smoothstep(-aa, aa, gap);
	if (mask <= 0.0) {
		return vec3(0.0);
	}
	float cuts = v * 4.5 + u * 0.90 + 0.38 * sin(3.6 * v + phase) + 0.15 * sin(4.2 * u + phase);
	float step_id = floor(cuts);
	float seam = min(fract(cuts), 1.0 - fract(cuts));
	float striation = 1.0 - smoothstep(0.025, 0.10 + fwidth(cuts), seam);
	float sparkle = 0.5 + 0.5 * sin(2.09 * step_id + 3.2 * dot(ray, side) + phase);
	float beam_pos = 0.69 * sin(TIME * 0.59 + phase * 0.45);
	float sweep = exp(-9.6 * (v - beam_pos) * (v - beam_pos));
	float edge = exp(-22.0 * max(gap, 0.0));
	float spine = exp(-19.0 * abs(u + 0.09 * sin(4.1 * v + phase))) * (1.0 - min(1.0, abs(v)));
	float chips = fract(sin(dot(floor(vec2(5.2 * u + v, 17.4 * v)), vec2(34.45, 71.16))) * 3137.19);
	float sparkle_island = smoothstep(0.62, 0.95, chips) * sweep;
	float light = (0.11 + 0.43 * sparkle) * (0.13 + 0.61 * sweep) + edge * 0.58 + striation * 0.12 + spine * 0.30;
	return exp(-absorption * t * 0.68) * mask * (
		gem_vein * (0.09 + light * 0.72) +
		gem_light * (0.15 * edge + 0.20 * sweep * sparkle + 0.08 * striation + 0.22 * sparkle_island)
	);
}

// 10 drifting luminous micro-inclusions suspended inside the gemstone volume
vec3 gem_inclusions(vec3 origin, vec3 ray, float limit, vec3 absorption) {
	vec3 glow = vec3(0.0);
	for (int i = 0; i < 10; i++) {
		float fi = float(i);
		float phase = fi * 2.17 + 0.7;
		vec3 seed_pos = vec3(
			sin(fi * 12.9898 + 1.3) * 0.36,
			cos(fi * 78.233 + 2.1) * 0.36,
			sin(fi * 37.719 + 4.7) * 0.36
		);
		float seed_r = 0.022 + 0.018 * fract(sin(fi * 91.7) * 43758.5);
		vec3 offset = vec3(
			0.032 * sin(phase + TIME * 0.44),
			0.048 * sin(phase * 0.84 + TIME * 0.36),
			0.030 * cos(phase + TIME * 0.41)
		);
		vec3 to = seed_pos + offset - origin;
		float t = clamp(dot(to, ray), 0.0, limit);
		vec3 delta = to - ray * t;
		float d = length(delta * vec3(0.86, 1.28, 1.08));
		float aa = max(0.002, fwidth(d) * 0.7);
		float inside = 1.0 - smoothstep(seed_r - aa, seed_r + aa, d);
		float inner = exp(-4.2 * d * d / (seed_r * seed_r));
		float glint = 0.28 + 0.72 * pow(0.5 + 0.5 * sin(phase + dot(ray, vec3(7.0, 4.0, 5.0)) + TIME * 0.54), 3.0);
		vec3 tint = (i == 2 || i == 7) ? edge_metal_color * 1.15 : gem_light;
		glow += tint * (0.24 * inside + inner * 0.86) * glint * exp(-absorption * t * 0.75);
	}
	return glow;
}

vec3 gem_volume(vec3 face_normal, float face_edge) {
	vec3 eye = normalize(v_local_eye);
	float bead = 1.0 - smoothstep(0.01, 0.14, face_edge);
	vec3 n = normalize(mix(face_normal, normalize(v_local_pos), bead * 0.24));

	// First refraction into the gemstone (IOR = 1.57)
	vec3 ray = refract(-eye, n, 1.0 / 1.57);
	vec3 start = v_local_pos + ray * 0.002;
	GemWall back = gem_exit(start, ray);
	vec3 back_point = start + ray * back.t;
	vec3 bounce = reflect(ray, back.n);
	vec3 exit_ray = refract(ray, -back.n, 1.57);
	bool internal_refl = dot(exit_ray, exit_ray) < 0.01;
	float internal_mix = internal_refl ? 0.95 : gem_fresnel(dot(ray, back.n));
	vec3 through = gem_studio(internal_refl ? bounce : exit_ray, 0.08);
	float back_rim = gem_fillet(back.edge, 0.014);

	// Second internal bounce
	GemWall second = gem_exit(back_point + bounce * 0.003, bounce);
	vec3 exit2 = refract(bounce, -second.n, 1.57);
	vec3 next_ray = dot(exit2, exit2) < 0.01 ? reflect(bounce, second.n) : exit2;
	vec3 second_color = gem_studio(next_ray, 0.12);
	second_color += gem_light * gem_fillet(second.edge, 0.016) * 0.30;

	// Beer-Lambert volume absorption
	vec3 filter_col = max(vec3(0.018), gem_vein);
	filter_col /= max(max(filter_col.r, filter_col.g), filter_col.b);
	vec3 absorption = 0.26 + (1.0 - pow(filter_col, vec3(0.59))) * 1.75;
	vec3 transmit = exp(-absorption * (back.t / max(gem_core, 0.1) + 0.18));
	float back_light = 0.50 + 0.50 * abs(dot(back.n, normalize(vec3(0.51, 0.33, 0.79))));
	vec3 bounce_tint = exp(-absorption * (second.t / max(gem_core, 0.1)) * 0.65);

	vec3 studio = mix(through, second_color * bounce_tint, internal_mix);
	studio /= 1.0 + 0.75 * max(max(studio.r, studio.g), studio.b);
	vec3 dye = 0.24 + 0.76 * pow(filter_col, vec3(0.48));
	vec3 col = studio * transmit * dye * 1.25 + gem_body * (0.08 + 0.22 * back_light);

	// Back-facet edge rim highlight + subtle chromatic dispersion band
	col += back_rim * transmit * (gem_light * 0.36 + edge_metal_color * 0.12) * back_light;
	float disp_band = exp(-65.0 * abs(back.edge - 0.028)) * (1.0 - back_rim);
	col += transmit * gem_vein * disp_band * 0.24;

	// Internal crystal leaves + drifting inclusions + pulsing core
	float depth = back.t / max(gem_core, 0.1);
	vec3 o = start / max(gem_core, 0.1);
	vec3 inside = gem_leaf(o, ray, depth, vec3(-0.15, -0.11, -0.05), vec3(0.76, 0.52, -0.35),
		vec3(-0.16, 0.41, 1.0), vec2(0.115, 0.42), 0.46, absorption);
	inside += gem_leaf(o, ray, depth, vec3(-0.20, -0.09, -0.13), vec3(0.44, 0.73, 0.31),
		vec3(0.59, 0.12, 0.97), vec2(0.062, 0.34), 2.60, absorption);
	inside += gem_leaf(o, ray, depth, vec3(-0.10, -0.19, 0.02), vec3(0.85, 0.18, 0.33),
		vec3(-0.22, 0.22, 0.90), vec2(0.052, 0.30), 4.60, absorption);
	inside += gem_inclusions(o, ray, depth, absorption);

	float sweep = sin(TIME * 0.53);
	vec3 core_p = vec3(-0.08 + 0.15 * sweep, -0.08 + 0.07 * cos(TIME * 0.53), 0.03);
	float t_core = clamp(dot(core_p - o, ray), 0.0, depth);
	vec3 local_c = o + ray * t_core - core_p;
	float focus = exp(-dot(local_c * vec3(3.9, 6.9, 4.5), local_c * vec3(3.9, 6.9, 4.5)));
	inside += gem_vein * focus * (0.14 + 0.11 * sweep + 0.26 * gem_power);

	col += (inside * 1.15) * (1.0 + gem_power * 0.35);

	float grazing = 1.0 - clamp(dot(eye, n), 0.0, 1.0);
	col *= 1.0 - 0.50 * pow(grazing, 2.1) - 0.14 * bead;
	return col * (1.0 - gem_fresnel(dot(eye, n)) * 0.60) + gem_dark * 0.18;
}

void fragment() {
	vec3 face_n = normalize(v_local_normal);
	vec3 eye = normalize(v_local_eye);

	// Metallic chamfered edge frame blend
	float trim = clamp(v_bevel_mask * edge_metal_strength, 0.0, 1.0);

	vec3 gem_col = gem_volume(face_n, v_edge_dist);
	vec3 catchlight = gem_catchlight(face_n, eye);
	float fres = gem_fresnel(dot(eye, face_n));

	// Gem face surface + studio softbox glints
	vec3 gem_emissive = gem_col + catchlight * (0.38 + 0.62 * fres);

	// Metallic bevel frame (burnished brass/silver edge)
	vec3 rim_studio = gem_studio(reflect(-eye, face_n), 0.18);
	vec3 metal_albedo = edge_metal_color;
	vec3 metal_emissive = edge_metal_color * rim_studio * 0.24;

	ALBEDO = mix(gem_dark * 0.08, metal_albedo, trim);
	METALLIC = mix(0.06, 0.88, trim);
	ROUGHNESS = mix(0.06, 0.24, trim);
	SPECULAR = mix(0.65, 0.85, trim);
	CLEARCOAT = mix(1.0, 0.35, trim);
	CLEARCOAT_ROUGHNESS = mix(0.04, 0.18, trim);
	EMISSION = mix(gem_emissive, metal_emissive, trim);
}
