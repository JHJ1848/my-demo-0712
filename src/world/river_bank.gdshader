shader_type canvas_item;
render_mode unshaded;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec2 tile;
varying vec2 downstream;
varying float kind;
varying float phase;

// 芦苇与香蒲混生丛、水草、睡莲各有 16 帧，后三格为固定苔石。每丛的起相和周期略有不同。
void vertex() {
	kind = INSTANCE_CUSTOM.r;
	phase = INSTANCE_CUSTOM.g;
	downstream = INSTANCE_CUSTOM.ba;
	float frame = floor(mod(TIME * (7.5 + 3.0 * phase) + phase * 16.0, 16.0));
	float index = kind < 3.0 ? kind * 16.0 + frame : 48.0 + (kind - 3.0);
	tile = vec2(mod(index, 8.0), floor(index / 8.0));
}

void fragment() {
	// QuadMesh 的 V 轴和世界画布 Y 轴相反，根部始终锚在水线。
	vec2 p = (UV - 0.5) * vec2(2.0, -2.0);
	vec2 cell = p + vec2(0.5, 0.625);
	vec2 uv = (tile + clamp(cell, vec2(0.02), vec2(0.98))) / vec2(8.0, 7.0);
	vec4 art = texture(TEXTURE, uv);
	if (any(greaterThan(abs(cell - 0.5), vec2(0.49)))) {
		art.a = 0.0;
	}
	vec2 bed = p * vec2(1.0, 1.73205);
	float d = length(bed * vec2(0.78, 1.27));
	float contact = 1.0 - smoothstep(0.09, 0.33, d);
	vec3 shade = vec3(0.05, 0.16, 0.10);
	float opacity = 0.53 * contact;
	float t = TIME + phase * 5.0;
	float foam = 0.0;
	if (kind >= 3.0) {
		// 只让泡沫沿河道切线向下游散开，岩面、苔藓和投影保持稳定。
		vec2 wake = vec2(dot(bed, downstream), dot(bed, vec2(-downstream.y, downstream.x)));
		float n = texture(grain, vec2(wake.x - t * 0.63, wake.y) * vec2(0.54, 1.31)).r;
		float edge = abs(wake.y + 0.024 * sin(9.0 * wake.x - t * 3.0)) - 0.21 - 0.12 * wake.x;
		float trail = (1.0 - smoothstep(0.0, 0.10, abs(edge))) * smoothstep(0.05, 0.25, wake.x)
			* (1.0 - smoothstep(0.25, 0.91, wake.x));
		float collar = 1.0 - smoothstep(0.01, 0.08, abs(d - 0.286 + 0.11 * (n - 0.5)));
		foam = max(collar, trail) * smoothstep(0.15, 0.67, n);
		art.rgb *= mix(vec3(1.0), vec3(0.42, 0.61, 0.62), smoothstep(0.01, 0.11, p.y));
	} else if (kind == 2.0) {
		float ring = fract(d * 4.7 - t * 0.57);
		foam = (1.0 - smoothstep(0.0, 0.12, abs(ring - 0.5))) * (1.0 - smoothstep(0.12, 0.42, d)) * 0.41;
	}
	// 用预乘颜色叠加接触阴影、碎浪和透明精灵，保留细叶的抗锯齿边。
	vec3 rgb = mix(shade * opacity, vec3(0.87, 0.99, 0.94), foam);
	opacity = mix(opacity, 1.0, foam);
	rgb = mix(rgb, art.rgb, art.a);
	opacity = mix(opacity, 1.0, art.a);
	COLOR = vec4(rgb / max(0.001, opacity), opacity);
}
