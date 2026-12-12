shader_type canvas_item;

uniform float zoom = 1.0;

// 只变换取样坐标，裁切中心固定在原图中央，背景控件和菜单始终不动。
void vertex() {
	UV = (UV - vec2(0.5)) / zoom + vec2(0.5);
}
