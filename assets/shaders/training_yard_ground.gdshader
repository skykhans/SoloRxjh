shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 grass_deep : source_color = vec4(0.18, 0.29, 0.17, 1.0);
uniform vec4 grass_light : source_color = vec4(0.34, 0.43, 0.23, 1.0);
uniform vec4 moss_color : source_color = vec4(0.30, 0.40, 0.22, 1.0);
uniform vec4 earth_color : source_color = vec4(0.38, 0.34, 0.25, 1.0);
uniform bool city_plaza = false;

varying vec3 world_position;


float hash_cell(vec2 cell) {
	vec3 seed = vec3(cell.x, cell.y, cell.x);
	return fract(sin(dot(seed, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}


float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	local = local * local * (3.0 - 2.0 * local);
	float lower = mix(
		hash_cell(cell),
		hash_cell(cell + vec2(1.0, 0.0)),
		local.x
	);
	float upper = mix(
		hash_cell(cell + vec2(0.0, 1.0)),
		hash_cell(cell + vec2(1.0, 1.0)),
		local.x
	);
	return mix(lower, upper, local.y);
}


void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}


void fragment() {
	vec2 field = world_position.xz;
	float broad = value_noise(field * 0.22);
	float detail = value_noise(field * 1.7);
	float flecks = value_noise(field * 5.2);
	float turf = broad * 0.58 + detail * 0.30 + flecks * 0.12;
	vec3 grass = mix(grass_deep.rgb, grass_light.rgb, smoothstep(0.24, 0.78, turf));
	float moss = smoothstep(0.69, 0.83, broad + detail * 0.12);
	grass = mix(grass, moss_color.rgb, moss * 0.38);

	float distance_to_edge = abs(field.x) - 2.5;
	if (city_plaza) {
		vec2 plaza = abs(field - vec2(0.0, 13.0)) - vec2(14.0, 11.0);
		distance_to_edge = min(distance_to_edge, max(plaza.x, plaza.y));
	}
	vec2 tile = field / vec2(1.24, 0.84);
	tile.x += 0.5 * mod(floor(tile.y), 2.0);
	vec2 edge = 0.5 - abs(fract(tile) - 0.5);
	float grout = smoothstep(0.003, 0.024, min(edge.x, edge.y) - 0.009 * flecks);
	float grain = value_noise(field * 28.0);
	vec3 stone = mix(vec3(0.15, 0.18, 0.17), vec3(0.34, 0.32, 0.26), hash_cell(floor(tile)));
	stone *= 0.74 + detail * 0.28 + grain * 0.16 + flecks * 0.10;
	float verge = distance_to_edge + (detail - 0.5) * 0.4;
	vec3 soil = mix(earth_color.rgb, grass, smoothstep(0.0, 0.55, verge));
	vec3 paving = mix(earth_color.rgb * 0.51, stone, grout);
	ALBEDO = mix(paving, soil, smoothstep(-0.28, 0.08, verge)) * (0.9 + grain * 0.2);
	ROUGHNESS = 0.96;
}
