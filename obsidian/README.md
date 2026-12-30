---
title: Egoist V2 - Boveda Godot
tags:
  - egoist
  - godot
  - home
aliases:
  - Inicio
  - Home
status: active
engine: Godot 4.7
---

# Egoist V2

> [!abstract] Concepto
> Hack and slash 3D con traversal, plataforming y dos mundos. El jugador es un neutro, ni vivo ni muerto, que busca revivir atravesando una isla donde la vida y la muerte se mezclan.

Esta es la boveda nueva del proyecto Godot. La boveda vieja queda como archivo historico de intencion; esta boveda es la fuente operativa para V2.

## Estado actual

| Area | Estado |
|---|---|
| Motor | Godot 4.7, Forward Plus, Jolt Physics |
| Codigo | GDScript tipado estatico |
| Main scene | La que declara `project.godot`. El juego se corre **entero, sin escena en particular** — nunca una escena suelta. |
| Hito activo | H1 — Vertical Slice (ver [[hitos]]) |
| Fuente historica | `C:/Users/Tutupa/Documents/Proyectos/Egoist/Boveda` |

## Navegacion

La boveda se navega por nodos. Primero se lee este README, despues [[Arquitectura Godot]] para entender el mapa general, y luego se entra al nodo especifico del trabajo. Cada nodo grande usa carpeta + nota indice con el mismo nombre, por ejemplo `Gameplay/Armas/Armas.md` o `Gameplay/Enemigos/Enemigos.md`.

| Nodo | Que contiene |
|---|---|
| [[Arquitectura Godot]] | Estructura real del repo y contratos tecnicos. |
| [[Diccionario]] | Glosario: que significa cada termino del proyecto y como se llama en el codigo. |
| [[Integraciones]] | Dependencias externas: Godot, Blender, LimboAI, Claude, Codex. |
| [[Metodologia V2]] | Flujo para crear, modificar, borrar y clasificar sistemas E0-E4. |
| [[Combate]] | Slots X/Y, espada, hitbox/hurtbox, meter, parry, input feel. |
| [[Traversal]] | World switch, dash, salto, airdash, bloques, cadenas y momentum. |
| [[Camara]] | Follow en perspectiva y rotacion horizontal por stick (CameraRig). |
| [[Brazo]] | Habilidad permanente: puño remoto con lock-on pasivo para combate y traversal. |
| [[Enemigos]] | Identidad, estados, salud, armadura, mundo y objetos golpeables. |
| [[IA]] | Arbol de decision (LimboAI), percepcion, persecucion, ataques y ecosistema vivo. |
| [[Armas]] | Roadmap de armas y personalidad por slot. |
| [[Areas]] | Zonas 0-5, X e Y: ver [[Mapa de Zonas]]. |
| [[Historia]] | Mascaras, NPCs, plot twist y finales. |
| [[Exploracion]] | Runas, consumibles, secretos y recompensas opcionales. |
| [[Animacion]] | Pipeline UAL, enemigo animado H1 y retarget/personaje final H3. |
| [[VFX]] | Efectos visuales: contrato VfxInjector, reproductores (flipbook, particulas, humo) y la estela de la hoja. |
| [[Niveles]] | **Como se hace un nivel**: armado en Blender con Empties etiquetados, importado y convertido solo. Leer antes de tocar cualquier nivel. |
| [[Blender Pipeline]] | Regla de arte, targets tecnicos y workflow por asset. |
| [[Direccion de Arte]] | Estilo visual objetivo (H3): 3D pixel art estilo t3ssel8r — stack tecnico e impacto en camara/glow. |
| [[Viraje de Mundo]] | Como cambia el arte al switchear: `world_blend`, quien pinta cielo/mar/cesped/luz y con que tiempos. |
| [[Paleta Mundo Vivo]] | Todos los colores del mundo vivo: cielo, mar, cesped, luz. |
| [[Paleta Mundo Muerto]] | Todos los colores del mundo muerto: cielo, mar, cesped, luz. |
| [[Cesped]] | Sistema tecnico del cesped: forma, viento, billboard, color por parche e interaccion con la luz del toon shader. Variantes: [[Cesped procedural]] y [[Cesped Terrain3D]]. |
| [[Superficies Splat]] | Mallas pintadas por splatmap desde Blender: material por color, versión por orientación (piso/pared/techo). Hoy, el puente. |
| [[Arboles estilizados]] | Tres variantes de Blender para stylized_scene, follaje con viento y paleta/barrido compartidos con el cesped. |
| [[Arboles con hojas]] | Ramas a mano + copas por icoesfera: hojas billboard con atlas de musgo, corteza 256 px e inclinacion hacia el sol. |
| [[tareas]] | Hub del kanban: subtareas por estado (pendientes, en progreso, completadas). |
| [[hitos]] | Los hitos H0-H5 en un solo nodo: metas, puerta de salida y roadmap. |
| [[ideas]] | Ideas potenciales, no comprometidas. |

## Reglas madre

> [!important] Hacer un nivel
> Todo nivel se arma con el metodo de [[Niveles]] (Blender + `level_import.gd`). Antes de crear,
> modificar o revisar un nivel, se lee ese nodo primero.

> [!important]
> El world switch ya no vive en dodge por default. Se gana por triggers: pickup, muerte, modificador de accion, HUD o especiales.

> [!warning]
> Cero arte final antes de H3. H1 se gana con feel, greybox y claridad mecanica.

## Bases

- [[Sistemas.base]]: sistemas por estado de madurez E0-E4.
- [[Hitos.base]]: los mismos sistemas, agrupados por hito (H0-H5).

Las subtareas usan el plugin **Tasks**: la fuente es [[backlog]] y el board por etapa vive en [[tareas]].

## Relacionado

- [[Arquitectura Godot]]
- [[hitos]]
- [[Decisiones Congeladas]]
