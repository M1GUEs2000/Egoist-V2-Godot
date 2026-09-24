---
name: arranque
description: Protocolo de arranque de sesión para el proyecto Godot "Egoist V2" (la reescritura en Godot 4, distinta del Unity original). Entra a la bóveda Obsidian de Godot/egoist-v-2, lee el README y la Arquitectura, y luego lee el nodo específico que pida el usuario o le pregunta con qué quiere familiarizarse. Úsala cuando el usuario diga "arranque", "/arranque", "vamos a arrancar", "arranquemos" o quiera ponerse al día con el proyecto Godot antes de trabajar.
---

# Skill: arranque

Protocolo de orientación al empezar una sesión sobre el proyecto Godot **Egoist V2** (la reescritura en Godot 4.7, fuente de verdad operativa actual — distinta del proyecto Unity original y de su bóveda vieja).

Es una skill de **lectura/orientación**, no de actualización. Para documentar cambios en la bóveda vieja de Unity existe `/boveda`; esta skill no escribe nada.

## Ubicación (crítico)

- Bóveda: `C:\Users\Tutupa\Documents\Proyectos\Egoist\Godot\egoist-v-2\obsidian`
- Repo Godot hermano (tiene su propio `CLAUDE.md` y `METODOLOGIA.md`): `C:\Users\Tutupa\Documents\Proyectos\Egoist\Godot\egoist-v-2`
- **No confundir** con la bóveda vieja de Unity en `C:\Users\Tutupa\Documents\Proyectos\Egoist\Boveda` (esa es solo referencia histórica; la gestiona la skill `/boveda`, no esta).

## Paso 0 — Verificar el servidor MCP de Godot (siempre, antes de todo)

Antes de leer la bóveda, verificar si el servidor MCP **godot-ai** está corriendo. Ese servidor vive dentro del editor de Godot (plugin "Godot AI") y expone `http://127.0.0.1:8000/mcp`; solo responde si Godot está abierto con el plugin activado.

- Comprobar con: `curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8000/mcp` (o revisar que `claude mcp list` muestre `godot-ai` como `Connected`).
- **Cualquier código HTTP cuenta como "responde"**, incluido `406` (es normal en este endpoint MCP: el servidor está arriba pero rechaza la request cruda de curl por falta de headers del protocolo MCP). Solo cuenta como caído si curl no devuelve ningún código (connection refused / timeout / `000`).
- Ante la duda, `claude mcp list` es la fuente mas confiable: si lista `godot-ai` como `✔ Connected`, el servidor esta arriba sin importar lo que haya dicho curl.
- **Si está arriba** → avisar que el servidor está conectado, seguir con el procedimiento, y **usar las herramientas MCP `godot-ai` para el resto de la sesión** en todo lo que aplique (editor en vivo, escenas, nodos, logs, tests, ejecución del proyecto) en vez de rutas alternativas como comandos headless por PowerShell/Bash, siempre que el MCP cubra esa operación.
- **Si el endpoint responde pero las herramientas MCP `godot-ai` de la sesión NO están disponibles** (aparecen como `CONNECT_TIMEOUT`, `failed to connect`, o cualquier llamada a una tool `mcp__godot-ai__*` falla) → **PAUSAR el arranque de inmediato**. No seguir leyendo la bóveda, no buscar rutas alternativas, no empezar la tarea. Decirle a Tutupa, textual:

  > Las tools del MCP godot-ai no responden en esta sesión. Por favor reiniciá Claude Code (o el servidor MCP) para poder usarlas.

  Y esperar. Esto aplica aunque `curl` haya devuelto `406` y el servidor esté realmente arriba: si las tools no se cargaron en esta sesión, el trabajo no puede hacerse como corresponde y arrancar igual solo desperdicia contexto.
- **Si NO está arriba** (curl sin código + `claude mcp list` no lo muestra Connected) → avisarle a Tutupa que abra el proyecto en Godot 4.7 y active el plugin **"Godot AI"** en `Proyecto > Ajustes del proyecto > Plugins`. No bloquear el arranque por esto: la lectura de la bóveda puede seguir igual, pero dejar el aviso claro arriba del resumen. Sin conexión, el resto de la sesión sigue con las rutas alternativas habituales (PowerShell/Bash) documentadas en `CLAUDE.md`.

## Procedimiento

Esta skill es la fuente única del orden de lectura al arrancar sesión — `CLAUDE.md` del repo Godot apunta acá en vez de repetirlo.

1. **Leer `README.md`** de la bóveda (`obsidian/README.md`) — es el nodo de entrada/navegación.
2. **Leer `METODOLOGIA.md`** (`C:\Users\Tutupa\Documents\Proyectos\Egoist\Godot\egoist-v-2\METODOLOGIA.md`) — define cuándo usar skills y cómo cerrar cambios.
3. **Leer `Arquitectura Godot.md`** (`obsidian/Arquitectura Godot.md`) — stack técnico, estructura de carpetas, patrones Unity→Godot, ciclo de vida E0-E4 de los sistemas.
4. Revisar si el usuario ya pidió un nodo o tema concreto en su mensaje (ej. "Combate", "Traversal", "Enemigos/Melee Living", "estado de H1"):
   - **Sí** → leer directamente ese nodo (y sus sub-notas si las tiene) dentro de `Gameplay/`, `Decisiones/`, `Tareas/` o `Arte/` según corresponda. No preguntar nada más.
   - **No** → **preguntar** con qué quiere que te familiarices antes de seguir (un sistema de Gameplay puntual, el estado de Tareas/H1, Decisiones Congeladas, Deuda Técnica, etc.). No asumir ni leer de más por tu cuenta.

## Qué NO hacer

- No leer de entrada todas las carpetas de `Gameplay/`, `Decisiones/` o `Tareas/` — el arranque es liviano (solo README + Arquitectura); el resto es siempre a demanda.
- No mezclar esta bóveda con la vieja de Unity (`Egoist\Boveda`).
- No modificar ninguna nota de la bóveda durante este flujo.
