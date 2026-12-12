shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Procedural casino chip: cream inlay, brass ring, coloured rim with six wedges.

uniform vec3 base_color : source_color = vec3(0.70, 0.13, 0.15);
uniform vec3 stripe_color : source_color = vec3(0.97, 0.95, 0.90);
uniform vec3 inlay_color : source_color = vec3(0.98, 0.96, 0.91);
uniform vec3 trim_color : source_color = vec3(0.83, 0.66, 0.30);

varying vec3 obj_pos;
varying vec3 obj_nrm;

void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
}

void fragment() {
	float radius = length(obj_pos.xz);
	float ang = atan(obj_pos.x, obj_pos.z);
	float wedge = fract(ang / 6.2831853 * 6.0);
	bool stripe = wedge > 0.5;
	vec3 col;
	if (abs(obj_nrm.y) > 0.6) {
		if (radius < 0.0042) {
			col = inlay_color;
		} else if (radius < 0.0205) {
			col = base_color;
		} else {
			col = stripe ? stripe_color : base_color;
		}
	} else {
		col = stripe ? stripe_color : base_color;
		float edge = step(0.0021, abs(obj_pos.y));
		col = mix(trim_color, col, edge);
	}
	ALBEDO = col;
	ROUGHNESS = 0.38 + 0.12 * float(stripe);
	METALLIC = 0.0;
	SPECULAR = 0.45;
}
