---
title: Valores Traversal
tags:
  - egoist
  - gameplay
  - traversal
  - greybox
status: active
---

# Valores Traversal

> [!important] Fuente de verdad para niveles
> Estas distancias definen el greybox y el espaciado de retos de traversal. Un nivel no debe exigir una distancia mayor sin cambiar primero estos valores y revalidarlos jugando.

## Salto y dash

| Movimiento | Alcance horizontal | Altura maxima |
|---|---:|---:|
| Salto normal | 11 m | — |
| Doble salto | 22 m | — |
| Salto + dash | 18 m | — |
| Doble salto + dash | 30 m | — |
| Salto normal vertical | 0 m | 4 m |
| Doble salto vertical | 0 m | 8 m |
| Doble salto hacia adelante y arriba | 16 m | 8 m |
| Doble salto hacia adelante + dash | 22 m | 8 m |

## Wall slide y wall jump

> [!important] Unidad de medida
> Los valores de wall slide y wall jump se reformulan con una grid de casillas de **2 × 2 × 2 m**. Se cuentan por casillas: X / Z para distancia horizontal e Y para altura o desnivel.

| Recorrido    |     Frente |       Lado |          Vertical |
| ------------ | ---------: | ---------: | ----------------: |
| Recto normal | 2 casillas | 6 casillas |                 — |
| Hacia arriba |  1 casilla | 4 casillas | 2 casillas arriba |
| Abajo        | 4 casillas | 7 casillas |  3 casillas abajo |
| Abajisimo    |  Pendiente |  Pendiente |         Pendiente |

## Paredes para el greybox

La pared que acompana un reto mide la hipotenusa mas 5 m de margen: 3 m al inicio y 2 m al final. El margen forma parte de la pared y no del salto.

| Referencia | Hipotenusa del reto | Inicio | Final | Longitud minima de pared |
|---|---:|---:|---:|---:|
| Recorrido recto hasta que el wall slide empieza a caer | 24 m | 3 m | 2 m | 29 m |
| Recorrido completo de muro, desde el enganche hasta caer recto | 34 m | 3 m | 2 m | 39 m |
| Salto maximo desde un muro | 16 m | 3 m | 2 m | 21 m |
| Salto maximo de muro a muro para reenganchar a la misma altura | 11 m | 3 m | 2 m | 16 m |
| Recorrido sobre el muro para alcanzar la cuspide del wall slide | 10 m | 3 m | 2 m | 15 m |
| Alcance del wall jump para llegar a la cuspide de su salto | 11 m | 3 m | 2 m | 16 m |

### Patron de cadena: Pared 8x15

El patron validado usa paredes `Pared 8x15` rotadas 90 grados en Y. Cada pared contiene 3 m de entrada, 10 m de recorrido y 2 m de salida. La siguiente pared se coloca 16 m adelante sobre el eje longitudinal: 15 m de pared y 1 m libre entre sus extremos. La cadena alterna 9 m en Z y sube 3 m por pared.

## Uso en greybox

- Todo salto entre plataformas deja 1 m libre de salida y 1 m libre de aterrizaje. La distancia de salto se mide entre esos dos margenes; nunca se construye una llegada al borde exacto.
- Disenar saltos criticos con margen por debajo del alcance maximo; los maximos son limites de ejecucion, no distancias comodas.
- Para encadenar muros a la misma altura, separar sus puntos de reenganche como maximo 11 m.
- Un tramo de wall slide que requiera recorrer mas de 24 m antes de caer necesita una salida, apoyo o superficie adicional; la pared completa mide al menos 29 m con sus margenes.
- Las cadenas `Pared 8x15` usan el patron validado anterior; no se espacian por centros sin considerar sus 15 m de longitud.

## Cursos probados en lvl1-003

Estos cursos están encapsulados en nodos de escena y fueron probados en juego. Las medidas describen el reto efectivo; los nombres de las mallas no sustituyen las escalas ni las distancias globales.

### Curso Recto Wall Slide

Siete paredes de 8 m de alto y 24 m de recorrido mantienen la misma altura. Los saltos alternan entre los dos lados y avanzan 30 m redondeados de centro a centro en el plano horizontal. Termina en una plataforma.

- Valida el recorrido recto de wall slide de 24 m.
- Valida el alcance de doble salto con dash de 30 m a altura constante.

### Curso Abajo Wall Slide

Cinco paredes de 8 m de alto y 24 m de recorrido forman un zigzag descendente. Cada cambio de pared baja 6 m; los saltos entre extremos de pared miden hasta 18 m redondeados. Termina en una plataforma inferior.

- Valida el recorrido recto de wall slide de 24 m.
- El salto más exigente coincide con salto + dash de 18 m; los demás quedan por debajo.
- El desnivel es descendente, por lo que no exige superar la altura de un wall jump ascendente.

### Curso Abajsisimo

Tres módulos de descenso profundo conectan una pared principal de 34 m con una pared inferior de 14–16 m y terminan en plataforma. Los módulos bajan sucesivamente 17 m y 23 m mientras avanzan por el eje del curso.

- Las paredes principales validan el recorrido completo de wall slide de 34 m.
- Es una ruta de caída controlada: la altura se pierde, no se exige un salto vertical superior a los valores de subida.
- La pared inferior proporciona continuidad y salida dentro de cada módulo.

### Curso Cuspide Wall Slide

Diez paredes de 8 × 15 m, rotadas 90° en Y, forman una cadena ascendente. Cada pared empieza 16 m después de la anterior sobre el eje longitudinal, alterna 9 m en Z y gana 3 m de altura. La plataforma final queda después del décimo muro.

- Cada pared conserva 3 m de entrada, 10 m de recorrido y 2 m de salida.
- La subida entre muros coincide con la progresión validada de 2–3 m; este curso usa el extremo de 3 m.

### Cursos de sprint

Los cursos de sprint se miden por casillas de 2 × 2 × 2 m.

| Curso | Frente | Lado | Vertical |
|---|---:|---:|---:|
| `Curso Sprint Recto` | 4 casillas | 8 casillas | — |
| `Curso Sprint Arriba` | 1 casilla | 6 casillas | 3 casillas arriba |
| `Curso Sprint Abajo` | 3 casillas | 12 casillas | 4 casillas abajo |
| `Curso Sprint Abajisimo` | Pendiente | Pendiente | Pendiente |

## Relacionado

- [[Traversal]]
- [[Movimiento Base]]
- [[Dash y Airdash]]
- [[Wall Slide y Wall Jump]]
