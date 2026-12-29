shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Lightweight additive depth-faded volumetric light shaft for Ruins (iOS Metal).
// Zero extra textures in VRAM; uses hardware depth buffer fade, silhouette
// Fresnel attenuation, and near/far distance fades to avoid hard geometry cuts.

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 ray_color : source_color = vec4(1.0, 0.80, 0.52, 1.0);
uniform float intensity : hint_range(0.0, 1.5) = 0.28;
uniform float fresnel_power : hint_range(0.5, 4.0) = 1.75;
uniform float depth_fade_distance : hint_range(0.1, 8.0) = 2.4;
uniform float near_fade_start : hint_range(0.5, 10.0) = 2.0;
uniform float near_fade_end : hint_range(2.0, 18.0) = 6.5;
uniform float far_fade_start : hint_range(40.0, 260.0) = 135.0;
uniform float far_fade_end : hint_range(60.0, 320.0) = 195.0;
uniform float streak_strength : hint_range(0.0, 1.0) = 0.32;
uniform float drift_speed : hint_range(0.0, 1.0) = 0.08;

void fragment() {
	// Depth fade (Godot 4 reverse-Z & standard-Z safe on Apple Metal & Vulkan).
	float raw_depth = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 scene_view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float scene_z = -(scene_view.z / max(scene_view.w, 0.00001));
	float frag_z = -VERTEX.z;
	float depth_diff = max(scene_z - frag_z, 0.0);
	float depth_fade = smoothstep(0.0, max(depth_fade_distance, 0.05), depth_diff);

	// Silhouette Fresnel fade so tapered beam edges never read as a solid cylinder.
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge_fade = pow(clamp(ndotv, 0.0, 1.0), fresnel_power);

	// CylinderMesh reserves the other half of the UV atlas for its caps,
	// even on open cylinders. Fade the side wall fully before the bottom rim.
	float along = clamp(UV.y * 2.0, 0.0, 1.0);
	float top_fade = smoothstep(0.0, 0.16, along);
	float bottom_fade = pow(1.0 - along, 1.45);
	float len_fade = top_fade * bottom_fade;

	// Camera near/far distance fades so flying directly through a beam stays smooth.
	float near_fade = smoothstep(near_fade_start, near_fade_end, frag_z);
	float far_fade = 1.0 - smoothstep(far_fade_start, far_fade_end, frag_z);

	// Procedural drifting light rays and faint dust shimmer (0 MB VRAM).
	float s1 = 0.5 + 0.5 * sin(UV.x * 18.84955 + TIME * drift_speed * 2.2);
	float s2 = 0.5 + 0.5 * sin(UV.x * 37.69911 - UV.y * 5.0 - TIME * drift_speed * 1.4);
	float mote = 0.5 + 0.5 * sin((UV.x * 44.0 + UV.y * 22.0) + TIME * drift_speed * 3.1);
	float streaks = mix(1.0, 0.65 + 0.25 * s1 + 0.10 * s2 * mote, streak_strength);

	float mask = edge_fade * len_fade * depth_fade * near_fade * far_fade * streaks;
	ALBEDO = ray_color.rgb * intensity;
	ALPHA = clamp(mask, 0.0, 0.42);
}
