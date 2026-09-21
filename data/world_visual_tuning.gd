@tool
class_name WorldVisualTuning extends Resource
## Fuente UNICA de toda la paleta atmosferica de los dos mundos: cielo, nubes, estrellas, mar,
## luz ambiente, niebla y luz direccional. Lo consume visual/world_visual.gd, que hace dos cosas
## distintas con esto y conviene no confundirlas:
##
##   1. Empuja las paletas ENTERAS (los pares living_*/dead_*) a los uniforms de los shaders una
##      sola vez, al abrir la escena. Los shaders mezclan solos leyendo el global `world_blend`,
##      en GPU, sin GDScript por frame. Aca entran el cielo (visual/sky/world_sky.gdshader) y el
##      mar (visual/water_toon.gdshader).
##   2. Interpola por frame lo que NO es shader y no tiene forma de leer el global: ambiente,
##      niebla y el color/energia del DirectionalLight3D, que son propiedades de nodo/Resource.
##
## Por eso los valores de cielo y mar NO se editan mas en world_sky_material.tres ni en
## water_toon_material.tres: esos materiales conservan solo forma y movimiento (tiling, viento,
## tamano de espuma, olas). La paleta vive aca. Sin un nodo WorldVisual en la escena los shaders
## caen a los defaults declarados en su propio archivo.
##
## Por que NO sale de WorldColorsTuning: aquellos son los dos colores IDENTITARIOS del proyecto
## (vivo / muerto) que tiñen piezas puntuales — bloques, spike walls, enemigos. Esto es fondo de
## pantalla completa: con el color identitario puro quedaria un plano de horizonte a horizonte y
## le comeria la lectura a las piezas que SI tienen que gritar ese color. Son paletas hermanas,
## no la misma, y se tunean por separado a proposito.

@export_group("Cielo vivo")
## Cenit del cielo en el mundo vivo.
@export var living_sky_top := Color(0.6901961, 0.8862745, 0.6627451)
## Horizonte del cielo en el mundo vivo.
@export var living_sky_horizon := Color(0.49019608, 0.7254902, 0.6392157)
## Horizonte del suelo del domo del cielo (la mitad de abajo) en el mundo vivo.
## OJO: la camara del juego es isometrica y mira HACIA ABAJO, asi que del domo se ve casi solo
## esta mitad. Los dos `ground_*` son los que mueven el fondo; los dos `sky_*` de arriba
## practicamente no se ven salvo que el FOV asome por encima del horizonte.
@export var living_ground_horizon := Color(0.36232445, 0.6742426, 0.6688794)
## Fondo del suelo del domo del cielo en el mundo vivo.
@export var living_ground_bottom := Color(0.18042406, 0.32317886, 0.34568167)
## Color de las nubes en el mundo vivo.
@export var living_cloud := Color(1.0, 1.0, 1.0)

@export_group("Cielo muerto")
## Cenit del cielo en el mundo muerto.
@export var dead_sky_top := Color(0.7294118, 0.06666667, 0.42745098)
## Horizonte del cielo en el mundo muerto.
@export var dead_sky_horizon := Color(0.38431373, 0.17254902, 0.3882353)
## Horizonte del suelo del domo del cielo en el mundo muerto.
@export var dead_ground_horizon := Color(0.43604323, 0.15938717, 0.28782684)
## Fondo del suelo del domo del cielo en el mundo muerto.
@export var dead_ground_bottom := Color(0.085299306, 0.015680945, 0.017286422)
## Color de las nubes en el mundo muerto.
@export var dead_cloud := Color(0.35, 0.18, 0.42)

@export_group("Panorama del cielo")
## El panorama equirectangular del mundo VIVO. Solo lo lee el cielo de dos texturas
## (world/stylized_3/campo_sky.gdshader), que es el que usan las escenas stylized; el domo
## procedural (visual/sky/world_sky.gdshader) ignora esto y se pinta con los colores de arriba.
##
## Es un Texture2D suelto, no un preset: cualquier equirectangular sirve, venga del pack AllSky o
## de afuera. Dejarlo vacio devuelve el cielo al panel `Controls`, que lo elige de su enum de 10.
@export var living_sky_panorama: Texture2D
## El panorama del mundo MUERTO. El cielo no puede virar por barrido como el cesped -- se dibuja al
## infinito y no tiene posicion contra la que medir el frente -- asi que los dos panoramas se
## cruzan por tiempo con `world_blend`, el mismo numero que mueve el resto de esta paleta.
##
## Vacio con `living_sky_panorama` lleno = el mundo muerto reusa el vivo. Es a proposito: la
## textura faltante pintaria el cielo de NEGRO justo al virar, que se lee como un bug y no como un
## mundo.
@export var dead_sky_panorama: Texture2D

