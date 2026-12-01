shader_type particles;

// Líneas/ráfagas de viento 3D estilizadas (técnica Nolkaloid).
// Controla posición inicial en volumen alrededor del emisor, desplazamiento
// sinusoidal + rizo estilizado en process() y fade-in / fade-out por vida.

uniform vec3 box_extents = vec3(18.0, 6.0, 18.0);
uniform vec3 wind_direction = vec3(1.0, 0.0, 0.25);
uniform float speed = 14.0;
uniform float wave_amplitude = 0.65;
uniform float wave_frequency = 1.6;
uniform float curl_strength = 0.35;
uniform vec4 line_color : source_color = vec4(0.92, 0.96, 1.0, 0.55);

float rand_from_seed(inout uint seed) {
	int k;
	int s = int(seed);
	if (s == 0) {
		s = 305420679;
	}
	k = s / 127773;
	s = 16807 * (s - k * 127773) - 2836 * k;
	if (s < 0) {
		s += 2147483647;
	}
	seed = uint(s);
	return float(seed % uint(65536)) / 65535.0;
}

uint hash_seed(uint x) {
	x = ((x >> uint(16)) ^ x) * uint(73244475);
	x = ((x >> uint(16)) ^ x) * uint(73244475);
	x = (x >> uint(16)) ^ x;
	return x;
}

void start() {
	uint seed = hash_seed(NUMBER + uint(1) + RANDOM_SEED + INDEX * uint(1973) + uint(TIME * 100.0));
	float rx = rand_from_seed(seed) * 2.0 - 1.0;
	float ry = rand_from_seed(seed) * 2.0 - 1.0;
	float rz = rand_from_seed(seed) * 2.0 - 1.0;
	float r_phase = rand_from_seed(seed);
	float r_speed = rand_from_seed(seed);

	vec3 spawn_offset = vec3(rx, ry, rz) * box_extents;
	TRANSFORM = mat4(
		vec4(1.0, 0.0, 0.0, 0.0),
		vec4(0.0, 1.0, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		vec4(EMISSION_TRANSFORM[3].xyz + spawn_offset, 1.0)
	);

	// CUSTOM.x = fase aleatoria (0..2PI)
	// CUSTOM.y = vida normalizada (0..1)
	// CUSTOM.z = factor aleatorio de velocidad
	// CUSTOM.w = sentido del rizo (+1 o -1)
	CUSTOM.x = r_phase * 6.2831853;
	CUSTOM.y = 0.0;
	CUSTOM.z = mix(0.75, 1.30, r_speed);
	CUSTOM.w = r_phase > 0.5 ? 1.0 : -1.0;

	vec3 dir = length(wind_direction) > 0.0001 ? normalize(wind_direction) : vec3(1.0, 0.0, 0.0);
	VELOCITY = dir * speed * CUSTOM.z;
	COLOR = vec4(line_color.rgb, 0.0);
}

void process() {
	CUSTOM.y += DELTA / max(LIFETIME, 0.001);
	float life = clamp(CUSTOM.y, 0.0, 1.0);

	vec3 dir = length(wind_direction) > 0.0001 ? normalize(wind_direction) : vec3(1.0, 0.0, 0.0);
	vec3 ref_up = abs(dir.y) > 0.95 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec3 right = normalize(cross(ref_up, dir));
	vec3 up = normalize(cross(dir, right));

	float phase = CUSTOM.x;
	float speed_mul = CUSTOM.z;
	float spin_sign = CUSTOM.w;
	float angle = phase + life * wave_frequency * 6.2831853;

	// Onda suave transversal (vertical + ligero vaiven horizontal)
	vec3 wave_vel = up * (cos(angle) * wave_amplitude * wave_frequency * 2.5)
		+ right * (sin(angle * 0.7 + phase) * wave_amplitude * wave_frequency * 1.2);

	// Rizo / espiral estilizada en el tramo medio de la vida de la rafaga
	float curl_env = sin(life * 3.14159265);
	float curl_angle = (life * 6.2831853 * 1.35 + phase) * spin_sign;
	vec3 curl_vel = (up * sin(curl_angle) + right * (cos(curl_angle) * 0.45) - dir * (max(0.0, cos(curl_angle)) * 0.55))
		* (curl_strength * curl_env * max(speed, 1.0));

	VELOCITY = dir * (speed * speed_mul) + wave_vel + curl_vel;

	float alpha_life = smoothstep(0.0, 0.2, life) * (1.0 - smoothstep(0.75, 1.0, life));
	COLOR = vec4(line_color.rgb, line_color.a * alpha_life);
}
