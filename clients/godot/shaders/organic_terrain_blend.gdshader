shader_type canvas_item;

uniform sampler2D control_map : filter_linear, repeat_disable;
uniform sampler2D tex_grass : filter_nearest, repeat_enable;
uniform sampler2D tex_cobble : filter_nearest, repeat_enable;
uniform sampler2D tex_dirt : filter_nearest, repeat_enable;
uniform sampler2D tex_water : filter_nearest, repeat_enable;
uniform sampler2D tex_dungeon : filter_nearest, repeat_enable;
uniform vec2 map_pixel_size = vec2(1024.0, 768.0);
uniform float use_dungeon_base = 0.0;

const vec3 SHORE_MUD = vec3(0.3294, 0.2431, 0.1725);      // #543e2c
const vec3 SHORE_DARK = vec3(0.1373, 0.1020, 0.1333);     // #231a22
const vec3 SHORE_FOAM = vec3(0.6078, 0.8627, 1.0000);     // #9bdcff
const vec3 COBBLE_EDGE = vec3(0.2431, 0.2078, 0.1922);    // #3e3531
const vec3 DIRT_EDGE = vec3(0.4784, 0.3608, 0.2314);      // #7a5c3b

float static_pixel_jitter(vec2 p) {
	return sin(p.x * 0.27 + p.y * 0.19) * 0.5 + cos(p.y * 0.31 - p.x * 0.17) * 0.5;
}

void fragment() {
	vec2 safe_map_size = max(map_pixel_size, vec2(1.0));
	vec2 px = floor(UV * safe_map_size);

	// 100% STATIC organic edge jitter (zero TIME dependency so land edges never move or wobble).
	vec2 static_offset = vec2(
		round(static_pixel_jitter(px) * 1.4),
		round(static_pixel_jitter(px + vec2(37.0, 71.0)) * 1.4)
	);
	vec2 ctrl_uv = clamp((px + vec2(0.5) + static_offset) / safe_map_size, vec2(0.0), vec2(1.0));
	vec4 ctrl = texture(control_map, ctrl_uv);
	if (ctrl.a < 0.1) {
		COLOR = vec4(0.0);
	} else {
		vec2 tile_uv = fract(px / 256.0);
		vec3 base_col = mix(
			texture(tex_grass, tile_uv).rgb,
			texture(tex_dungeon, tile_uv).rgb,
			clamp(use_dungeon_base, 0.0, 1.0)
		);

		// Crisp stepped pixel-art dirt transition (no blurry airbrush fade).
		if (ctrl.b > 0.46 && ctrl.b <= 0.51) {
			base_col = mix(base_col, DIRT_EDGE, 0.65);
		} else if (ctrl.b > 0.51) {
			base_col = texture(tex_dirt, tile_uv).rgb;
		}

		// Crisp 1-2px stone curb + clean cobblestone fill (no muddy halo).
		if (ctrl.g > 0.47 && ctrl.g <= 0.51) {
			base_col = COBBLE_EDGE;
		} else if (ctrl.g > 0.51) {
			base_col = texture(tex_cobble, tile_uv).rgb;
		}

		// Water shoreline & animated interior (ONLY water animates with TIME).
		if (ctrl.r > 0.38) {
			float ripple_shift = round(sin(TIME * 1.8 + px.y * 0.08) * 1.0);
			vec2 water_uv = fract((px + vec2(ripple_shift, 0.0)) / 256.0);
			vec3 water_col = texture(tex_water, water_uv).rgb;
			if (ctrl.r <= 0.46) {
				base_col = SHORE_MUD;
			} else if (ctrl.r <= 0.50) {
				base_col = SHORE_DARK;
			} else if (ctrl.r <= 0.56) {
				float foam_pulse = 0.90 + 0.10 * sin(TIME * 2.6 + px.x * 0.12);
				base_col = SHORE_FOAM * foam_pulse;
			} else {
				base_col = water_col;
			}
		}

		COLOR = vec4(base_col, 1.0);
	}
}