@export_group("Estrellas")
## Color de las estrellas. No tiene par vivo/muerto porque las estrellas ya escalan con el blend
## dentro del shader: valen cero en el mundo vivo y se llenan en el muerto.
@export var star_color := Color(1.0, 1.0, 1.0)

@export_group("Mar vivo")
## Azul de lo hondo en el mundo vivo. La rampa del agua es casi UN SOLO TONO a proposito: el
## contraste lo pone la espuma, no la diferencia entre estos tres.
@export var living_water_deep := Color(0.28627452, 0.60784316, 0.7607843)
## Azul de lo bajo en el mundo vivo.
@export var living_water_shallow := Color(0.3647059, 0.6666667, 0.78431374)
## Banda de cresta de la ola en el mundo vivo.
@export var living_water_crest := Color(0.4862745, 0.7647059, 0.81960785)
## Espuma (vetas + anillo de orilla) en el mundo vivo.
@export var living_water_foam := Color(0.8666667, 0.8745098, 0.8627451)

@export_group("Mar muerto")
## Azul de lo hondo en el mundo muerto.
@export var dead_water_deep := Color(0.019607844, 0.60784316, 0.60784316)
## Azul de lo bajo en el mundo muerto.
@export var dead_water_shallow := Color(0.03137255, 0.6862745, 0.61960787)
## Banda de cresta de la ola en el mundo muerto.
@export var dead_water_crest := Color(0.05882353, 0.8117647, 0.6431373)
## Espuma en el mundo muerto.
@export var dead_water_foam := Color(0.654902, 0.654902, 0.654902)

@export_group("Luz vivo")
## Luz ambiente del mundo vivo.
@export var living_ambient := Color(0.1671524, 0.3558992, 0.21972784)
## Color de la NIEBLA en el mundo vivo. Con la camara isometrica mirando hacia abajo, este es el
## color que de verdad se lee como "el fondo": la niebla del Environment tiñe la distancia y, via
## `fog_sky_affect`, tambien el cielo. Si solo se cambian los colores del cielo y no este, el
## fondo casi no se mueve — la niebla lo tapa.
@export var living_fog := Color(0.5197607, 0.6888187, 0.72289366)
## Color de la luz direccional (el "Sol") en el mundo vivo. NO es el disco del sol que se dibuja
## en visual/sky/world_sky.gdshader — ese usa LIGHT0_DIRECTION y no vira con el mundo a proposito
## (el pedido fue que "se haga como de noche", no que el sol cambie de color en el cielo). Esto es
## solo la luz que de verdad ilumina la geometria.
@export var living_sun_color := Color(1.0, 1.0, 1.0)
## Energia de la luz direccional en el mundo vivo.
@export var living_sun_energy := 1.0

@export_group("Luz muerto")
## Luz ambiente del mundo muerto.
@export var dead_ambient := Color(0.37143672, 0.06951041, 0.11435018)
## Color de la NIEBLA en el mundo muerto. Ver living_fog: es el knob que mas mueve el fondo.
@export var dead_fog := Color(0.3181031, 0.16347852, 0.19736183)
## Color de la luz direccional en el mundo muerto: apagado, para que la escena se lea "de noche"
## al cambiar de mundo sin tocar el disco del sol del cielo. Ver living_sun_color.
@export var dead_sun_color := Color(0.55, 0.65, 0.95)
## Energia de la luz direccional en el mundo muerto. Bien por debajo de living_sun_energy: la
## caida de brillo es la mitad de la lectura de "noche", el color solo no alcanza.
@export var dead_sun_energy := 0.35

@export_group("Cesped vivo")
## Extremo A del degradado de parches del cesped en el mundo vivo (ver visual/grass.gdshader:
## grass_patch_color). El ruido de mundo elige un punto entre A y B por mata, no es un degradado
## raiz->punta de una sola hoja.
@export var living_grass_primary := Color(0.5176471, 0.7882353, 0.827451)
## Extremo B del degradado de parches del cesped en el mundo vivo.
@export var living_grass_secondary := Color(0.3372549, 0.61960787, 0.44313726)

@export_group("Cesped muerto")
## Extremo A del degradado de parches del cesped en el mundo muerto.
@export var dead_grass_primary := Color(0.023529412, 0.6431373, 0.6117647)
## Extremo B del degradado de parches del cesped en el mundo muerto.
@export var dead_grass_secondary := Color(0.11372549, 0.25490198, 0.35686275)

