# Metodología de desarrollo — Egoist v2

Guía operativa para trabajar en este proyecto. Tres operaciones posibles — **crear**, **modificar**, **borrar** — cada una con su flujo.

> [!important] Este archivo guarda SOLO procesos
> El **estado de cada sistema** (E0–E4) vive en la bóveda: en el `system_status` del frontmatter de su nodo, agregado automáticamente por `Bases/Sistemas.base`. El **ciclo E0–E4** está definido en `obsidian/Metodologia V2.md`.
> No duplicar ninguna de las dos cosas acá. Una tabla de estado paralela no se desincroniza solamente: termina afirmando cosas que no son ciertas.

## Qué skill invocar y cuándo

| Skill | Cuándo |
|---|---|
| `/arranque` | Al empezar cualquier sesión. Entra a la bóveda, verifica el MCP godot-ai y baja al nodo del sistema que toque. |
| `/godot-gdscript-patterns` | Al **diseñar** un sistema nuevo de gameplay: elegir patrón (state machine, autoload, Resource, componente, pooling) y ver implementaciones de referencia. |
| `/godot-ui` | Todo lo que toque `ui/`: HUD, menús, inventario, diálogos. Control nodes, containers, anchors, themes, focus para gamepad. |
| `/godot-best-practices` | Al **escribir o revisar** GDScript: naming, tipado, orden de secciones del script, señales tipadas, anti-patrones. Es el estándar de estilo de este repo. |

Regla práctica: patterns para decidir **qué** construir, best-practices para decidir **cómo** escribirlo, ui para todo lo visible en pantalla.

**Quién promueve el estado**: hasta **E2** promueve Claude — es verificable en el código (funciona + knobs en tuning). **E2→E3** y **E3→E4** las decide **Tutupa jugando**; el feel no se verifica sin jugar.

---

## 0. Sesiones en paralelo: un tester y dos workers

Se trabaja con **tres sesiones de Claude a la vez** sobre la misma carpeta. El rol se da al arrancar:
`/arranque tester` o `/arranque worker <tarea>` (el detalle de cada rol vive en las skills `/tester`
y `/worker`; acá solo la regla).

| Rol | Hace | Nunca |
|---|---|---|
| **Tester** (uno) | Corre el juego entero (`project_run(mode="main", autosave=false)`), compara `current_run_errors` contra la línea base, responde VERDE/ROJO, le pasa a Tutupa los playtests de a uno. | Editar código, `.tres`, escenas o la bóveda. |
| **Worker** (dos) | Revisa si ya existe algo así (paso 1a), reserva sus archivos, programa, documenta su nodo, pide integración al tester. | Correr, parar o reimportar el juego. Tocar un archivo reservado por el otro. |

- **Un solo dueño del editor**: hay un solo Godot y un solo MCP. Si dos sesiones corren y paran el
  juego, se pisan las corridas y cada una lee el log de la otra como propio.
- **Tablero**: `.claude/coordinacion/tablero.md` (local, fuera de git) — tester, línea base,
  reservas de archivos, cola de integración y cola de playtests.
- **ROJO frena la línea**: nadie pide integración hasta que el culpable lo arregle.
- **Commit en verde**: con VERDE el worker commitea solo sus archivos con el nodo en **E2**. Cuando
  Tutupa lo aprueba jugando, va un **segundo commit** con el tuning final y el nodo en **E3**.
- Sin roles (`/arranque` a secas) se trabaja como una sola sesión, con el pipeline de la sección 4.

---

## 1. CREAR un sistema nuevo

### 1a. Antes de escribir una línea

1. **¿Ya existe?** Revisar los módulos actuales — el proyecto ya tiene Health, Hurtbox/Hitbox, InputBuffer, WorldMembership, `run_attack_sequence`, Perception, GroundLocomotion, ataques componibles. No duplicar lo que un módulo existente ya resuelve o casi resuelve.
2. **¿Qué tipo de pieza es?** Tabla de decisión:

