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

Cada reto se mide como un triangulo rectangulo: cateto horizontal, cateto vertical e hipotenusa. Todos los valores estan redondeados a metros.

| Referencia | Cateto horizontal | Cateto vertical | Hipotenusa |
|---|---:|---:|---:|
| Recorrido recto hasta que el wall slide empieza a caer | 22 m | 10 m | 24 m |
| Recorrido completo de muro, desde el enganche hasta caer recto | 32 m | 12 m | 34 m |
| Salto maximo desde un muro | 14 m | 8 m | 16 m |
| Salto maximo de muro a muro para reenganchar a la misma altura | 10 m | 4 m | 11 m |
| Recorrido sobre el muro para alcanzar la cuspide del wall slide | 8 m | 6 m | 10 m |
| Alcance del wall jump para llegar a la cuspide de su salto | 8 m | 8 m | 11 m |

### Progresion vertical de una cadena

El salto inicial alcanza 4 m. Cada wall slide llega a su cuspide de 6 m tras 10 m de recorrido; el wall jump desde esa cuspide alcanza entre 8 m y 9 m. El desnivel total de un muro al siguiente es solo de 2–3 m: no se vuelve a sumar la altura ganada durante el wall slide. Los muros se colocan escalonados hacia arriba, alternando desniveles de 2 m y 3 m.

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

## Relacionado

- [[Traversal]]
- [[Movimiento Base]]
- [[Dash y Airdash]]
- [[Wall Slide y Wall Jump]]
