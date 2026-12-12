shader_type canvas_item;

// 加载页视频与静态图通用径向高斯模糊溶解着色器（纯 TEXTURE 采样，适配 gl_compatibility）。
uniform float blur_radius : hint_range(0.0, 24.0) = 0.0;
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 sampled;
	if (blur_radius <= 0.01) {
		sampled = texture(TEXTURE, UV);
	} else {
		vec2 step_uv = TEXTURE_PIXEL_SIZE * blur_radius;
		vec2 inner = step_uv * 0.5;
		vec2 diag = step_uv * 0.70710678;

		// 13-tap 双环径向高斯采样，兼顾模糊顺滑度与兼容渲染器性能。
		vec4 acc = texture(TEXTURE, UV) * 0.20;

		acc += texture(TEXTURE, UV + vec2(inner.x, 0.0)) * 0.10;
		acc += texture(TEXTURE, UV - vec2(inner.x, 0.0)) * 0.10;
		acc += texture(TEXTURE, UV + vec2(0.0, inner.y)) * 0.10;
		acc += texture(TEXTURE, UV - vec2(0.0, inner.y)) * 0.10;

		acc += texture(TEXTURE, UV + vec2(step_uv.x, 0.0)) * 0.05;
		acc += texture(TEXTURE, UV - vec2(step_uv.x, 0.0)) * 0.05;
		acc += texture(TEXTURE, UV + vec2(0.0, step_uv.y)) * 0.05;
		acc += texture(TEXTURE, UV - vec2(0.0, step_uv.y)) * 0.05;
		acc += texture(TEXTURE, UV + vec2(diag.x, diag.y)) * 0.05;
		acc += texture(TEXTURE, UV + vec2(-diag.x, diag.y)) * 0.05;
		acc += texture(TEXTURE, UV + vec2(diag.x, -diag.y)) * 0.05;
		acc += texture(TEXTURE, UV + vec2(-diag.x, -diag.y)) * 0.05;
		sampled = acc;
	}
	COLOR = vec4(sampled.rgb, sampled.a * fade_alpha);
}
