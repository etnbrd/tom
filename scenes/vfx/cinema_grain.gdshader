shader_type canvas_item;

// Cinema grain + vignette, both in ONE fullscreen draw with NO screen read.
//
// The expensive part of a typical grain shader is `hint_screen_texture`: it
// forces a full-resolution backbuffer copy every frame, so the cost scales with
// resolution bandwidth rather than with the effect. This shader never reads the
// screen. It writes a premultiplied-alpha colour and lets the fixed-function
// blender do the compositing:
//
//     blend_premul_alpha  ->  result = COLOR.rgb + screen * (1.0 - COLOR.a)
//
// so alpha alone darkens (vignette, and the dark half of the grain) while the
// premultiplied rgb adds (the bright half). What is left is ~20 ALU ops per
// pixel and zero extra bandwidth.
//
// `unshaded` skips the 2D light pass, which this never wants to participate in.
render_mode blend_premul_alpha, unshaded;


group_uniforms grain;

/// Peak brightening/darkening, in screen units. Film sits around 0.03-0.10;
/// past ~0.15 it reads as video noise rather than emulsion.
uniform float grain_strength : hint_range(0.0, 0.5, 0.005) = 0.06;

/// Grain cell size in DEVICE pixels. 1.0 is per-pixel; 2-3 gives the coarser
/// clump of a pushed film stock and is no more expensive.
uniform float grain_size : hint_range(1.0, 6.0, 0.5) = 1.0;

/// How many times a second the grain is re-rolled. Real film is 24; leaving it
/// at the framerate makes the grain shimmer and look digital. 0.0 freezes it.
uniform float grain_fps : hint_range(0.0, 60.0, 1.0) = 24.0;


group_uniforms vignette;

/// How dark the far corner gets. 0.0 disables the vignette entirely.
uniform float vignette_amount : hint_range(0.0, 1.0, 0.01) = 0.35;

/// Radius where the falloff starts / reaches full darkness. ~1.0 is the corner.
uniform float vignette_start : hint_range(0.0, 1.5, 0.01) = 0.45;
uniform float vignette_end : hint_range(0.0, 1.5, 0.01) = 1.0;

/// 0.0 = ellipse stretched to the window's aspect, 1.0 = a true circle.
uniform float vignette_roundness : hint_range(0.0, 1.0, 0.01) = 1.0;


// Dave Hoskins' hash12: uniform white noise without a sin(), which keeps
// precision sane on mobile/compat and costs less than the usual
// fract(sin(dot(...)) * 43758.5453) idiom.
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	// Real framebuffer pixels. Deriving these from SCREEN_UV rather than from
	// UV/rect keeps one grain cell on one physical pixel whatever the window
	// size and whatever `display/window/stretch` is set to.
	vec2 px = floor((SCREEN_UV / SCREEN_PIXEL_SIZE) / grain_size);

	// Quantising time re-rolls the noise on a fixed cadence instead of every
	// rendered frame, so the grain does not speed up with the framerate.
	// grain_fps = 0 collapses this to a constant, freezing the pattern.
	float t = floor(TIME * grain_fps);

	// Signed noise in [-1, 1]: the sign picks brighten vs darken, the
	// magnitude drives how far.
	float n = hash12(px + vec2(t * 37.0, t * 17.0)) * 2.0 - 1.0;
	float grain_a = abs(n) * grain_strength;
	vec3 grain_rgb = vec3(step(0.0, n));   // white for +n, black for -n

	vec2 d = SCREEN_UV - 0.5;
	// SCREEN_PIXEL_SIZE is 1/viewport, so y/x is the aspect ratio -- no uniform
	// to keep in sync from GDScript when the window is resized.
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	d.x *= mix(1.0, aspect, vignette_roundness);
	float vig = smoothstep(vignette_start, vignette_end, length(d)) * vignette_amount;

	// Grain composited over the vignette, then the pair over the screen. The
	// blender expands this to:
	//   grain_rgb * grain_a + screen * (1 - grain_a) * (1 - vig)
	COLOR = vec4(grain_rgb * grain_a, grain_a + vig * (1.0 - grain_a));
}
