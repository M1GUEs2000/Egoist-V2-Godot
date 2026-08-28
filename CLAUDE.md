# Egoist V2 - Entrada para Claude Code

Este archivo es solo una brujula para no perderse al abrir el repo. No es la fuente de verdad del diseno, arquitectura, backlog ni gameplay.

La fuente de verdad operativa esta en la boveda V2:

`C:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/obsidian/`

## 1. Entrar por la boveda

Antes de disenar, modificar o borrar algo, correr el protocolo de arranque de sesion: skill `/arranque` (`C:/Users/Tutupa/.claude/skills/arranque/SKILL.md`). Esa skill entra a la boveda, lee `README.md` y `METODOLOGIA.md` y `Arquitectura Godot.md`, verifica el servidor MCP godot-ai y baja al nodo especifico que toque. Es la fuente unica del orden de lectura — no repetirlo aca.

No duplicar en este archivo lo que ya vive en la boveda. Si cambia una decision de diseno o arquitectura, actualizar la nota correcta en `obsidian/`.

## 2. Proyecto activo

- Proyecto Godot: `C:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/`
- Archivo de proyecto: `C:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/project.godot`
- Boveda V2: `C:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/obsidian/`


Si la boveda vieja o Unity contradicen la boveda V2, manda la boveda V2.

## 3. Godot

- Version: Godot 4.7 stable
- Ejecutable local: `C:/Users/Tutupa/Downloads/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64_console.exe`
- **El juego se corre siempre entero, sin escena en particular**: la main scene que declara
  `project.godot`. Nada de lanzar una escena suelta para probar. Con el MCP es
  `project_run(mode="main")` — nunca `mode="custom"` con un `.tscn` a mano.

## 4. Skills instaladas

Usar estas skills cuando aplique:

- Godot gameplay/GDScript: `C:/Users/Tutupa/.agents/skills/godot-gdscript-patterns/SKILL.md`
- Godot UI/HUD/menus: `C:/Users/Tutupa/.agents/skills/godot-ui/SKILL.md`
- Obsidian Markdown: `C:/Users/Tutupa/.codex/skills/obsidian-markdown/SKILL.md`
- Obsidian Bases: `C:/Users/Tutupa/.codex/skills/obsidian-bases/SKILL.md`

`METODOLOGIA.md` define cuando usar skills y como cerrar cambios. Seguirla antes de tocar codigo.

## 5. Verificacion del trabajo realizado


Usar el MCP de Godot si no esta activo decirle al usuario que pruebe el o que lo encienda

El feel lo aprueba Tutupa jugando; headless solo verifica que no este roto.

## 6. Commits

- Todo valor de tuning tocado al cerrar una tarea (`.tres`, `project.godot`, escenas) va en el commit junto con el cambio de codigo que lo motiva — nunca se deja tuning sin commitear.
