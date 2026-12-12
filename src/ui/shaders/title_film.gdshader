shader_type canvas_item;
render_mode unshaded;

void fragment() {
	// 只取本段视频的相邻像素，中心保留细节，越靠边缘柔焦越明显。
	vec2 p = UV * 2.0 - 1.0;
	float edge = smoothstep(0.10, 1.25, dot(p, p));
	vec2 d = TEXTURE_PIXEL_SIZE * 1.35;
	vec3 soft = texture(TEXTURE, UV + d).rgb + texture(TEXTURE, UV - d).rgb
		+ texture(TEXTURE, UV + vec2(d.x, -d.y)).rgb
		+ texture(TEXTURE, UV + vec2(-d.x, d.y)).rgb;
	vec3 film = mix(COLOR.rgb, soft * 0.25, edge * 0.56);

	float luminance = dot(film, vec3(0.299, 0.587, 0.114));
	film = mix(vec3(luminance), film, 0.94);
	film = film * vec3(0.990, 0.977, 0.955) + vec3(0.014, 0.012, 0.010);
	// 固定在屏幕像素上的细颗粒，不随时间或镜头运动变化。保留入场透明度。
	float grain = fract(52.982 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711, 0.00584)))) - 0.5;
	COLOR.rgb = clamp(film * (1.0 - 0.035 * edge) + grain * 0.008, 0.0, 1.0);
}
