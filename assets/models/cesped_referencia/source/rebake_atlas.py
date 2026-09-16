"""Rehornea billboard/cesped_atlas.png densificando las filas de cesped.

Correr con:  python rebake_atlas.py            (desde esta carpeta)
             python rebake_atlas.py --dry-run  (solo mide, no escribe)

POR QUE EXISTE
El atlas horneado original deja cada mechon como una mata angosta en una celda
casi vacia: 8.1% / 8.2% / 3.1% de relleno (alpha >= 0.75) contra el 36% del
atlas del tutorial de referencia. Esa es la causa real de que el campo se lea
ralo: con 61.000 instancias llegamos a ~55-68% de cobertura de hoja por m2 de
suelo, cuando el tutorial satura al 143% con solo 10.000. Mas instancias no
arregla una carta que viene vacia.

QUE HACE
Toma las hojas que YA existen en el atlas y las reorganiza: reparte copias del
mechon a lo ancho de la celda, espejadas y con escala leve, apoyadas todas en
la misma linea de raiz. Bases superpuestas, puntas separadas. No modela nada
nuevo ni toca Blender.

DOS INVARIANTES QUE NO SE PUEDEN ROMPER
1. Extension VERTICAL por fila. Las tres variantes se dibujan en cartas del
   MISMO tamano (blade_size del nodo); la diferencia de altura entre tall,
   medium y short es cuanto de su celda ocupa la silueta. Estirar en vertical
   aplanaria esa diferencia, asi que las copias solo se escalan <= 1.0 y
   siempre apoyadas en la raiz original.
2. Canales. stylized_grass.gdshader usa el ALPHA para recortar la carta y el
   VERDE para recuperar el tono por brizna. El composite preserva ambos.

La fila 3 (flor) NO se toca: una flor es un elemento suelto; multiplicarla
dentro de su celda la convertiria en un ramo.
"""

import argparse
import random
from pathlib import Path

from PIL import Image

ATLAS = Path(__file__).resolve().parents[1] / "billboard" / "cesped_atlas.png"
ROWS = 4               # tall, medium, short, flor -- ATLAS_ROWS en el shader
FLOWER_ROW = 3         # FLOWER_ROW en el shader; se copia tal cual
ALPHA_HIT = 191        # 0.75 * 255, el corte con el que se mide el relleno

# Relleno objetivo por fila, medido sobre la CELDA entera. El tutorial llega a
# 36%, pero su silueta ocupa casi toda su celda; la nuestra vive en una huella
# angosta que no se puede ensanchar (ver densify), asi que el techo real es el
# area de esa huella por el relleno que se logre adentro. Apuntar a ~50% dentro
# de la huella deja estos numeros, que bastan para llegar a la cobertura del
# tutorial sin deformar el mechon.
TARGET_FILL = {0: 0.25, 1: 0.18, 2: 0.11}
# short arranca de 3.1% y ademas solo ocupa la banda baja de su celda, asi que
# necesita bastantes mas copias que las otras dos para llegar a su objetivo.
MAX_COPIES = 26
SCALE_RANGE = (0.80, 1.00)   # nunca > 1.0: la extension vertical no puede crecer
SEED = 20250913
# blade_size de la capa principal (IslandGrass/Grass), en metros. Solo se usa
# para REPORTAR el aspecto con el que se vera el mechon; no altera el horneado.
# Si se cambia blade_size en la escena, cambiar aca para que el reporte no mienta.
CARD_M = (0.9, 1.0)


def alpha_fill(img: Image.Image) -> float:
    """Fraccion del cuadro con alpha por encima del umbral de recorte."""
    alpha = img.getchannel("A")
    hits = sum(1 for v in alpha.getdata() if v >= ALPHA_HIT)
    return hits / (img.width * img.height)


def bbox_of(img: Image.Image) -> tuple[int, int, int, int]:
    """Caja de la silueta recortable, no la del alpha suave que la rodea."""
    mask = img.getchannel("A").point(lambda v: 255 if v >= ALPHA_HIT else 0)
    box = mask.getbbox()
    if box is None:
        raise ValueError("fila sin silueta visible")
    return box


