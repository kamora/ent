#version 460 core

// One shadow map copied into its region of the shadow atlas (lights.glsl), texel for texel: the pass draws each
// light's region with its viewport, and a texel there reads the map's texel at the same place in the region, both
// counted from the first row in memory, as gl_FragCoord counts them in these passes (shaders/mip.frag).
uniform AtlasInfo {

	// The region's first texel in the atlas.
	vec2 origin;

	// The map's width and height.
	vec2 size;
} atlas_info;

uniform sampler2D shadow_map;

out vec4 frag_color;

void main() {
	frag_color = texture(shadow_map, (gl_FragCoord.xy - atlas_info.origin) / atlas_info.size);
}
