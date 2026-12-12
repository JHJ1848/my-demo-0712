shader_type canvas_item;

// 颜色与悬浮层使用同一逆向采样。sway 为水平偏移和固定区起点，单位为 UV。
uniform vec2 sway = vec2(0.0, 1.0);
uniform bool halo = false;
varying vec4 tint;
const vec2 RING[] = {
	vec2(1.0, 0.0), vec2(0.0, 1.0), vec2(-1.0, 0.0), vec2(0.0, -1.0),
	vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071), vec2(-0.7071, -0.7071), vec2(0.7071, -0.7071)
};

void vertex() {
	tint = COLOR;
	// 仅扩绘制四边形，避免贴边树冠和外光被裁切。
	vec2 padding = vec2(abs(sway.x) / TEXTURE_PIXEL_SIZE.x, 0.0);
	if (halo) {
		padding += vec2(10.0);
	}
	vec2 extra = (UV * 2.0 - 1.0) * padding;
	VERTEX += extra;
	UV += extra * TEXTURE_PIXEL_SIZE;
}

// 资源使用独立透明单图。每个采样点越界即为透明，外光只来自图内的邻近像素。
float soft_alpha(sampler2D image, vec2 uv, vec2 pixel, float lod) {
	vec2 edge = min(uv, vec2(1.0) - uv) / pixel;
	float inset = 0.5 * exp2(lod);
	float fade = smoothstep(0.0, inset, min(edge.x, edge.y));
	return textureLod(image, clamp(uv, pixel * inset, vec2(1.0) - pixel * inset), lod).a * fade;
}

void fragment() {
	vec2 uv = UV;
	uv.x -= sway.x * (1.0 - smoothstep(0.0, sway.y, uv.y));
	vec4 base = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0)));
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		base = vec4(0.0);
	}
	if (halo) {
		float soft = 0.4 * soft_alpha(TEXTURE, uv, TEXTURE_PIXEL_SIZE, 2.0);
		for (int i = 0; i < 8; i++) {
			vec2 tap = uv + RING[i] * TEXTURE_PIXEL_SIZE * 5.5;
			soft += 0.075 * soft_alpha(TEXTURE, tap, TEXTURE_PIXEL_SIZE, 2.8);
		}
		COLOR = vec4(1.0, 1.0, 1.0, (1.0 - base.a) * smoothstep(0.0, 0.58, soft) * tint.a);
	} else {
		COLOR = base * tint;
	}
}
