shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Cetus 工艺级宝石切面光学着色器（完整复刻 4 棚拍柔光灯箱 + 凸多面体二次折反射 + 背面刻字折射透视 + 3层解理面 + 12包裹体 + 烫金纹样图集）

uniform sampler2D cetus_atlas : source_color, filter_linear_mipmap, repeat_disable;

uniform vec4 gem_dark : source_color = vec4(0.043, 0.094, 0.220, 1.0);   // #0b1838
uniform vec4 gem_body : source_color = vec4(0.082, 0.310, 0.518, 1.0);   // #154f84
uniform vec4 gem_vein : source_color = vec4(0.157, 0.682, 0.769, 1.0);   // #28aec4
uniform vec4 gem_light : source_color = vec4(0.698, 0.941, 0.875, 1.0);  // #b2f0df

uniform int plane_count = 20;
uniform vec4 gem_planes[20];
uniform vec4 gem_back_u[20];
uniform vec4 gem_back_v[20];
uniform mat3 gem_frame = mat3(1.0);
uniform float gem_core = 0.99;
uniform float die_scale = 0.65;
uniform float gem_power = 0.0;

varying vec3 v_gem_point;
varying vec3 v_gem_eye;
varying vec3 v_axis_x;
varying vec3 v_axis_y;
varying vec3 v_world_geo_normal;
varying vec3 v_world_pos;
varying float v_face_edge;

struct GemWall {
	float t;
	vec3 n;
	float edge;
	int face;
};

void vertex() {
	v_gem_point = VERTEX / max(die_scale, 0.001);
	v_face_edge = COLOR.r;

	v_axis_x = normalize(MODEL_MATRIX[0].xyz);
	v_axis_y = normalize(MODEL_MATRIX[1].xyz);
	vec3 axis_z = cross(v_axis_x, v_axis_y);
	mat3 gem_basis = mat3(v_axis_x, v_axis_y, axis_z);

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam_world = INV_VIEW_MATRIX[3].xyz;
	v_gem_eye = transpose(gem_basis) * (cam_world - v_world_pos);
	v_world_geo_normal = normalize(gem_basis * NORMAL);
}

float gem_fresnel(float nv) {
	return 0.049 + 0.951 * pow(1.0 - clamp(nv, 0.0, 1.0), 5.0);
}

float gem_fillet(float d, float width) {
	return 1.0 - smoothstep(width, width + max(0.0015, fwidth(d)), d);
}

GemWall gem_exit(vec3 origin, vec3 ray) {
	GemWall best;
	best.t = 20.0;
	best.n = vec3(0.0, 0.0, 1.0);
	best.edge = 20.0;
	best.face = 0;
	float second = 20.0;

	for (int i = 0; i < 20; i++) {
		if (i >= plane_count) {
			break;
		}
		vec3 n = gem_planes[i].xyz;
		float d_plane = gem_planes[i].w;
		float a = dot(n, ray);
		if (a > 0.0001) {
			float dist = (d_plane - dot(origin, n)) / a;
			if (dist < best.t) {
				second = best.t;
				best.t = dist;
				best.n = n;
				best.face = i;
			} else {
				second = min(second, dist);
			}
		}
	}
	best.edge = max(0.0, second - best.t) * max(0.18, dot(best.n, ray));
	return best;
}

// 评估单个棚拍柔光灯箱卡片（支持锐边镜面反光与内部柔化环境采样）
vec3 eval_softbox(vec3 r, vec3 card_dir, vec2 card_size, vec3 card_col, bool sharp) {
	vec3 n = normalize(card_dir);
	vec3 right_v = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 up_v = cross(n, right_v);
	float fwd = max(dot(r, n), 0.001);
	float d = max(abs(dot(r, right_v)) / (card_size.x * fwd), abs(dot(r, up_v)) / (card_size.y * fwd));
	if (sharp) {
		float aa = max(0.03, fwidth(d));
		return card_col * (1.0 - smoothstep(1.0 - aa, 1.0 + aa, d)) * step(0.57, fwd);
	} else {
		float w = (1.0 - smoothstep(0.75, 1.25, d)) * step(0.52, fwd);
		return card_col * w;
	}
}

