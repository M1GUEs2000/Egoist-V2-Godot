class_name StunSettings extends Resource
## Stun de un golpe: cuanto poise le come y cuanto dura si lo quiebra. Lo define QUIEN ataca
## (arma, ataque cargado, dash, enemigo), no el receptor — asi cada fuente pega distinto y un
## cargado puede tener su propio poise sin tocar codigo. Instancias .tres viven en data/.
##
## El poise_damage NO decide solo: se acumula en el Poise del receptor (combat/poise.gd) y el
## stun entra recien cuando ese acumulado supera su reserva.

## Poise que come este golpe. Alto = quiebra en pocos golpes (Mazo); bajo = hay que insistir
## (Espada). 0 = nunca staggerea, solo hace daño.
@export var poise_damage := 1.0
## Duracion del stun si quiebra al objetivo en el suelo, en segundos.
@export var grounded := 1.0
## Duracion del stun si quiebra al objetivo en el aire. No controla Float ni hang.
@export var airborne := 1.0
## Meter ganado al conectar ESTE golpe, en barras. El valor vive junto al stun porque ambos
## describen el impacto concreto; 0 = no genera meter (default para especiales que lo gastan).
@export var meter_gain_on_hit := 0.0
## Dano de ESTE golpe. -1 = usa el default del atacante (1.0 para el player, attack_damage para
## el enemigo). >=0 = ese valor exacto, antes de aplicar damage_scale del paso.
@export var damage := -1.0
## Cuanto llena ESTE golpe la barra de escape del player (ver PlayerEscape). La barra mide
## `escape_max_fill` golpes ligeros: 1 = un golpe ligero, 2 = uno pesado, 0 = no la llena.
@export var escape_fill := 1.0
## Rompe la armadura de locura del enemigo (GroundedEnemy `madness_armor_points`): este golpe stunea
## y levanta/empuja a un loco aunque todavia le queden golpes por aguantar. Para los golpes propios
## de cada enemigo contra los locos (veloz: el dash que eleva; fuerte: el uppercut). Tutupa 2026-10-28.
@export var breaks_madness_armor := false

func duration_for(is_airborne: bool) -> float:
	return airborne if is_airborne else grounded
