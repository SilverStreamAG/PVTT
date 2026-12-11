shader_type canvas_item;
render_mode unshaded;

// 4-stop Palette Ramp LUT shader for universal grayscale pixel-art VFX masters.
// Replacing art later only requires swapping the grayscale PNG or updating hex colors in manifest.json.
uniform vec4 col_dark : source_color = vec4(0.72, 0.23, 0.23, 1.0);
uniform vec4 col_mid : source_color = vec4(0.91, 0.51, 0.16, 1.0);
uniform vec4 col_bright : source_color = vec4(0.95, 0.81, 0.54, 1.0);
uniform vec4 col_core : source_color = vec4(1.0, 0.96, 0.82, 1.0);
uniform float emission_boost : hint_range(1.0, 2.5) = 1.15;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));

	vec3 mapped;
	if (lum < 0.35) {
		mapped = mix(col_dark.rgb, col_mid.rgb, lum / 0.35);
	} else if (lum < 0.72) {
		mapped = mix(col_mid.rgb, col_bright.rgb, (lum - 0.35) / 0.37);
	} else {
		mapped = mix(col_bright.rgb, col_core.rgb, (lum - 0.72) / 0.28);
	}

	COLOR = vec4(mapped * emission_boost, tex.a * COLOR.a);
}