vec3 gem_studio(vec3 local_dir) {
	vec3 x = normalize(v_axis_x);
	vec3 y = normalize(v_axis_y);
	vec3 w = normalize(mat3(x, y, cross(x, y)) * local_dir);
	float m = max(0.0, w.y);
	vec3 env = vec3(0.055 + 0.16 * m, 0.077 + 0.23 * m, 0.093 + 0.29 * m);
	env += eval_softbox(w, vec3(-0.65, 0.65, 0.40), vec2(0.56, 0.26), vec3(5.2, 4.2, 3.05), false);
	env += eval_softbox(w, vec3(0.74, 0.26, 0.53), vec2(0.16, 0.61), vec3(2.8, 4.4, 5.0), false);
	env += eval_softbox(w, vec3(0.07, 0.76, -0.64), vec2(0.63, 0.17), vec3(2.4, 3.2, 4.1), false);
	env += eval_softbox(w, vec3(-0.91, -0.27, -0.32), vec2(0.24, 0.16), vec3(2.1, 1.08, 0.45), false);
	return env;
}

vec3 gem_catchlight(vec3 world_geo_n, vec3 world_v) {
	vec3 r = reflect(-world_v, world_geo_n);
	vec3 sum = vec3(0.0);
	sum += eval_softbox(r, vec3(-0.65, 0.65, 0.40), vec2(0.56, 0.26), vec3(5.2, 4.2, 3.05), true);
	sum += eval_softbox(r, vec3(0.74, 0.26, 0.53), vec2(0.16, 0.61), vec3(2.8, 4.4, 5.0), true);
	sum += eval_softbox(r, vec3(0.07, 0.76, -0.64), vec2(0.63, 0.17), vec3(2.4, 3.2, 4.1), true);
	sum += eval_softbox(r, vec3(-0.91, -0.27, -0.32), vec2(0.24, 0.16), vec3(2.1, 1.08, 0.45), true);
	return sum;
}

vec3 gem_leaf(vec3 origin, vec3 ray, float limit, vec3 center, vec3 long_axis,
              vec3 normal_hint, vec2 sz, float phase, vec3 absorption, float t_now) {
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
	float aa = max(0.014, fwidth(u) * 0.7);
	float mask = smoothstep(-aa, aa, gap);
	if (mask <= 0.0) {
		return vec3(0.0);
	}
	float cuts = v * 4.5 + u * 0.90 + 0.38 * sin(3.6 * v + phase) + 0.15 * sin(4.2 * u + phase);
	float step_id = floor(cuts);
	float seam = min(fract(cuts), 1.0 - fract(cuts));
	float striation = 1.0 - smoothstep(0.025, 0.10 + fwidth(cuts), seam);
	float sparkle = 0.5 + 0.5 * sin(2.09 * step_id + 3.2 * dot(ray, side) + phase);
	float beam_pos = 0.69 * sin(t_now * 0.59 + phase * 0.45);
	float sweep = exp(-9.6 * (v - beam_pos) * (v - beam_pos));
	float edge = exp(-22.0 * max(gap, 0.0));
	float spine = exp(-19.0 * abs(u + 0.09 * sin(4.1 * v + phase))) * (1.0 - min(1.0, abs(v)));
	float chips = fract(sin(dot(floor(vec2(5.2 * u + v, 17.4 * v)), vec2(34.45, 71.16))) * 3137.19);
	float sparkle_island = smoothstep(0.62, 0.95, chips) * sweep;
	float light = (0.11 + 0.43 * sparkle) * (0.13 + 0.61 * sweep) + edge * 0.58 + striation * 0.12 + spine * 0.30;
	return exp(-absorption * t * 0.68) * mask * (
		gem_vein.rgb * (0.084 + light * 0.71) +
		gem_light.rgb * (0.14 * edge + 0.18 * sweep * sparkle + 0.075 * striation + 0.19 * sparkle_island)
	);
}

vec4 get_grain(int idx) {
	// Cetus 确定性 12 颗悬浮包裹体种子（种子 13765687）
	if (idx == 0) return vec4(-0.34,  0.14,  0.22, 0.025);
	if (idx == 1) return vec4( 0.25, -0.21, -0.18, 0.013);
	if (idx == 2) return vec4(-0.18, -0.32,  0.31, 0.014);
	if (idx == 3) return vec4( 0.38,  0.19,  0.11, 0.011);
	if (idx == 4) return vec4(-0.42, -0.05, -0.29, 0.016);
	if (idx == 5) return vec4( 0.09,  0.27, -0.33, 0.024);
	if (idx == 6) return vec4(-0.08, -0.19,  0.39, 0.012);
	if (idx == 7) return vec4( 0.31, -0.28,  0.24, 0.015);
	if (idx == 8) return vec4(-0.27,  0.24, -0.14, 0.010);
	if (idx == 9) return vec4( 0.17,  0.04,  0.35, 0.013);
	if (idx == 10) return vec4(-0.14, -0.36, -0.19, 0.023);
	return vec4( 0.28,  0.22, -0.25, 0.012);
}

