class_name SwordTrailTuning extends RibbonTrailTuning
## Tuning de la estela de la Espada (ver visual/sword_trail.gd y visual/sword_trail.gdshader).
## Instancia editable: data/sword_trail_tuning.tres.
##
## Es un Resource propio y no campos sueltos en SwordTuning porque la estela es una capa VISUAL:
## no toca posicion, dano ni timing de nadie. Tocar estos numeros no puede cambiar el feel del
## combate, y esa separacion es justamente lo que se quiere poder afirmar sin releer el codigo.
##
## Que NO vive aca: CUANDO se dibuja la estela. Eso lo decide la ventana de dano del golpe
## (WeaponBase.begin_damage_window), que a su vez sale del AttackClip del paso. La estela empieza y
## termina con el hitbox de la hoja, asi que un golpe que abre tarde su ventana tambien deja la
## estela tarde, sin que haya un segundo lugar donde eso se tunee.
##
## Organizacion del inspector igual que el resto del tuning del arma: un grupo por decision, no por
## tipo de dato.

@export_group("Cinta")
## Dibuja la cinta clasica de la hoja. Apagada solo se oculta: sigue muestreando, porque de ella
## salen la direccion del barrido y el punto de contacto. El blur y las rayas (SwordSwingFx) no
## dependen de esto.
@export var ribbon_visible := true

@export_group("Color")
## Color de la estela cuando el golpe PAGO barra: RT en los taps direccionales, cualquier cargado,
## sweet spot. El azul de `tint` es el gesto gratis.
##
## Es el unico canal que dice "esto costo" MIENTRAS el golpe sale. Todo lo demas que cambia con la
## barra —mas dano, mas recorrido, el paso extra, la onda de corte— no se ve hasta que conecta o
## hasta que ya termino, asi que sin esto el jugador no tiene como leer en el momento si su RT
## entro o si se quedo sin barra.
@export var meter_tint := Color(1.0, 0.16, 0.14)
