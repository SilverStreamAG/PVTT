shader_type canvas_item;

uniform float phase = 0.0;
uniform float tex_width = 64.0;

void fragment() {
	vec2 uv = UV;
	if (UV.y < 0.72) {
		float sway_px = round(sin(TIME * 2.2 + phase + UV.y * 7.0) * 1.2);
		uv.x += sway_px / max(tex_width, 1.0);
	}
	COLOR = texture(TEXTURE, uv) * COLOR;
}