| El sistema es… | Entonces es… | Ejemplo existente |
|---|---|---|
| Estado global que TODOS leen | Autoload (última opción; solo servicios finos, sin lógica de gameplay) | `WorldManager`, `ComboTracker` |
| Comportamiento adjuntable a un dueño | Nodo hijo componible con `setup(body)` | `WorldMembership`, `MeleeAttack` |
| Números tuneables | Resource `.gd` + instancia `.tres` en `data/` | `PlayerTuning`, `SwordTuning` |
| Aviso de que algo pasó | Señal (pasado, snake_case, tipada) | `Health.died`, `Hurtbox.hit` |
| Verbo opcional del dueño | Duck typing `has_method()` | `launch` / `slam` / `try_parry` |
| Algo visible en pantalla | `CanvasLayer` + Controls que SOLO escuchan señales | `HUD` |

3. **¿Dónde vive?** Estructura feature-based: escena + script juntos en la carpeta del dominio (`player/`, `combat/`, `enemies/`, `world/`, `ui/`, `visual/`). Nada de carpetas `scripts/` y `scenes/` separadas.

### 1b. Contratos del proyecto (checklist al implementar)

- [ ] `class_name` + **tipado estático total** (variables, parámetros, retornos).
- [ ] Orden de secciones: señales → enums → exports → consts → vars públicas → vars privadas (`_`) → `@onready` → lifecycle → métodos públicos → privados.
- [ ] Comunicación: **señal hacia arriba, llamada hacia abajo**. Nunca `get_parent().get_parent()`, nunca polling de estado que una señal puede avisar.
- [ ] Capas de física por código desde `World.LAYER_*` en `_ready` — nunca a mano en el editor.
- [ ] Tiempo: `World.now()`. Módulo hermano: `World.find_sibling()`. No reinventarlos.
- [ ] Todo tunable nace en un Resource `.tres` en `data/` (excepción documentada: enemigos usan `@export` por escena hasta el 2º tipo).
- [ ] Referencias a nodos: `@onready var x: Tipo = $Path` (u opcional con `get_node_or_null`). Paths cortos; `%NombreUnico` si el path se vuelve profundo.
- [ ] Si es UI: containers (`VBox`/`HBox`/`Margin`/`Grid`), no posiciones absolutas; theme como `.tres` reusable si crece; la UI no decide gameplay.

### 1c. Cerrar

1. Verificar con el **MCP godot-ai** (ver `CLAUDE.md`). Los errores preexistentes del log no cuentan: comparar contra la línea base antes de concluir que algo se rompió.
2. Probar el feel corriendo **el juego entero, sin escena en particular** (la main scene de
   `project.godot`; con el MCP, `project_run(mode="main")`). Tutupa juega y tunea el `.tres`.
3. **Clasificar**: actualizar el `system_status` en el nodo de la bóveda que le corresponde (E3+ requiere aprobación jugando).
4. Commit (`feat(scope): …`) — incluye el cambio de estado del nodo. Nunca cerrar sesión con trabajo al aire.

---

## 2. MODIFICAR un sistema existente

### 2a. Mapear el impacto ANTES de tocar

Grep de consumidores del módulo:
- ¿Quién **conecta sus señales**? (`\.señal\.connect`)
- ¿Quién **llama sus métodos**? (nombre del método)
- ¿Quién lo referencia por **duck typing**? (`has_method("verbo")` — cambiar la firma de un verbo rompe a todos los que lo llaman con `call()` sin que el parser avise)
- ¿Qué **escenas `.tscn`** referencian el script? (grep del nombre de archivo en `*.tscn`)
- ¿Está en un **grupo** que otros consultan? (`"player"`, `"enemy"`, `"hurtbox"`)

### 2b. Reglas al cambiar

