---
title: Mascaras y Cordura
tags:
  - egoist
  - enemigo
  - lore
status: active
hito: H2
---

# Mascaras y Cordura

Los enemigos son portadores de mascaras rotas. La mascara define su relacion con el mundo y con la agresividad.

## Estados de cordura

| Estado | Lectura | Comportamiento esperado |
|---|---|---|
| Sane | Mascara completa o casi completa. | Pasivo o reactivo; no ataca si no se le provoca. |
| Not so sane | Mascara deteriorada. | Busca, reacciona, puede perseguir. |
| Insane | Mascara muy rota. | Ataca a todo, incluido otros enemigos. |

## Relacion con IA

- Sane suele mapear a `PASSIVE` o `REACTIVE`.
- Not so sane suele mapear a `REACTIVE` o `AGGRESSIVE`.
- Insane suele mapear a `ULTRA_AGGRESSIVE`.

## Cordura por muerte (implementado, E2)

La cordura dinamica ya existe en el ecosistema de niveles: solo en niveles 1-3, baja con cada muerte del individuo y de ahi sale su hostilidad; del 4 para arriba estan locos. Ver [[Ecosistema Vivo#Ecosistema de niveles (implementado, E2)]]. *(2026-10-23)*

## Futuro

En H2 puede convertirse en sistema dinamico de locura/mascaras:

- Nivel 1: pasivo.
- Nivel 2: reactivo si te acercas.
- Nivel 3: te busca activamente.
- Nivel 4: ataca todo.

## Relacionado

- [[Historia]]
- [[Hostilidad]]
- [[Ecosistema Vivo]]

