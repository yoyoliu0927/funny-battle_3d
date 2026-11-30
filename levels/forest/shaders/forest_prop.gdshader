// 森林場景模型（levels/forest/assets/blender/，本組 Blender 腳本做的）共用的卡通材質：
//   顏色畫在頂點色上（一個模型一兩種材質，繪製次數少）× tint（每一關的時段色調、MultiMesh 每一棵的顏色也會乘進來）
//   柔和的兩階光影（跟 shaders/toon_color.gdshader 一樣），越靠近模型底部越暗一點（站在地上的感覺）
//   sway   風吹：越高的地方晃越多（樹、蕨類、蘆葦）。只是外觀，不影響戰局
//   fade   鏡頭太靠近時用抖色漸漸透明（樹不會一棵擋掉半個畫面）
//   glow   窗子、燈籠：自己發光（emission_c × 頂點色）
// 不用 instance uniform（網頁版全場有數量上限），每一關要不同色調就各自複製一份材質。
shader_type spatial;
render_mode specular_disabled, cull_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 emission_c : source_color = vec3(0.0);
uniform float emission_k = 0.0;
uniform float base_shade = 0.22;   // 最底下暗多少
uniform float base_h = 0.5;        // 模型自己的座標，離底部多高就不暗了
uniform float sway = 0.0;
uniform float fade_near = 0.0;     // 鏡頭距離 < fade_near 完全看不到，> fade_far 完全看得到（fade_far = 0 關掉）
uniform float fade_far = 0.0;

varying float ly;

void vertex() {
	ly = VERTEX.y;
	if (sway > 0.0) {
		vec3 o = MODEL_MATRIX[3].xyz;
		float ph = TIME * 1.1 + o.x * 0.37 + o.z * 0.29;
		float k = sway * max(VERTEX.y, 0.0) * max(VERTEX.y, 0.0);
		VERTEX.x += sin(ph) * k;
		VERTEX.z += sin(ph * 0.73 + 1.3) * k * 0.6;
	}
}

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	// 4×4 Bayer 矩陣（0~15）/16
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

void fragment() {
	if (fade_far > 0.0) {
		float f = smoothstep(fade_near, fade_far, length(VERTEX));
		if (f < bayer4(FRAGCOORD.xy)) {
			discard;
		}
	}
	vec3 a = COLOR.rgb * tint.rgb;
	a *= mix(1.0 - base_shade, 1.0, smoothstep(0.0, base_h, ly));
	ALBEDO = a;
	ROUGHNESS = 1.0;
	EMISSION = emission_c * COLOR.rgb * emission_k;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float t = smoothstep(-0.12, 0.18, ndl) * 0.8 + clamp(ndl, 0.0, 1.0) * 0.2;
	DIFFUSE_LIGHT += t * ATTENUATION * LIGHT_COLOR / PI;
}
