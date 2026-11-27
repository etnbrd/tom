shader_type canvas_item;

// Screen-space outline for interactables. `mask_tex` is a SubViewport that
// shares the main World3D and culls to the interactables' visual layer, so the
// very same meshes render there -- nothing is duplicated. Dilating that mask
// and subtracting the original leaves a ring of constant screen-space width,
// which an inverted hull cannot give you: there the width tracks distance and
// curvature, and the hull tears open at any hard edge with split normals.
//
// Coverage is ALPHA. The props render with their own materials and lighting,
// but opaque geometry writes alpha = 1 and the transparent background stays 0,
// so the silhouette is independent of their colour.
//
// Running in 2D also puts it after the whole 3D pipeline, so TAA cannot touch
// the edge.
render_mode blend_mix, unshaded;

// filter_linear because the mask viewport renders with MSAA: fractional
// coverage at the silhouette is what makes the dilated ring come out smooth
// rather than stair-stepped.
uniform sampler2D mask_tex : filter_linear, repeat_disable;
// The detective's silhouette, from a second viewport culled to the occluder
// layer. She cannot go in mask_tex: anything that writes depth there also
// writes alpha = 1 and would be traced as a prop.
uniform sampler2D occluder_tex : filter_linear, repeat_disable;
uniform vec4 outline_color : source_color = vec4(1.0, 0.897, 0.23, 1.0);
/// Outline width in mask pixels. Constant on screen at any distance.
uniform float thickness : hint_range(0.5, 8.0, 0.5) = 2.0;
/// Driven by the fade tween in outline_overlay.gd.
uniform float fade : hint_range(0.0, 1.0, 0.01) = 1.0;

// Unrolled ring so the taps cost no trig. 8 directions is enough for a smooth
// ring up to a few pixels wide.
const vec2 TAPS[8] = {
	vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0),
	vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071),
	vec2(0.7071, -0.7071), vec2(-0.7071, -0.7071)
};

void fragment() {
	vec2 texel = 1.0 / vec2(textureSize(mask_tex, 0));
	float here = texture(mask_tex, SCREEN_UV).a;

	float dilated = 0.0;
	for (int i = 0; i < 8; i++) {
		dilated = max(dilated, texture(mask_tex, SCREEN_UV + TAPS[i] * texel * thickness).a);
	}

	// Ring only OUTSIDE the silhouette, so the prop itself stays untouched.
	float edge = clamp(dilated - here, 0.0, 1.0);
	// Cut the ring away wherever the detective covers it.
	edge *= 1.0 - texture(occluder_tex, SCREEN_UV).a;
	COLOR = vec4(outline_color.rgb, edge * outline_color.a * fade);
}