def densify(cell: Image.Image, target: float, rng: random.Random) -> tuple[Image.Image, int, float]:
    """Densifica el mechon DENTRO de su huella original, sin ensancharlo.

    El ancho es intocable, y esa es la leccion cara de esta pasada: la celda del
    atlas mide 128x192 px (aspecto 0.667) pero la carta mide blade_size, hoy
    0.9x1.0 m (aspecto 0.9), asi que todo lo que se dibuja aca sale estirado
    1.35x en horizontal. Un primer intento repartio las copias a lo ancho de
    TODA la celda; con ese estiramiento encima, el mechon medio paso a
    renderizar 0.83 m de ancho por 0.57 m de alto -- mas ancho que alto, un
    arbusto achatado en vez de pasto.

    Por eso las copias se apilan dentro del mismo tramo horizontal que ocupaba
    la silueta original: la densidad sube por superposicion, no por ensanche.
    La huella renderizada queda igual a la que ya habia aprobado el ojo.
    """
    w, h = cell.size
    left, top, right, bottom = bbox_of(cell)
    tuft = cell.crop((left, top, right, bottom))
    tw, th = tuft.size

    best = None
    for copies in range(1, MAX_COPIES + 1):
        # Semilla fija por cantidad: el resultado es el mismo en cada corrida y
        # no depende de cuantos intentos previos consumieron el generador.
        r = random.Random(SEED + copies)
        out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        for i in range(copies):
            scale = r.uniform(*SCALE_RANGE)
            cw, chh = max(1, int(tw * scale)), max(1, int(th * scale))
            piece = tuft.resize((cw, chh), Image.LANCZOS)
            if r.random() < 0.5:
                piece = piece.transpose(Image.FLIP_LEFT_RIGHT)
            # El tramo permitido es el de la silueta original, nunca la celda
            # entera: `left` .. `right` y ni un pixel mas.
            span = max(0, tw - cw)
            slot = span * (i + 0.5) / copies if copies > 1 else span * 0.5
            x = left + int(max(0, min(span, slot + r.uniform(-span * 0.3, span * 0.3))))
            # Todas apoyadas en la misma raiz: la punta sube, la base no flota.
            y = bottom - chh
            out.alpha_composite(piece, (x, y))
        fill = alpha_fill(out)
        best = (out, copies, fill)
        if fill >= target:
            break
    return best


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true", help="mide y no escribe")
    args = ap.parse_args()

    src = Image.open(ATLAS).convert("RGBA")
    w, h = src.size
    ch = h // ROWS
    rng = random.Random(SEED)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    names = {0: "tall", 1: "medium", 2: "short", 3: "flor"}

    for row in range(ROWS):
        cell = src.crop((0, row * ch, w, (row + 1) * ch))
        before = alpha_fill(cell)
        if row == FLOWER_ROW:
            out.paste(cell, (0, row * ch))
            print(f"fila {row} ({names[row]:6}): {before*100:5.1f}% -> intacta (flor)")
            continue
        l0, t0, r0, b0 = bbox_of(cell)
        new_cell, copies, after = densify(cell, TARGET_FILL[row], rng)
        l1, t1, r1, b1 = bbox_of(new_cell)
        out.paste(new_cell, (0, row * ch))
        # Aspecto tal como se RENDERIZA: la celda no es cuadrada y la carta
        # tampoco, asi que el ancho en pixeles no dice nada por si solo.
        def aspect(lo: int, hi: int, ty: int, by: int) -> float:
            return ((hi - lo + 1) / w * CARD_M[0]) / max(1e-6, (by - ty + 1) / ch * CARD_M[1])
        warn = ""
        if (r1 - l1) > (r0 - l0):
            warn = "  OJO: SE ENSANCHO"
        elif t1 < t0:
            warn = "  OJO: crecio en alto"
        print(
            f"fila {row} ({names[row]:6}): {before*100:5.1f}% -> {after*100:5.1f}% con {copies:2} copias"
            f" | ancho {r0-l0+1}px -> {r1-l1+1}px"
            f" | aspecto render {aspect(l0,r0,t0,b0):.2f} -> {aspect(l1,r1,t1,b1):.2f}{warn}"
        )

    if args.dry_run:
        print("\n--dry-run: no se escribio nada")
        return
    out.save(ATLAS)
    print(f"\nescrito: {ATLAS}")


if __name__ == "__main__":
    main()