- **Cambiar la firma de una señal** = actualizar TODOS los `connect` y handlers en el mismo cambio.
- **Renombrar un `@export` resetea su valor en todas las escenas/`.tres`** (guardan por nombre — la lección de v1). Migración: agregar el export nuevo, copiar los valores a mano en los `.tscn`/`.tres` afectados, borrar el viejo. Nunca renombrar "al pasar".
- Un tunable nuevo nace en `.tres`, nunca como const "provisoria".
- **Regla de 2**: no extraer base class / strategy / helper hasta que exista el segundo caso real (así se hizo con `run_combo_chain`).
- Cambios de feel (tiempos, ventanas, gravedad, ángulos) se hacen en el `.tres`, no editando código — si el valor no está en tuning, primero se migra a tuning.
- Duck typing: si se agrega un verbo nuevo (estilo `launch`/`slam`), documentarlo en el docstring de `Hurtbox` (es el registro de verbos del proyecto).

### 2c. Cerrar

Igual que crear (MCP + feel + commit), más:
- **Aplicar la regresión de estado**: si el nodo de la bóveda estaba en E3/E4, baja un nivel su `system_status` hasta re-probarse jugando. Un refactor no conserva la aprobación de feel que tenía el código anterior.
- Si el cambio establece una convención nueva → agregarla al `CLAUDE.md` (una línea, no un ensayo).
- Si el cambio altera la verdad de diseño → actualizar el nodo de la bóveda, nunca este archivo.

---

## 3. BORRAR un sistema

Borrar es la operación con más huérfanos silenciosos en Godot. Qué implica:

### 3a. Checklist de huérfanos (buscarlos TODOS antes de borrar)

- [ ] **Consumidores**: señales conectadas, llamadas directas, `has_method("verbo")` de ese módulo.
- [ ] **Escenas**: todo `.tscn` con `ext_resource` al script o a su escena (grep del nombre de archivo). Una escena con script roto falla al cargar.
- [ ] **`project.godot`**: si era autoload → quitarlo de `[autoload]`; si usaba input actions o layer names propios → evaluarlos.
- [ ] **`data/`**: el `.gd` de tuning y el `.tres` que quedan huérfanos se borran con el sistema.
- [ ] **`.uid`**: cada `.gd` borrado se lleva su `.gd.uid` (mismo nombre).
- [ ] **Docs**: el nodo del sistema en la bóveda y los wikilinks que le entran; referencias en `CLAUDE.md` y en este archivo.

### 3b. Orden seguro

1. Desconectar/adaptar consumidores (que el juego funcione SIN el sistema, aún presente).
2. Borrar módulo + escena + `.uid`.
3. Borrar su data (`.gd` de tuning + `.tres`).
4. Limpiar `project.godot` si aplica.
5. Verificar con el MCP godot-ai — es la red de seguridad: las referencias rotas explotan al cargar.
6. **Commit separado, solo del borrado** (`refactor(scope): eliminar X`) — un delete puro es trivial de revertir; mezclado con otra cosa, no.

### 3c. Cuándo NO borrar

- Stub de una línea que marca trabajo futuro planificado (`lock_on.gd`, `player_swing.gd`) → se queda: es un marcador barato.
- "Quizás lo usemos después" NO es razón para conservar código muerto real: git lo recuerda. Si no tiene consumidor ni plan, se borra.

---

## 4. Pipeline común de cierre (resumen)

Todo cambio, sin importar la operación:

```
verificar con el MCP godot-ai (contra la línea base del log)
  → probar feel corriendo el juego entero (sin escena en particular)
  → actualizar system_status en el nodo de la bóveda (si cambió)
  → commit convencional (tipo(scope): …)
```

Si un paso falla, no se avanza al siguiente ni se declara "listo".

Con sesiones en paralelo (sección 0) el orden cambia: el commit va en verde, antes del feel, y la
aprobación jugando cierra con un segundo commit que sube el nodo a E3.
