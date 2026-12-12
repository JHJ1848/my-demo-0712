shader_type canvas_item;
render_mode unshaded;

// UV.x 为距进水口的格数，UV.y 是横断面。石缝留在原位，只有水纹顺渠移动。
uniform float seconds = 0.0;
uniform bool dry = false;
uniform bool wheel_contact = false;

// 局部水纹与水轮共用模拟秒。向河心扩散，越过轮缘后消散。
vec4 wheel_wake(vec2 p) {
	float d = length(p);
	float shade = 0.34 * (1.0 - smoothstep(0.27, 0.94, d));
	float broken = sin(19.0 * p.y + 2.2 * sin(8.0 * p.x) - seconds * 3.141593);
	float ring = fract(4.0 * d - seconds * 1.5 + 0.095 * broken);
	float foam = (1.0 - smoothstep(0.02, 0.19, abs(ring - 0.5))) * (0.28 + 0.19 * broken);
	foam *= smoothstep(0.12, 0.50, p.x) * (1.0 - smoothstep(0.58, 0.98, d));
	float alpha = mix(shade, 1.0, foam);
	vec3 rgb = mix(vec3(0.03, 0.12, 0.13) * shade, vec3(0.83, 0.98, 0.92), foam);
	return vec4(rgb / max(alpha, 0.001), alpha);
}

vec4 channel(vec2 p) {
	float edge = abs(p.y);
	// 两岸错缝，后沿露内壁，前沿露外壁。保留石顶色块，避免整条描白。
	float side = sign(p.y);
	float block = p.x * 1.38 + side * 0.23 + 0.095 * sin(4.3 * p.x + side) + 0.05 * edge;
	float tint = fract(sin(floor(block) * 43.2 + side) * 721.7);
	float joint = min(fract(block), 1.0 - fract(block));
	float front = smoothstep(-0.02, 0.02, dFdy(edge));
	float bevel = edge + 0.15 * front + 0.045 * (tint - 0.5);
	float cap = smoothstep(0.58, 0.68, bevel) * (1.0 - smoothstep(0.87, 0.95, bevel));
	vec3 stone = mix(vec3(0.54, 0.48, 0.40), vec3(0.79, 0.72, 0.60), tint);
	stone *= (0.55 + 0.45 * cap) * (0.61 + 0.39 * smoothstep(0.0, 0.085, joint));
	stone += vec3(0.09, 0.08, 0.06) * cap * (1.0 - smoothstep(0.05, 0.16, joint));

	// 顺流的两组细丝速度不同，八秒均为整周期，避免等距横纹和回绕跳变。
	float a = p.x * 3.4 + 11.0 * p.y - seconds * 2.3561945;
	float b = p.x * 6.1 - 17.0 * p.y - seconds * 5.4977871;
	float stream = sin(a + 1.3 * sin(b * 2.0)) * 0.35 + sin(b) * 0.65;
	vec3 water = mix(vec3(0.06, 0.33, 0.39), vec3(0.27, 0.63, 0.62), 0.40 + 0.38 * stream);
	water = mix(water, vec3(0.76, 0.94, 0.87), 0.50 * smoothstep(0.76, 0.99, stream));
	vec3 bed = dry ? vec3(0.30, 0.21, 0.13) : water;
	bed *= 1.0 - 0.47 * smoothstep(0.26, 0.48, edge);
	vec3 surface = mix(bed, stone, smoothstep(0.43, 0.50, edge));
	surface *= 1.0 - 0.38 * smoothstep(0.85, 1.0, edge);
	return vec4(surface, 1.0 - smoothstep(0.90, 1.0, edge));
}

void fragment() {
	if (wheel_contact) {
		COLOR *= wheel_wake(UV);
	} else {
		COLOR *= channel(UV);
	}
}
