shader_type sky;
// Unity's "RenderFX/Skybox": six pictures round the camera. The level's Z is
// mirrored from Unity's, so the front picture (Unity +Z) is towards -Z here.

uniform sampler2D front : source_color, repeat_disable, filter_linear;
uniform sampler2D back : source_color, repeat_disable, filter_linear;
uniform sampler2D left : source_color, repeat_disable, filter_linear;
uniform sampler2D right : source_color, repeat_disable, filter_linear;
uniform sampler2D up : source_color, repeat_disable, filter_linear;
uniform sampler2D down : source_color, repeat_disable, filter_linear;

// `p`: right and up on the picture, -1 to 1.
vec3 look(sampler2D face, vec2 p) {
	return textureLod(face, vec2(p.x, -p.y) * 0.5 + 0.5, 0.0).rgb;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 a = abs(d);
	if (a.y >= a.x && a.y >= a.z) {
		COLOR = d.y > 0.0 ? look(up, vec2(d.x, d.z) / a.y) : look(down, vec2(d.x, -d.z) / a.y);
	} else if (a.x >= a.z) {
		COLOR = d.x > 0.0 ? look(left, vec2(d.z, d.y) / a.x) : look(right, vec2(-d.z, d.y) / a.x);
	} else {
		COLOR = d.z < 0.0 ? look(front, vec2(d.x, d.y) / a.z) : look(back, vec2(-d.x, d.y) / a.z);
	}
}