@export_group("Cesped nuevo vivo")
## El cesped nuevo (visual/grass_new/) NO usa el par primary/secondary del viejo: pinta por RUIDO,
## con tres colores base que se eligen por umbral (albedo1 de fondo, albedo2 y albedo3 en parches)
## mas dos de acento para las briznas sueltas. Por eso son 5 y no 2, y por eso no se pueden
## reusar los living_grass_* de arriba.
## Color de fondo del cesped nuevo en el mundo vivo (el que se ve donde no cae ningun parche).
@export var living_grass_new_albedo1 := Color(0.52156866, 0.7529412, 0.6313726)
## Primer color de parche del cesped nuevo en el mundo vivo.
@export var living_grass_new_albedo2 := Color(0.5176471, 0.7882353, 0.827451)
## Segundo color de parche del cesped nuevo en el mundo vivo. Pisa al primero donde se solapan.
@export var living_grass_new_albedo3 := Color(0.47058824, 0.7529412, 0.75686276)
## Color de la brizna de acento 1 del cesped nuevo en el mundo vivo.
@export var living_grass_new_accent1 := Color(0.5214814, 0.752047, 0.6325457)
## Color de la brizna de acento 2 del cesped nuevo en el mundo vivo.
@export var living_grass_new_accent2 := Color(0.5435358, 0.7869661, 0.8845384)

@export_subgroup("Oscuros y puntas vivos")
## Cada zona lleva ademas SU oscuro y SU punta, no un oscuro global: es lo que hace que un parche
## celeste siga siendo celeste en su sombra en vez de irse a gris, y lo que permite tener un area
## con las puntas encendidas y otra con las puntas apagadas. Los lee `zonas.gdshaderinc`, o sea el
## cesped Y el piso del campo (stylized_scene_3). El cesped viejo de grass_new los ignora.
@export var living_grass_new_dark1 := Color(0.16831376, 0.43670589, 0.29568633)
@export var living_grass_new_dark2 := Color(0.12054906, 0.43443137, 0.47992158)
@export var living_grass_new_dark3 := Color(0.10690196, 0.4344314, 0.43898040)
@export var living_grass_new_tip1 := Color(0.88, 0.95, 0.80)
@export var living_grass_new_tip2 := Color(0.78665870, 1.14811575, 1.17070687)
@export var living_grass_new_tip3 := Color(0.80, 0.94, 0.95)

@export_group("Cesped nuevo muerto")
## Color de fondo del cesped nuevo en el mundo muerto.
@export var dead_grass_new_albedo1 := Color(0.023529412, 0.6431373, 0.6117647)
## Primer color de parche del cesped nuevo en el mundo muerto.
@export var dead_grass_new_albedo2 := Color(0.11372549, 0.25490198, 0.35686275)
## Segundo color de parche del cesped nuevo en el mundo muerto.
@export var dead_grass_new_albedo3 := Color(0.0627451, 0.4392157, 0.4862745)
## Color de la brizna de acento 1 del cesped nuevo en el mundo muerto.
@export var dead_grass_new_accent1 := Color(0.023529412, 0.6431373, 0.6117647)
## Color de la brizna de acento 2 del cesped nuevo en el mundo muerto.
@export var dead_grass_new_accent2 := Color(0.11372549, 0.25490198, 0.35686275)

@export_subgroup("Oscuros y puntas muertos")
## Los mismos seis del mundo vivo, del otro lado del viraje. Van COMPLETOS y no como un tinte sobre
## los vivos: un multiplicador global dejaria las tres zonas a la misma distancia relativa entre si
## que en el vivo, o sea el mismo campo pintado de otro color en vez de otro campo.
@export var dead_grass_new_dark1 := Color(0.012, 0.33, 0.315)
@export var dead_grass_new_dark2 := Color(0.055, 0.13, 0.185)
@export var dead_grass_new_dark3 := Color(0.03, 0.225, 0.25)
@export var dead_grass_new_tip1 := Color(0.45, 0.72, 0.70)
@export var dead_grass_new_tip2 := Color(0.35, 0.42, 0.55)
@export var dead_grass_new_tip3 := Color(0.40, 0.62, 0.66)

@export_group("Transicion")
## Cuanto tarda el viraje cuando el switch cae DE GOLPE (sin onda: WorldManager.switch_world sin
## origen, o scan speed en 0). Con onda este numero no se usa: la transicion dura exactamente lo
## que tarda el frente en llegar a su alcance maximo, para que cielo y geometria terminen juntos.
@export var instant_switch_duration := 0.3
## Curva del viraje. 1.0 = lineal. >1 arranca lento y se acelera al final (el cielo aguanta y se
## da vuelta sobre el cierre); <1 se va de una y desacelera. Solo cambia el REPARTO del tiempo,
## nunca la duracion total.
@export_range(0.25, 4.0, 0.05) var blend_curve := 1.0
