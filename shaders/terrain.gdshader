// The ground (`TerrainView`): vertex colours are the original's tile colours (sRGB), toned down by `gain` so that under
// our sun they come out as the original shows them, with a fine grain like its pixel-grained tiles: one grain per
// original texel, 8 to a world unit (`grain` is 64 texels across, repeated every 8 units).
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform float gain = 0.8;
uniform float speckle = 0.22;
uniform sampler2D grain : filter_nearest, repeat_enable;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	float n = texture(grain, world_pos.xz * 0.125).r;
	vec3 c = COLOR.rgb * gain * (1.0 + (n - 0.5) * speckle);
	ALBEDO = to_linear(clamp(c, 0.0, 1.0));
	ROUGHNESS = 0.92;
}
