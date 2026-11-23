shader_type spatial;
render_mode specular_disabled;
// Geometría de mundo que se revela / se consume al paso del frente del world switch.
//
// El revelado es POR PIXEL, no por objeto: cada fragmento compara su propia posición global
// contra el radio del frente. Por eso una pared larga (o un GridMap entero) se barre de punta a
// punta sola, sin que nadie lleve la cuenta por nodo — que es justo lo que WorldMembership no
// puede hacer, porque voltea el objeto completo de golpe.
//
// Contrato de los globals (los setea WorldScan una vez por frame, ver visual/world_scan.gd):
//   burn_origin  — dónde nació la onda, en espacio global.
//   burn_radius  — radio actual del frente, en metros. En reposo vale 1e9: todo queda "adentro"
//                  y cada pieza se dibuja según su afiliación, sin filo ni barrido.
//   burn_world   — mundo actual (0 = LIVING, 1 = DEAD), para saber quién se revela y quién se va.
//   burn_color   — color del mundo DESTINO; es el color con el que se quema el contorno.
//
// Lo único que aporta cada material es `affiliation`: 0 vivo, 1 muerto, 2 ambos (default, así
// una pieza sin configurar nunca desaparece).
//
// La iluminación es la MISMA que la de las piezas de Structures: sale de
// `pixel_art/shaders/pixel_toon_light.gdshaderinc`. Antes acá vivía una copia del toon del pack
// de assets (stylized.gdshader) y el greybox terminaba con dos modelos de luz distintos en el
// mismo frame — el GridMap no ditheraba y no matcheaba con las piezas pixel_toon a su lado.
// El modelo (Toon o Motor) lo elige el global `world_burn_light_model`, no el `light_model` del
// material, que aca no se lee.
// Todo lo propio de este shader está en el bloque BURN y en `fragment()`.

// Toon (0) o Motor (1, luz lisa sin bandas ni trama) para TODA la geometria world_burn a la vez.
// Es global de proyecto (Project Settings > Shader Globals) y no un uniform por material: se cambia
// en vivo y no depende de reimportar los niveles.
global uniform int world_burn_light_model;
#define PIXEL_TOON_LIGHT_MODEL_SOURCE world_burn_light_model
// Trama de las luces puntuales (luciernagas, antorchas, la luz del player) en Toon. Apagada, caen
// lisas y las bandas quedan solo en el sol.
global uniform bool world_burn_light_dither;
#define PIXEL_TOON_POINT_DITHER_SOURCE world_burn_light_dither
// Por pieza: false deja ESTA malla sin trama de luz (ni sol ni puntuales) aunque el resto la tenga.
// En niveles de Blender es opt-in: solo la Custom Property `dither = True` lo deja en true.
uniform bool dither_enabled = true;
#define PIXEL_TOON_DITHER_ALLOWED dither_enabled
#include "res://visual/pixel_art/shaders/pixel_toon_light.gdshaderinc"
#include "res://visual/camera_occlusion.gdshaderinc"
#include "res://visual/pixel_art/shaders/outline_color.gdshaderinc"

group_uniforms Shader.Albedo;
uniform vec4 albedo_color : source_color  = vec4(1.0);
/* Nearest: las texturas del proyecto se pixelan a mano y el filtro lineal les borra el pixel. */
uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_enable;
/* Las mallas del pack de Kenney no traen UVs pensadas para esta grilla: una textura sale
   estirada si se samplea por UV. Triplanar la proyecta desde los tres ejes en espacio de mundo,
   igual que hace World.prototype_material() para las piezas sueltas — así un tile del GridMap y
   una pared de rebote se ven con el mismo tamaño de trama. Sin efecto si use_flat_color = true. */
uniform bool albedo_triplanar = true;
uniform float albedo_triplanar_scale = 0.5;
/* V3 del greybox de Structures/GridMap: ALBEDO = albedo_color plano, sin samplear
   albedo_texture. El camino de textura (V2, arriba) se deja intacto para cuando este en false. */
uniform bool use_flat_color = false;

group_uniforms Shader.Normal;
uniform float normal_strength : hint_range(0.0, 1.0, 0.05) = 0.0;
uniform sampler2D normal_texture : hint_normal, filter_nearest_mipmap, repeat_enable;

// ---------------------------------------------------------------- BURN
group_uniforms Shader.Burn;
global uniform vec3 burn_origin;
global uniform float burn_radius;
global uniform int burn_world;
global uniform vec4 burn_color;

/* Onda LOCAL: una pieza que se voltea sola (WorldMembership en Mode.TIMED) no puede usar los
   globals de arriba — esos son del switch de mundo de TODOS, y en reposo valen 1e9. Con
   burn_local_enabled la pieza se barre con SU propia onda: el cálculo es el mismo, sólo cambian el
   origen (su centro), el radio (el frente que anima WorldMembership), el mundo contra el que se
   compara y el color del filo. Al terminar el barrido vuelve a false y manda el switch global,
   igual que cualquier otra pieza — por eso no hay dos caminos de dibujo, hay uno con dos fuentes. */
uniform bool burn_local_enabled = false;
uniform vec3 burn_local_origin;
uniform float burn_local_radius = 1.0e9;
uniform int burn_local_world;
uniform vec4 burn_local_color : source_color = vec4(1.0);

