// Piso del campo (stylized_scene_3).
//
// Es el piso de Combinacion v2 -- las mismas zonas, ruidos y umbrales que el cesped, via
// zonas.gdshaderinc -- MAS una capa de TIERRA que asoma en los claros del pasto.
//
// Existe como archivo propio y no como dos uniforms agregados a combinacion_v2_ground.gdshader
// porque ese piso es de la escena 2 y esto es una feature de la 3: `world/stylized_*` son sandboxes
// separados y cada uno escribe sobre sus materiales.
//
// La tierra NO se arma con un ruido propio. El mapa entra horneado desde `StylizedGrass`
// (`bake_clump_map`), que es el unico que sabe donde decidio no sembrar: un ruido equivalente pero
// distinto pondria tierra debajo de matas vivas y verde en las calvas, que es justo lo que se ve.
//
// OJO al tocar zonas.gdshaderinc: Godot NO recompila un .gdshader cuando cambia un .gdshaderinc,
// asi que un cambio ahi no se ve hasta que este archivo se vuelva a guardar.
shader_type spatial;
render_mode specular_disabled;

#include "res://world/stylized_2/combinacion_v2/zonas.gdshaderinc"
// Sombra calada: los huecos de luz que la copa deja pasar, y su paseo en ocho. Godot NO recompila este archivo
// cuando cambia el .gdshaderinc, asi que un ajuste alla no se ve hasta volver a guardar aca.
#include "res://world/stylized_3/sombra_hojas.gdshaderinc"

uniform float outline_mask = 1.0;

group_uniforms Tierra;
// El mapa de claros horneado por el sembrador: ROJO = cuanto cesped crece ahi (1 lleno, 0 calva).
uniform sampler2D clump_map : filter_linear, repeat_disable, hint_default_white;
// Cuantos metros cubre ese mapa, centrado en el origen del sembrador. Tiene que ser EL MISMO numero
// con el que se horneo o la tierra queda corrida respecto de las matas.
uniform float clump_extent : hint_range(1.0, 1000.0, 1.0) = 500.0;
uniform vec2 clump_center = vec2(0.0, 0.0);
// Cuanta tierra se deja ver en la calva mas pelada. 0 apaga la capa entera y el piso vuelve a ser
// exactamente el de antes: es el lado apagado del toggle del panel.
uniform float dirt_amount : hint_range(0.0, 1.0, 0.01) = 0.0;
// Donde arranca la tierra dentro del degrade del claro. Alto = la tierra se come tambien el borde
// raleado; bajo = solo asoma en el centro pelado de la calva.
uniform float dirt_threshold : hint_range(0.0, 1.0, 0.01) = 0.55;
uniform float dirt_softness : hint_range(0.0, 0.5, 0.01) = 0.22;
uniform vec4 dirt_color : source_color = vec4(0.7607843, 0.65882355, 0.47058824, 1.0);
uniform vec4 dirt_dark : source_color = vec4(0.5411765, 0.45882353, 0.3137255, 1.0);
// La tierra del otro mundo. Va completa y no como tinte, por el mismo motivo que las tres zonas.
uniform vec4 dead_dirt_color : source_color = vec4(0.3372549, 0.32156864, 0.29411766, 1.0);
uniform vec4 dead_dirt_dark : source_color = vec4(0.21176471, 0.20392157, 0.1882353, 1.0);

varying vec4 world_pos;

void vertex() {
	world_pos = MODEL_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 world_xz = world_pos.xz;
	vec3 albedo = zone_albedo(world_xz);
	if (dirt_amount > 0.0) {
		// Fuera del mapa el sampler devuelve blanco (hint_default_white + repeat_disable), o sea
		// "campo lleno": el borde del plano no se pinta de tierra por quedarse sin mapa.
		vec2 uv = (world_xz - clump_center) / max(clump_extent, 1.0) + 0.5;
		float density = texture(clump_map, uv).r;
		float bare = 1.0 - smoothstep(dirt_threshold - dirt_softness, dirt_threshold + dirt_softness, density);
		// El mismo manchon y los mismos escalones que usa la zona, para que la tierra se lea como
		// parte del mismo piso y no como una calcomania plana encima.
		float shade = texture(shade_noise, world_xz * shade_scale).r;
		shade = mix(shade_floor, 1.0, clamp(shade, 0.0, 1.0));
		shade = ceil(shade * shade_steps) / shade_steps;
		float blend = zone_world_blend(world_xz);
		vec3 dirt_base = mix(dirt_color.rgb, dead_dirt_color.rgb, blend);
		vec3 dirt_shadow = mix(dirt_dark.rgb, dead_dirt_dark.rgb, blend);
		vec3 dirt = mix(dirt_base, mix(dirt_shadow, dirt_base, shade), shade_amount);
		albedo = mix(albedo, dirt, bare * dirt_amount);
	}
	ALBEDO = albedo;
	SPECULAR = 0.0;
	ROUGHNESS = outline_mask;
}

void light() {
	// El calado se aplica a la ATENUACION y no al albedo: lo que cambia es cuanta luz llega, igual
	// que si la copa tuviera agujeros de verdad.
	// Solo la DIRECCIONAL. El calado significa "la copa tapa el sol", y para una luz omni
	// ATTENUATION no es sombra sino caida por distancia: lejos de una luciernaga vale casi 0, el
	// calado lo lee como sombra cerrada y le abre huecos de luz a medio campo. Peor, en Forward+
	// las omni se asignan por TILES de pantalla, asi que eso pasaba solo en los tiles que tocaban
	// la luciernaga: cuadrados pegados a la pantalla que se movian con la camara.
	//
	// El mismo if cubre el relleno, que ademas se sumaba una vez POR LUZ.
	float atten = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		atten = leaf_shadow_attenuation(shade_noise, ATTENUATION, world_pos.xz);
	}
	float light = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += light * (LIGHT_COLOR / PI) * atten;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += leaf_shadow_fill(atten);
	}
}
