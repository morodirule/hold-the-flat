shader_type canvas_item;
render_mode unshaded;

// Full-screen retro / NTSC composite post-process.
// Samples the screen, pixelates to a virtual resolution, applies composite
// chroma bleed + dot crawl, ordered dithering to a limited palette and a few
// CRT niceties. All of it is optional via uniforms.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

group_uniforms Pixelation;
uniform bool pixelate = true;
uniform float target_height = 240.0;

group_uniforms NTSC;
uniform bool ntsc = true;
uniform float chroma_bleed = 0.75;
uniform float dot_crawl = 0.35;
uniform float ringing = 0.35;

group_uniforms Dither;
uniform int dither_mode = 1;      // 0 none, 1 bayer4, 2 bayer8, 3 blue noise
uniform float dither_strength = 0.8;
uniform int color_levels = 8;     // per-channel levels when palette_mode == 0
uniform int palette_mode = 0;     // 0 per channel, 1 one-bit luma, 2 RGB332

group_uniforms CRT;
uniform bool scanlines = true;
uniform float scanline_strength = 0.18;
uniform float interlace = 0.0;
uniform float curvature = 0.05;
uniform float aberration = 0.35;
uniform float vignette = 0.12;

group_uniforms Grade;
uniform float saturation = 1.05;
uniform float contrast = 1.03;
uniform float brightness = 1.02;

// ---------------------------------------------------------------------------
// Color space helpers. Probing showed the canvas/screen texture is display
// referred (sRGB) in this project, so processing happens directly in it.
// ---------------------------------------------------------------------------
vec3 to_work(vec3 c) {
	return c;
}

vec3 from_work(vec3 c) {
	return c;
}

// ---------------------------------------------------------------------------
// NTSC helpers (SMPTE-ish RGB <-> YIQ)
// ---------------------------------------------------------------------------
vec3 rgb_to_yiq(vec3 c) {
	return vec3(
		dot(c, vec3(0.299, 0.587, 0.114)),
		dot(c, vec3(0.596, -0.274, -0.322)),
		dot(c, vec3(0.211, -0.523, 0.312))
	);
}

vec3 yiq_to_rgb(vec3 c) {
	return vec3(
		c.x + 0.956 * c.y + 0.621 * c.z,
		c.x - 0.272 * c.y - 0.647 * c.z,
		c.x - 1.106 * c.y + 1.703 * c.z
	);
}