// 0 = vivo, 1 = muerto, 2 = ambos. En 2 la pieza ignora el switch y nunca se descarta.
uniform int affiliation : hint_range(0, 2) = 2;
/* Ancho del filo encendido, en metros. Es lo que se lee como "el fuego está pasando por acá
   ahora mismo": subir lo hace más lento y difuso, bajar lo vuelve un corte filoso. */
uniform float burn_edge : hint_range(0.05, 6.0, 0.05) = 1.4;
/* Cuánto muerde el ruido al frente, en metros. En 0 el borde es un círculo perfecto (se lee
   artificial); subir lo rompe en lengüetas de fuego. */
uniform float burn_erosion : hint_range(0.0, 8.0, 0.1) = 2.6;
/* Tamaño de esas lengüetas: más bajo = manchas grandes, más alto = borde picado y nervioso. */
uniform float burn_erosion_scale : hint_range(0.01, 1.0, 0.01) = 0.14;
/* Brillo del filo. Alto a propósito: el WorldEnvironment tiene glow y esto tiene que florecer. */
uniform float burn_heat : hint_range(0.0, 12.0, 0.1) = 5.0;

group_uniforms Shader.Emission;
/* Emisión PROPIA de la pieza, aparte del filo del burn: lo que una pieza usa para decir algo
   suyo —la plataforma encendida que late, el aviso de la que se va a caer— sin renunciar a
   quemarse cuando cambia el mundo. Apagada por default (energía 0): quien no la setea no cambia. */
uniform vec4 extra_emission : source_color = vec4(1.0);
uniform float extra_emission_energy : hint_range(0.0, 16.0, 0.1) = 0.0;

varying vec3 v_world_normal;

// Proyecta la textura desde los tres ejes y mezcla según hacia dónde mira la cara. Evita depender
// de las UVs de la malla, que en el pack de prototipado no sirven.
vec4 triplanar_sample(sampler2D tex, vec3 world_pos, vec3 world_normal, float scale) {
	vec3 blend = abs(world_normal);
	blend /= max(blend.x + blend.y + blend.z, 0.0001);
	return texture(tex, world_pos.zy * scale) * blend.x
			+ texture(tex, world_pos.xz * scale) * blend.y
			+ texture(tex, world_pos.xy * scale) * blend.z;
}

// Ruido de valor procedural: evita una textura en disco (regla de la bóveda, placeholder
// procedural hasta H3). Se samplea en el plano XZ global, así el patrón es continuo entre piezas
// distintas y el frente no muestra las costuras entre objetos.
float burn_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float burn_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(burn_hash(i), burn_hash(i + vec2(1.0, 0.0)), f.x),
			mix(burn_hash(i + vec2(0.0, 1.0)), burn_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// ---------------------------------------------------------------- fin BURN

void vertex() {
	v_world = pixel_toon_world(VERTEX, MODEL_MATRIX);
	v_node_position = pixel_toon_node_position(NODE_POSITION_VIEW, PROJECTION_MATRIX);
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// --- OCLUSION: el tile que tapa al jugador se recorta por pixel, no por objeto. Un GridMap no
	// tiene MeshInstance3D que desvanecer, asi que esta es la unica via que le sirve ---
	if (camera_occlusion_cut(v_world, CAMERA_POSITION_WORLD,
			pixel_toon_bayer(FRAGCOORD.xy, light_dither_pixel_size))) {
		discard;
	}

	// --- BURN: decide si este pixel existe todavía, antes de gastar en sombreado ---
	// `inside` = el frente ya pasó por acá, o sea que este punto ya es del mundo nuevo.
	// Una pieza se dibuja donde su mundo manda: la del mundo destino adentro del frente, la del
	// mundo viejo afuera. En el borde las dos se cruzan y ahí es donde se ve el fuego.
	vec3 front_origin = burn_local_enabled ? burn_local_origin : burn_origin;
	float front_radius = burn_local_enabled ? burn_local_radius : burn_radius;
	int front_world = burn_local_enabled ? burn_local_world : burn_world;
	float eroded = distance(v_world, front_origin)
			+ (burn_noise(v_world.xz * burn_erosion_scale) - 0.5) * burn_erosion;
	float signed_edge = eroded - front_radius;
	if (affiliation != 2 && (signed_edge < 0.0) != (affiliation == front_world)) {
		discard;
	}

	vec4 albedo = use_flat_color
			? albedo_color
			: (albedo_triplanar
					? triplanar_sample(albedo_texture, v_world, v_world_normal, albedo_triplanar_scale)
					: texture(albedo_texture, UV)) * albedo_color;

	ALBEDO = albedo.rgb;
	ROUGHNESS = outline_color_roughness();
	if (outline_color > 0) {
		SPECULAR = 0.0;
	}
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(normal_texture, UV).rgb, normal_strength);

	EMISSION += extra_emission.rgb * extra_emission_energy;

	// El filo: banda encendida a ambos lados del frente, con un núcleo casi blanco. Las piezas de
	// afiliación 2 no se queman (nunca cambian), así que tampoco encienden borde.
	if (affiliation != 2) {
		float edge = 1.0 - smoothstep(0.0, burn_edge, abs(signed_edge));
		float core = 1.0 - smoothstep(0.0, burn_edge * 0.35, abs(signed_edge));
		vec4 front_color = burn_local_enabled ? burn_local_color : burn_color;
		EMISSION += mix(front_color.rgb, vec3(1.0), core * 0.6) * edge * burn_heat;
	}
}
