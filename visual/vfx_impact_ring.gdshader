shader_type spatial;
// Onda de choque del impacto del Mazo: un anillo procedural (SDF, sin textura de forma) que se
// expande y se erosiona a lo largo de la vida del efecto. `progress` 0->1 lo escribe el script
// (VfxMaceImpact) con su tween; radio y alpha se tunean con curvas en el inspector del material.
//
// blend_add + unshaded: convencion de efectos del proyecto (el negro se vuelve transparente solo
// y brillo >1 empuja el bloom), igual que flipbook_vfx.gdshader y sword_trail.gdshader.
render_mode blend_add, cull_disabled, unshaded, shadows_disabled, depth_draw_never;

// Vida del efecto, 0 = contacto, 1 = muerto. Lo maneja el script; no usa TIME para que el efecto
// dure exactamente lo que dura el impacto y se pueda scrubear al tunear.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
// Radio del anillo sobre la vida (CurveTexture). 1 = el borde del quad. Arranca chico y se abre
// rapido con caida suave: la onda pierde fuerza al alejarse del golpe.
uniform sampler2D radius_curve : repeat_disable;
// Alpha global sobre la vida (CurveTexture), ademas de lo que se coma la erosion.
uniform sampler2D alpha_curve : repeat_disable;
// Grosor del anillo, en las mismas unidades que el radio.
uniform float thickness : hint_range(0.01, 0.5) = 0.12;
// Aplastamiento vertical: <1 vuelve el anillo una elipse ancha. Es lo que hace leer el impacto
// como PESADO (una onda que revienta a lo ancho) en vez de una pompa de energia.
uniform float squash : hint_range(0.1, 1.0) = 0.45;

// Erosion: el ruido se come el anillo con umbral creciente (mismo patron que sword_trail).
uniform sampler2D erosion_noise : filter_linear, repeat_enable;
uniform float erosion_scale = 3.0;
uniform vec2 erosion_scroll = vec2(0.6, 0.0);
uniform float erosion_strength : hint_range(0.0, 1.0) = 0.85;
uniform float erosion_softness : hint_range(0.01, 1.0) = 0.3;

// Color runtime (los escribe VfxMaceImpact desde tint_color/brightness, contrato apply_look).
uniform vec4 tint : source_color = vec4(1.0, 0.85, 0.55, 1.0);
uniform float brightness : hint_range(0.0, 8.0) = 2.2;

void vertex() {
	// Billboard conservando la escala del nodo (mismo truco que flipbook_vfx.gdshader).
	mat4 mv = VIEW_MATRIX * MODEL_MATRIX;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = mat4(
		vec4(sx, 0.0, 0.0, 0.0),
		vec4(0.0, sy, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		mv[3]);
}

void fragment() {
	// Espacio centrado: -1..1 en el quad. Dividir Y por squash aplasta el anillo en elipse.
	vec2 p = UV * 2.0 - 1.0;
	p.y /= squash;
	float d = length(p);

	float radius = texture(radius_curve, vec2(progress, 0.5)).r;
	float ring = 1.0 - smoothstep(0.0, thickness, abs(d - radius));

	float noise = texture(erosion_noise, UV * erosion_scale + progress * erosion_scroll).r;
	float threshold = progress * erosion_strength;
	float erode = smoothstep(threshold, threshold + erosion_softness, noise);

	float alpha = texture(alpha_curve, vec2(progress, 0.5)).r;

	ALBEDO = tint.rgb * brightness;
	ALPHA = ring * erode * alpha * tint.a;
}
