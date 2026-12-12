shader_type canvas_item;
render_mode unshaded;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform bool tributary;
uniform vec2 inlet;
uniform vec2 mouth;
uniform float inlet_radius;
varying vec2 ground;
varying float radius;

void vertex() {
	ground = VERTEX;
	radius = COLOR.r * 128.0;
}

float noise_at(vec2 p) {
	return texture(grain, p / 256.0).r;
}

vec3 random_tile(vec2 id) {
	vec3 q = fract(id.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

// 岸边和浅滩共用砾石纹。明暗面固定在世界坐标，只有上面的水光流动。
vec3 gravel(vec2 p, vec3 base, float amount) {
	vec3 seed = random_tile(floor(p));
	vec2 v = fract(p) - 0.5 + (seed.xy - 0.5) * 0.31;
	float r = max(length(v), abs(v.x + v.y * 0.4)) - seed.z * 0.15;
	vec3 stone = mix(vec3(0.39, 0.32, 0.21), vec3(0.78, 0.71, 0.49), seed.y);
	stone *= 0.75 + 0.35 * smoothstep(-0.13, 0.08, -v.x - v.y);
	return mix(base, stone, (1.0 - smoothstep(0.18, 0.26, r)) * amount);
}

// 漂叶以等时坐标向下游移动。叶子沿横向缓摆，窄段和宽段保持相近的可见尺寸。
vec3 fallen_leaf(vec3 water, vec2 channel, float t) {
	float s = channel.x - t * 31.0;
	vec3 seed = random_tile(vec2(floor(s / 202.0), 4.0));
	float turn = sin(1.7 * t + seed.z * 12.0);
	vec2 v = vec2((mod(s, 202.0) - 101.0) * 56.57 / radius,
		channel.y - radius * (seed.x - 0.5) * 1.22 - turn * 3.6);
	v = mat2(vec2(1.0, turn), vec2(-turn, 1.0)) * v;
	float dist = length(v * vec2(0.56, 1.0)) + abs(v.x) * 0.1;
	vec3 leaf = mix(vec3(0.77, 0.36, 0.06), vec3(1.0, 0.85, 0.30), seed.y + 0.16 * sign(v.y));
	water *= 0.67 + 0.33 * smoothstep(2.0, 4.7, dist);
	return mix(water, leaf, 1.0 - smoothstep(2.0, 2.95, dist));
}

void fragment() {
	float t = TIME;
	float cap = max(-UV.x, 0.0);
	vec2 p = ground * vec2(1.0, 1.73205);
	float grit = noise_at(p * 2.4);
	float soil = noise_at(p * 0.48);
	float bend = noise_at(p * 0.16);
	float wave = 1.35 * sin(t * 2.05 - UV.x * 0.064 + soil * 2.0);
	float roughness = (bend - 0.5) * 17.0 + (soil - 0.5) * 9.0 + (grit - 0.5) * 3.5;
	float edge = length(vec2(cap, UV.y)) - radius + roughness + wave;
	// 两股水共享汇口的岸距，主河只在交界处渐隐，避免横穿河心的土坎。
	float join = 1.0;
	if (!tributary) {
		vec2 axis = mouth - inlet;
		float u = clamp(dot(p - inlet, axis) / dot(axis, axis), 0.0, 1.0);
		float other = length(p - inlet - axis * u) - inlet_radius + roughness;
		join = 1.0 - smoothstep(-12.0, 9.0, edge - other);
		edge = min(edge, other);
	}
	float shade = smoothstep(-1.3, 1.3, -dFdy(edge - roughness - wave));
	float wet = 1.0 - smoothstep(-1.5, 0.8, edge);
	float depth = smoothstep(-2.0, radius * 0.84, -edge + 12.0 * (bend - 0.5));

	// 土坎、水线与苔草分层过渡到现有地表，远岸留出朝水的一面。
	float face = 3.0 + 8.0 * shade;
	vec3 dirt = mix(vec3(0.32, 0.22, 0.12), vec3(0.76, 0.59, 0.33), soil);
	vec3 grass = mix(vec3(0.28, 0.34, 0.08), vec3(0.64, 0.66, 0.18), bend);
	vec3 bank = mix(dirt, grass, smoothstep(face, face + 5.0, edge));
	bank *= 0.67 + 0.33 * smoothstep(0.0, face, edge);
	bank += (grit - 0.5) * 0.24 + (soil - 0.5) * 0.13;
	float pebbles = smoothstep(0.25, 0.69, soil) * (1.0 - smoothstep(10.0, 22.0, edge));
	bank = gravel(p / 9.0, bank, pebbles);
	bank = gravel(p / 19.0, bank, pebbles * smoothstep(0.34, 0.60, bend));

	// 弧长坐标随河道转弯，两档流速交叠，避免水面像一整块平移的贴纸。
	vec2 flow = vec2(UV.x - t * 34.0, UV.y + 4.2 * sin(UV.x * 0.037 - t * 1.2));
	float stream = noise_at(flow * vec2(0.23, 1.28));
	float flecks = noise_at(vec2(UV.x - t * 49.0, UV.y + stream * 5.0) * vec2(0.56, 2.3));
	float caustic = noise_at(p * 0.58 + (stream - 0.5) * 8.0);
	vec3 deep = mix(vec3(0.06, 0.33, 0.37), vec3(0.10, 0.55, 0.61), bend);
	vec3 pool = mix(vec3(0.36, 0.73, 0.63), deep, depth);
	pool += (soil - 0.5) * 0.08 + (stream - 0.5) * 0.16 + (caustic - 0.5) * 0.09;
	pool = mix(pool, bank, (1.0 - depth) * (0.25 + 0.21 * soil));
	pool *= 0.68 + 0.32 * smoothstep(0.0, 6.0 + 8.0 * shade, -edge);

	// 横向天空反光和顺流细丝在不同空间叠加，水花集中在浅岸。
	float glint = noise_at(ground * vec2(0.58, 3.3) + vec2(t * 3.0, stream * 5.0 - t * 2.2));
	float streak = smoothstep(0.68, 0.83, stream * 0.63 + flecks * 0.37);
	float sparkle = smoothstep(0.71, 0.88, glint + 0.32 * (stream - 0.5));
	float rim = 1.0 - smoothstep(0.2, 2.9, abs(edge + 2.0 + (flecks - 0.5) * 4.0));
	float foam = max(streak * 0.74, max(0.88 * sparkle, rim * smoothstep(0.35, 0.74, stream)));
	pool = mix(pool, vec3(0.87, 1.0, 0.94), foam);
	// 泉眼的涟漪逐圈消散，让水源和有方向的河道有不同节奏。
	float source = length(UV);
	float ripple = fract(source / 23.0 - t * (tributary ? 0.54 : 0.72) + 0.12 * soil);
	pool += (1.0 - smoothstep(0.0, 0.12, abs(ripple - 0.5))) * (1.0 - smoothstep(0.0, 58.0, source)) * 0.35;
	pool = fallen_leaf(pool, UV, t);
	float alpha = 1.0 - smoothstep(12.0, 28.0, edge + (soil - 0.5) * 12.0);
	COLOR = vec4(mix(bank, pool, wet), alpha * join);
}