vec3 gem_inclusions(vec3 origin, vec3 ray, float limit, vec3 absorption, float t_now) {
	vec3 glow = vec3(0.0);
	for (int i = 0; i < 12; i++) {
		vec4 seed = get_grain(i);
		float phase = float(i) * 2.17;
		vec3 offset = vec3(
			0.034 * sin(phase + t_now * 0.44),
			0.052 * sin(phase * 0.84 + t_now * 0.36),
			0.032 * cos(phase + t_now * 0.41)
		);
		vec3 to_g = seed.xyz + offset - origin;
		float t = clamp(dot(to_g, ray), 0.0, limit);
		vec3 delta = to_g - ray * t;
		float d = length(delta * vec3(0.86, 1.28, 1.08));
		float aa = max(0.0015, fwidth(d) * 0.7);
		float inside = 1.0 - smoothstep(seed.w - aa, seed.w + aa, d);
		float inner = exp(-4.2 * d * d / (seed.w * seed.w));
		float glint = 0.27 + 0.73 * pow(0.5 + 0.5 * sin(phase + dot(ray, vec3(7.0, 4.0, 5.0)) + t_now * 0.54), 3.0);
		vec3 tint = (i == 2 || i == 7) ? vec3(0.94, 0.53, 0.18) : gem_light.rgb;
		glow += tint * (0.23 * inside + inner * 0.87) * glint * exp(-absorption * t * 0.77);
	}
	return glow;
}

vec3 gem_volume(vec3 face_normal, float face_edge, float t_now) {
	vec3 eye = normalize(v_gem_eye);
	float bead = 1.0 - smoothstep(0.001, 0.072, face_edge);
	vec3 n = normalize(mix(face_normal, normalize(v_gem_point), bead * 0.24));
	vec3 ray = refract(-eye, n, 1.0 / 1.57);
	vec3 start = v_gem_point + ray * 0.001;

	GemWall back = gem_exit(start, ray);
	vec3 back_point = start + ray * back.t;
	vec3 bounce = reflect(ray, back.n);
	vec3 exit_ray = refract(ray, -back.n, 1.57);
	bool internal_refl = dot(exit_ray, exit_ray) < 0.01;
	float internal_mix = internal_refl ? 0.96 : gem_fresnel(dot(ray, back.n));

	vec3 through = gem_studio(internal_refl ? bounce : exit_ray);
	float back_rim = gem_fillet(back.edge, 0.0055);

	GemWall second = gem_exit(back_point + bounce * 0.002, bounce);
	vec3 exit2 = refract(bounce, -second.n, 1.57);
	vec3 next_ray = dot(exit2, exit2) < 0.01 ? reflect(bounce, second.n) : exit2;
	vec3 second_color = gem_studio(next_ray);
	second_color += gem_light.rgb * gem_fillet(second.edge, 0.006) * 0.30;

	vec3 filter_col = max(vec3(0.018), gem_vein.rgb);
	filter_col /= max(max(filter_col.r, filter_col.g), filter_col.b);
	vec3 absorption = 0.26 + (1.0 - pow(filter_col, vec3(0.59))) * 1.75;
	vec3 transmit = exp(-absorption * (back.t + 0.19));
	float back_light = 0.50 + 0.50 * abs(dot(back.n, normalize(vec3(0.51, 0.33, 0.79))));
	vec3 bounce_tint = exp(-absorption * second.t * 0.67);

	vec3 studio = mix(through, second_color * bounce_tint, internal_mix);
	studio /= 1.0 + 0.79 * max(max(studio.r, studio.g), studio.b);
	vec3 dye = 0.24 + 0.76 * pow(filter_col, vec3(0.48));
	vec3 color = studio * transmit * dye * 1.23 + gem_body.rgb * (0.055 + 0.19 * back_light);
	color += back_rim * transmit * (gem_light.rgb * 0.34 + vec3(0.08, 0.055, 0.024)) * back_light;

	// 后棱微量色散带
	float band = exp(-95.0 * abs(back.edge - 0.022)) * (1.0 - back_rim);
	color += transmit * gem_vein.rgb * band * 0.22;

	// 背面刻字与花纹折射透视（rearGraving）
	vec4 far_pt = vec4(back_point, 1.0);
	int bf = clamp(back.face, 0, 19);
	vec2 far_uv = vec2(dot(gem_back_u[bf], far_pt), dot(gem_back_v[bf], far_pt));
	vec4 gilt_back = texture(cetus_atlas, far_uv);
	float rear_graving = gilt_back.a * (0.11 + 0.17 * (1.0 - internal_mix)) * exp(-0.42 * back.t);
	color = mix(color, transmit * (0.21 + 0.20 * gilt_back.rgb), rear_graving);

	// 内部三层解理面 + 12 颗包裹体 + 晶核能量脉动
	float depth = back.t / max(gem_core, 0.1);
	vec3 o = (gem_frame * start) / max(gem_core, 0.1);
	vec3 d = gem_frame * ray;

	vec3 inside = gem_leaf(o, d, depth, vec3(-0.16, -0.115, -0.055), vec3(0.76, 0.52, -0.35),
	                       vec3(-0.16, 0.41, 1.0), vec2(0.105, 0.415), 0.46, absorption, t_now);
	inside += gem_leaf(o, d, depth, vec3(-0.215, -0.092, -0.136), vec3(0.44, 0.73, 0.31),
	                   vec3(0.59, 0.12, 0.97), vec2(0.055, 0.34), 2.6, absorption, t_now);
	inside += gem_leaf(o, d, depth, vec3(-0.105, -0.205, 0.013), vec3(0.85, 0.18, 0.33),
	                   vec3(-0.22, 0.22, 0.90), vec2(0.044, 0.292), 4.6, absorption, t_now);
	inside += gem_inclusions(o, d, depth, absorption, t_now);

	float sweep = sin(t_now * 0.53);
	vec3 core_pos = vec3(-0.09 + 0.16 * sweep, -0.09 + 0.07 * cos(t_now * 0.53), 0.03);
	float t_core = clamp(dot(core_pos - o, d), 0.0, depth);
	vec3 local_c = o + d * t_core - core_pos;
	float focus = exp(-dot(local_c * vec3(3.9, 6.9, 4.5), local_c * vec3(3.9, 6.9, 4.5)));
	inside += gem_vein.rgb * focus * (0.13 + 0.11 * sweep + 0.20 * gem_power);

	color += (inside * 1.13) * (1.0 + gem_power * 0.33);
	float grazing = 1.0 - clamp(dot(eye, n), 0.0, 1.0);
	color *= 1.0 - 0.54 * pow(grazing, 2.1) - 0.16 * bead;
	return color * (1.0 - gem_fresnel(dot(eye, n)) * 0.64) + gem_dark.rgb * 0.16;
}

