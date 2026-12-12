shader_type canvas_item;
render_mode unshaded;

const vec2 DIRECTIONS[] = {
	vec2(1.0, 0.0), vec2(0.0, 1.0), vec2(-1.0, 0.0), vec2(0.0, -1.0),
	vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071), vec2(-0.7071, -0.7071), vec2(0.7071, -0.7071)
};

void fragment() {
	// 所有动作格的宽高均为 4 的倍数。取至多二级 mip，限制采样核不碰相邻帧。
	float pixel = length(dFdx(UV) / TEXTURE_PIXEL_SIZE);
	float lod = clamp(floor(log2(pixel) + 0.5), 0.0, 2.0);
	vec2 inset = TEXTURE_PIXEL_SIZE * (0.5 * exp2(lod));
	vec2 lo = REGION_RECT.xy + inset;
	vec2 hi = REGION_RECT.xy + REGION_RECT.zw - inset;
	float center = textureLod(TEXTURE, clamp(UV, lo, hi), lod).a;
	float rim = 0.0;
	float border = 0.0;
	float radius = clamp(1.15 * pixel, 1.55, 2.35);
	for (int i = 0; i < 8; i++) {
		vec2 step_uv = DIRECTIONS[i] * TEXTURE_PIXEL_SIZE * radius;
		rim = max(rim, textureLod(TEXTURE, clamp(UV + step_uv, lo, hi), lod).a);
		border = max(border, textureLod(TEXTURE, clamp(UV + step_uv * 1.65, lo, hi), lod).a);
	}
	// 只画向外扩展的两层轮廓，完全保留人物内部原本遮挡它的树冠和岩面。
	float outside = 1.0 - smoothstep(0.08, 0.78, center);
	float light = smoothstep(0.10, 0.75, rim);
	float alpha = outside * max(light, smoothstep(0.10, 0.75, border) * 0.83);
	COLOR = vec4(mix(vec3(0.07, 0.19, 0.17), vec3(1.0, 0.98, 0.89), light), alpha);
}
