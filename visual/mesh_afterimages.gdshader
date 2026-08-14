shader_type spatial;
// Silueta congelada del maniqui (ver visual/mesh_afterimages.gd). Cada ghost es una pose ya
// horneada con `bake_mesh_from_current_skeleton_pose()`: aca solo se decide COMO se ve, no cuando
// aparece ni cuanto vive.
//
// Contrato con el script: el unico parametro que se mueve en runtime es `alpha` (1 -> 0 sobre
// `fade_time`). Todo lo demas lo escribe MeshAfterimages una sola vez al nacer el ghost, desde el
// .tres — asi tunear el look es tocar el recurso, no el shader.
//
// blend_mix y NO blend_add, que es la convencion del resto de los VFX del proyecto: estas siluetas
// salen alrededor del jugador, o sea AL AIRE LIBRE, y el mundo de Egoist es gris claro (~0.75).
// Sumar sobre eso solo puede ir hacia el blanco: con brillo alto la silueta revienta en una mancha
// y con brillo bajo desaparece. En mezcla la silueta sobrevive contra cualquier fondo, y el glow no
// se pierde — el `glow_hdr_threshold` del mundo es 1.0, asi que un color por encima de 1 dispara el
// bloom igual (misma decision que VfxClash; ver la boveda, VFX > Aditivo o mezcla).
//
// `depth_draw_never` evita que un ghost se tape a si mismo donde la pose se cruza, pero el depth
// TEST queda: las siluetas no se ven a traves de las paredes.
render_mode blend_mix, cull_back, unshaded, shadows_disabled, depth_draw_never;

// Color de la silueta. Lo pone el .tres, no la textura: no hay textura.
uniform vec4 tint : source_color = vec4(0.93, 0.0, 0.35, 1.0);
// Opacidad global. ES el fade: el Tween del script lo lleva de 1 a 0 y el ghost muere ahi.
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
// Cuanto se cierra el borde sobre la silueta. Mas alto = anillo mas fino pegado al contorno.
uniform float fresnel_power : hint_range(0.1, 8.0) = 2.0;
// Cuanto del CUERPO se ve, con el borde siempre en 1. 0 = solo contorno (fantasma hueco),
// 1 = silueta llena. Es el knob que decide si esto lee como "cascara" o como "mancha".
uniform float body_fill : hint_range(0.0, 1.0) = 0.22;
// Multiplicador general del color. Por encima de 1 entra al bloom.
uniform float brightness : hint_range(0.0, 8.0) = 1.6;
// Cuanto MAS brilla el borde que el cuerpo. Es lo que sube el sweet spot.
uniform float rim_boost : hint_range(0.0, 8.0) = 1.4;

void fragment() {
	// Fresnel: 0 mirando de frente a la camara, 1 en el contorno de la silueta.
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, fresnel_power);

	// La mascara nunca baja de `body_fill`: el cuerpo se insinua y el borde manda.
	float mask = mix(body_fill, 1.0, rim);

	// Unshaded, asi que ALBEDO va derecho al framebuffer. El borde se lleva el brillo extra.
	ALBEDO = tint.rgb * brightness * (1.0 + rim * rim_boost);
	ALPHA = alpha * tint.a * mask;
}
