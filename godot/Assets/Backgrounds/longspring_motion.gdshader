shader_type canvas_item;
render_mode unshaded;

// Painted in the source artwork's UV space: cloth/leaves, water, falls, inverse sand.
uniform sampler2D motion_mask : filter_linear, repeat_disable;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float dust_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	vec4 mask = texture(motion_mask, UV);
	vec2 sample_uv = UV;
	float light = 0.0;
	float t = TIME;
	float breeze = 0.68 + 0.32 * sin(t * 0.97 - UV.x * 6.0);
	if (mask.r > 0.004) {
		float billow = sin(UV.x * 46.0 + UV.y * 19.0 - t * 2.7);
		float fold = sin(UV.x * 91.0 - UV.y * 28.0 - t * 3.8);
		sample_uv += mask.r * breeze * vec2(0.0014 * billow, 0.0044 * billow + 0.0015 * fold);
		light += mask.r * breeze * (0.08 * billow + 0.035 * fold);
	}
	float glint = 0.0;
	if (mask.g > 0.004) {
		float cross_wave = sin(UV.x * 135.0 - t * 1.7);
		float ripple = sin(UV.y * 470.0 + cross_wave * 1.8 - t * 4.0);
		sample_uv += mask.g * vec2(cross_wave * 0.0016, ripple * 0.0023);
		glint = mask.g * smoothstep(0.67, 1.0, ripple) * (0.4 + 0.6 * cross_wave * cross_wave);
	}
	float foam = 0.0;
	if (mask.b > 0.004) {
		float stream = sin(UV.y * 265.0 - t * 9.0 + sin(UV.x * 680.0));
		sample_uv.y += mask.b * stream * 0.0028;
		foam = mask.b * (0.5 + 0.5 * stream);
	}
	vec4 art = texture(TEXTURE, sample_uv);
	art.rgb *= 1.0 + light;
	art.rgb += glint * vec3(0.10, 0.19, 0.17) + foam * vec3(0.20, 0.23, 0.23);
	if (mask.a < 0.996) {
		vec2 drift = UV * vec2(8.0, 78.0) - vec2(t * 0.55, t * 0.16);
		drift.y += sin(UV.x * 16.0 - t * 0.6);
		float veil = smoothstep(0.41, 0.86, dust_noise(drift));
		float wisps = dust_noise(drift * vec2(2.6, 3.2) - vec2(t * 0.37, 0.0));
		art.rgb = mix(art.rgb, vec3(0.98, 0.82, 0.61),
			(1.0 - mask.a) * breeze * veil * (0.09 + 0.24 * wisps));
	}
	COLOR = art * tint;
}
