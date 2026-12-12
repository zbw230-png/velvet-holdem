shader_type canvas_item;

// Cinematic edge falloff, keeps focus on the table.

uniform float strength : hint_range(0.0, 1.0) = 0.55;
uniform float inner : hint_range(0.0, 1.5) = 0.32;
uniform float outer : hint_range(0.0, 1.5) = 0.85;

void fragment() {
	vec2 uv = UV - vec2(0.5);
	uv.x *= 1.12;
	float d = length(uv);
	float a = smoothstep(inner, outer, d) * strength;
	COLOR = vec4(0.0, 0.0, 0.0, a);
}
