// Color de contorno por modelo. El contorno es un postproceso de pantalla (pixel_outline_post) y no
// sabe que modelo hay en cada pixel: lo unico por objeto que lee es el buffer normal_roughness. Por
// eso el modelo escribe en su ROUGHNESS el indice de la paleta (0..31) que quiere para su linea, y el
// postproceso lo decodifica. Nuestros shaders tienen specular_disabled, asi que la roughness no se ve.
//
// El indice va invertido (0 = roughness 1.0) para que todo lo que no se toque —y cualquier material
// con roughness 1— caiga en el 0, el color por defecto.
//
// Se elige POR INSTANCIA, sin duplicar materiales: inspector del MeshInstance3D > Instance Shader
// Parameters > outline_color. En niveles de Blender, Custom Property `contorno` (level_import.gd).
//
// OJO: Godot no recompila a quien incluye este archivo cuando cambia. Guardar tambien el .gdshader.

instance uniform int outline_color : hint_range(0, 31) = 0;

// Lo que el fragment escribe en ROUGHNESS. Quien lo usa pone, al final de su fragment():
//   ROUGHNESS = outline_color_roughness();
//   if (outline_color > 0) { SPECULAR = 0.0; }
// El SPECULAR en 0 apaga el reflejo ambiente: una roughness baja mostraria el cielo como espejo, y
// aca la roughness solo transporta el numero.
float outline_color_roughness() {
	return 1.0 - float(outline_color) / 31.0;
}