// ---------------------------------------------------------------------------
// Ordered dither helpers (thresholds in [0, 1))
// ---------------------------------------------------------------------------
float bayer2(vec2 a) {
	a = floor(a);
	return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float bayer4(vec2 a) {
	return bayer2(a * 0.5) * 0.25 + bayer2(a);
}

float bayer8(vec2 a) {
	return bayer4(a * 0.5) * 0.25 + bayer2(a);
}

// Cheap blue-noise-ish threshold.
float ign(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// Sample one cell of the (low-res) composite signal grid.
vec3 sample_cell(vec2 cell, vec2 grid) {
	vec2 uv = clamp((cell + 0.5) / grid, vec2(0.0), vec2(1.0));
	return texture(screen_texture, uv).rgb;
}

void fragment() {
	// -----------------------------------------------------------------------
	// Screen / virtual resolution setup
	// -----------------------------------------------------------------------
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	float aspect = res.x / res.y;

	vec2 vres = res;
	if (pixelate && target_height > 0.0) {
		vres = vec2(max(1.0, round(target_height * aspect)), max(1.0, round(target_height)));
	}

	float signal_h = pixelate ? min(vres.y, 240.0) : 240.0;
	vec2 signal_res = vec2(max(1.0, round(signal_h * aspect)), signal_h);

	// -----------------------------------------------------------------------
	// Curvature
	// -----------------------------------------------------------------------
	vec2 uv = SCREEN_UV;
	if (curvature > 0.0) {
		vec2 cc = uv * 2.0 - 1.0;
		float r2 = dot(cc, cc);
		cc *= 1.0 + curvature * r2 * 0.25;
		uv = cc * 0.5 + 0.5;
	}
	float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);

	// -----------------------------------------------------------------------
	// Pixelate
	// -----------------------------------------------------------------------
	vec2 cell = floor(uv * vres);
	vec2 puv = clamp((cell + 0.5) / vres, vec2(0.0), vec2(1.0));

	// -----------------------------------------------------------------------
	// Base sample (with optional chromatic aberration / downsample box)
	// -----------------------------------------------------------------------
	vec3 col;
	float downscale = res.y / vres.y;
	if (aberration > 0.0) {
		vec2 ca = vec2(aberration * 0.5 / vres.x, 0.0);
		col.r = texture(screen_texture, clamp(puv + ca, vec2(0.0), vec2(1.0))).r;
		col.g = texture(screen_texture, puv).g;
		col.b = texture(screen_texture, clamp(puv - ca, vec2(0.0), vec2(1.0))).b;
	} else if (pixelate && downscale >= 2.0) {
		vec2 h = 0.25 / vres;
		col  = texture(screen_texture, clamp(puv + vec2(-h.x, -h.y), vec2(0.0), vec2(1.0))).rgb;
		col += texture(screen_texture, clamp(puv + vec2( h.x, -h.y), vec2(0.0), vec2(1.0))).rgb;
		col += texture(screen_texture, clamp(puv + vec2(-h.x,  h.y), vec2(0.0), vec2(1.0))).rgb;
		col += texture(screen_texture, clamp(puv + vec2( h.x,  h.y), vec2(0.0), vec2(1.0))).rgb;
		col *= 0.25;
	} else {
		col = texture(screen_texture, puv).rgb;
	}

	col = clamp(col, 0.0, 1.0);
	col = to_work(col);

	// -----------------------------------------------------------------------
	// NTSC composite: band-limited chroma, dot crawl, luma ringing
	// -----------------------------------------------------------------------
	if (ntsc) {
		vec2 sig_cell = floor(uv * signal_res);

		vec3 yiq = rgb_to_yiq(col);
		vec3 yiq_sum = vec3(0.0);
		float wsum = 0.0;

		for (int i = -2; i <= 2; i++) {
			float w = 1.0 - abs(float(i)) / 3.0;
			vec3 tap = sample_cell(sig_cell + vec2(float(i), 0.0), signal_res);
			yiq_sum += rgb_to_yiq(to_work(tap)) * w;
			wsum += w;
		}

		vec3 yiq_blur = yiq_sum / max(wsum, 0.0001);
		yiq.yz = mix(yiq.yz, yiq_blur.yz, clamp(chroma_bleed, 0.0, 1.0));

		// Dot crawl: chroma shimmer locked to the signal grid.
		float crawl = sin((sig_cell.x + sig_cell.y * 0.35) * 1.9 + TIME * 8.0);
		yiq.yz *= 1.0 + dot_crawl * 0.35 * crawl;

		// Composite luma overshoot (ringing).
		yiq.x += ringing * (yiq.x - yiq_blur.x) * 1.3;

		col = clamp(yiq_to_rgb(yiq), 0.0, 1.0);
	}

	// -----------------------------------------------------------------------
	// Grade (before quantization so the palette stays clean)
	// -----------------------------------------------------------------------
	col = (col - 0.5) * contrast + 0.5;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, saturation);
	col *= brightness;
	col = clamp(col, 0.0, 1.0);

	// -----------------------------------------------------------------------
	// Dither + quantize
	// -----------------------------------------------------------------------
	vec2 dither_res = pixelate ? vres : signal_res;
	vec2 dcell = floor(uv * dither_res);

	float threshold = 0.5;
	if (dither_mode == 1) {
		threshold = bayer4(dcell);
	} else if (dither_mode == 2) {
		threshold = bayer8(dcell);
	} else if (dither_mode == 3) {
		threshold = ign(dcell);
	}
	float d = (threshold - 0.5) * dither_strength;

	if (palette_mode == 1) {
		float l = dot(col, vec3(0.299, 0.587, 0.114)) + d;
		col = vec3(step(0.5, l));
	} else {
		vec3 levels = palette_mode == 2 ? vec3(7.0, 7.0, 3.0) : vec3(max(float(color_levels) - 1.0, 1.0));
		col = clamp(floor(col * levels + 0.5 + d) / levels, 0.0, 1.0);
	}

	// -----------------------------------------------------------------------
	// CRT: scanlines + vignette
	// -----------------------------------------------------------------------
	if (scanlines && scanline_strength > 0.0) {
		float field = floor(TIME * 60.0) * interlace;
		float row = floor(uv.y * signal_res.y + field);
		float scan = mod(row, 2.0) < 0.5 ? 1.0 : 1.0 - scanline_strength;
		col *= scan;
	}

	if (vignette > 0.0) {
		vec2 vc = (uv - 0.5) * vec2(aspect, 1.0);
		col *= 1.0 - vignette * smoothstep(0.25, 0.9, length(vc) * 0.95);
	}

	col *= inside;

	COLOR.rgb = from_work(clamp(col, 0.0, 1.0));
	COLOR.a = 1.0;
}
