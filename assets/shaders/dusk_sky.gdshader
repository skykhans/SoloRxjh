shader_type sky;

uniform sampler2D panorama : source_color, filter_linear, repeat_disable;

void sky() {
	// Place the sunset beside the gate and keep the mountain layers above the terrace.
	float u = fract(atan(EYEDIR.x, -EYEDIR.z) / TAU + 0.55);
	float v = 0.465 - 0.47 * EYEDIR.y;
	vec3 mountains = texture(panorama, vec2(u, v)).rgb;
	float seam = smoothstep(0.97, 1.0, u);
	COLOR = mix(mountains, texture(panorama, vec2(u - 0.97, v)).rgb, seam);
}
