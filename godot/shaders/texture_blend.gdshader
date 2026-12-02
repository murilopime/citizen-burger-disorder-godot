// Port of the Unity "TextureChange" shader (Shader/TextureBlend.shader):
// lerps between an uncooked and a cooked texture, tinted by albedo.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D uncooked_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cooked_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float blend : hint_range(0.0, 1.0) = 0.0;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);

void fragment() {
	vec2 uv = UV * uv_scale + uv_offset;
	vec4 c = mix(texture(uncooked_texture, uv), texture(cooked_texture, uv), blend) * albedo;
	ALBEDO = c.rgb;
	ROUGHNESS = 1.0;
}
