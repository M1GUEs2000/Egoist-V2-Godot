---
title: VfxSlashBurst
tags:
  - egoist
  - gameplay
  - vfx
  - combate
status: active
system_status: E1
hito: H1
---

# VfxSlashBurst

Burst de particulas complementario al tajo del impacto de la [[Espada]]. Subnota de [[VFX]].

| Pieza | Archivo |
|---|---|
| Nodo | `visual/vfx_slash_burst.tscn` (`ParticleBurstVFX`) |
| Texture | `assets/assets_por_aprobar/VFX/brackeys_vfx_bundle/particles/alpha/slash_01_a.png` |

## Que es

Un burst radial corto que nace donde conecta el corte y complementa visualmente al tajo procedural
de `VfxSwordImpact`. Da **"pop" inicial** justo en el frame del impacto antes de que el tajo tenga
tiempo de abrirse — es la primera capa que se ve.

Internamente es una instancia de `ParticleBurstVFX` (mismo contrato que los demas reproductores:
`one_shot`, `play()`, `finished`). Usa texture alpha del bundle Brackeys (`slash_01_a.png`), una
particula en forma de hoja/corte aislado sobre fondo negro que se vuelve transparente por `blend_add`.

### Valores actuales

| Parametro | Valor | Donde |
|---|---|---|
| `amount` | 10 | Emisor del GPUParticles3D |
| `lifetime` | 0.25 s | Emisor del GPUParticles3D |
| `texture` | `slash_01_a.png` | Propiedad directa del `ParticleBurstVFX` |

No tiene hitbox propio ni sale por `VfxInjector`: nace como parte del flujo de impacto, instanciado
junto al tajo (`VfxSwordImpact`). El script `VfxSwordImpact.play()` es quien decide si se muestra o
no — hoy no hay campo en `WeaponTuning` para activarlo/desactivarlo; esta cableado directo en la escena.

## Como se integra con el impacto

El ciclo de frames del impacto melee es:

```
frame 0:     impact desconecta → spawn_impact(VfxSwordImpact)
             VfxSwordImpact.play() → inicia Tween progress 0→1
frame 0-2:   Tajo empieza a crecer (progress ~0.0–0.1)
             Flash alcanza su pico inmediato
particle:    Burst explota radial en el mismo punto
frames >2:   Tajo sigue abriendose + erosion crece, flash cae, burst termina (0.25s)
```

El burst **precede** al tajo en legibilidad porque las particulas nativas de Godot se renderizan
al instante sin esperar vertex shader, mientras que el tajo SDF necesita el primer quad completo
antes de leer como "corte". Son dos capas que comparten origen pero llegan al ojo en orden diferente.

## Pendiente

- **Decidir si sale siempre o solo en ciertos golpes.** Hoy no hay knob de tuning; integrarlo como
  campo opcional en `WeaponTuning.hit_vfx_scene` o independiente (`hit_burst_scene`).
- **Definir timing:** ¿sale en frame 0 (antes del tajo), o sincronizado con el pico del flash? Eso
  cambia completamente la sensacion de "pesadez" vs "rapidez" del golpe.
- **Aprobar jugando.** Los valores default (amount=10, lifetime=0.25) son de partida — pueden ser
  demasiado agresivos o demasiado timidos segun el gesto.

## Relacionado

- [[VFX]]
- [[Espada]]
- [[Combate]]