void fragment() {
	vec4 inlay = texture(cetus_atlas, UV);
	float face_edge = v_face_edge;

	// 几何平面法线（局部空间，由切面微分精确还原，保证与 Cetus 一致）
	vec3 front_normal = normalize(cross(dFdy(v_gem_point), dFdx(v_gem_point)));
	if (dot(front_normal, v_gem_point) < 0.0) {
		front_normal = -front_normal;
	}

	float t_now = TIME + 1.7;
	vec3 gem_transmitted = gem_volume(front_normal, face_edge, t_now);

	// 棚拍 4 柔光灯箱硬边高光（严格使用未扰动几何法线，绝无边缘阶梯锯齿）
	vec3 world_v = normalize(INV_VIEW_MATRIX[3].xyz - v_world_pos);
	vec3 world_geo_n = normalize(v_world_geo_normal);
	vec3 catch_light = gem_catchlight(world_geo_n, world_v) * gem_fresnel(dot(world_geo_n, world_v)) * 0.60;
	catch_light /= 1.0 + max(catch_light.r, max(catch_light.g, catch_light.b));

	// 切面边缘微凸透镜法线扰动（仅作用于 PBR 场景光照）
	vec3 dp_x = dFdx(VERTEX);
	vec3 dp_y = dFdy(VERTEX);
	vec3 cross_x = cross(dp_y, NORMAL);
	vec3 cross_y = cross(NORMAL, dp_x);
	float area = dot(dp_x, cross_x);
	float lens = 0.0028 * smoothstep(0.0, 0.067, face_edge);
	float obj_scale = length(dp_x) / max(length(dFdx(v_gem_point)), 0.000001);
	vec3 relief = (dFdx(lens) * cross_x + dFdy(lens) * cross_y) * obj_scale;
	NORMAL = normalize(max(abs(area), 0.000000000001) * NORMAL - sign(area) * relief);

	// Cetus 切面边缘微倒角高光权重（避免广角天光把整个宝石面洗灰，同时保留棱边刀锋感）
	float cut_highlight = 1.0 - smoothstep(0.018, 0.095, face_edge);
	ALBEDO = mix(gem_dark.rgb * 0.035, inlay.rgb, inlay.a);
	ROUGHNESS = mix(0.16, 0.31, inlay.a);
	METALLIC = mix(0.0, 0.53, inlay.a);
	SPECULAR = mix(0.28 + 0.36 * cut_highlight, 0.48, inlay.a);
	EMISSION = gem_transmitted * (1.0 - inlay.a) + catch_light * (1.0 - inlay.a) + inlay.rgb * inlay.a * 0.22;
}
