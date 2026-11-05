"""Ajusta la formula de pelea del ecosistema con los datos de eco_combat_probe.

Modelo (Lanchester cuadratico): poder de un bando = (suma de vida efectiva) x (suma de fuerza).
  vida efectiva: vida real de su tipo y nivel (medida de los datos) * (1 + b * puntos de nacimiento)
  loco: vida efectiva * A   (A = todo lo que da la locura, ajustado)   fuerza = s_tipo
  cuerdos: suma vida efectiva  y  suma s_tipo
P(gana loco) = 1 / (1 + (Pc / Pl)^k)
Se ajustan s_intermedia, s_fuerte (s_veloz = 1), A, k y b por maxima verosimilitud. El modelo
"completo" separa A por tipo de loco y suma un factor por nivel; se queda con el de menor AIC.
El acierto que vale es el de validacion cruzada (peleas que el ajuste no vio), contra una regla simple.

Uso (fuera de Godot): python tools/eco_formula_fit.py tools/eco_formula_data.json
Los datos salen del campo `data` del reporte de tools/eco_combat_probe.gd. Ver la boveda:
Gameplay/IA/Pruebas de Pelea del Ecosistema > La formula.
"""
import json, sys, math, random, collections
import numpy as np
from scipy.optimize import minimize

HP = {}  # (tipo, nivel) -> vida maxima, medida de los datos
TYPES = ["veloz", "intermedia", "fuerte"]

def load(paths):
    rows = []
    for p in paths:
        d = json.load(open(p, encoding="utf-8"))
        rows += [r for r in d.get("data", []) if r["outcome"] in ("loco", "cuerdos")]
    return rows

def measure_hp(paths):
    """Vida real por tipo y nivel: la vida crece distinto por capsula, no se asume ningun factor."""
    seen = collections.defaultdict(list)
    for p in paths:
        for r in json.load(open(p, encoding="utf-8")).get("data", []):
            if r.get("loco_max", 0) > 0:
                seen[(r["loco"], r["level"])].append(r["loco_max"])
            if r["outcome"] == "fusion":
                continue
            for c in r["survivors"]:
                seen[(c["type"], r["level"])].append(c["max"])
    for key, values in seen.items():
        HP[key] = collections.Counter(values).most_common(1)[0][0]

def armor_of(r):
    """Puntos de nacimiento de cada uno, si la fila los trae (las corridas viejas no)."""
    a = r.get("armor") or {}
    cuerdos = a.get("cuerdos") or []
    if len(cuerdos) != len(r["cuerdos"]):
        cuerdos = [0.0] * len(r["cuerdos"])
    return float(a.get("loco", 0.0)), cuerdos

MODEL = "simple"

def powers(r, s, A, b):
    lvl = r["level"]
    a = A[r["loco"]] * A["lvl"] ** (lvl - 1) if isinstance(A, dict) else A
    armor_loco, armor_cuerdos = armor_of(r)
    pl = HP[(r["loco"], lvl)] * (1 + b * armor_loco) * a * s[r["loco"]]
    hc = sum(HP[(c, lvl)] * (1 + b * p) for c, p in zip(r["cuerdos"], armor_cuerdos))
    sc = sum(s[c] for c in r["cuerdos"])
    return pl, hc * sc

def prob(r, s, A, k, b):
    pl, pc = powers(r, s, A, b)
    return 1.0 / (1.0 + (pc / pl) ** k)

def unpack(x):
    s = {"veloz": 1.0, "intermedia": math.exp(x[0]), "fuerte": math.exp(x[1])}
    if MODEL == "simple":
        return s, math.exp(x[2]), math.exp(x[3]), math.exp(x[4])
    A = {"veloz": math.exp(x[2]), "intermedia": math.exp(x[5]), "fuerte": math.exp(x[6]), "lvl": math.exp(x[7])}
    return s, A, math.exp(x[3]), math.exp(x[4])

def nll(x, rows):
    s, A, k, b = unpack(x)
    t = 0.0
    for r in rows:
        p = min(max(prob(r, s, A, k, b), 1e-6), 1 - 1e-6)
        t -= math.log(p) if r["outcome"] == "loco" else math.log(1 - p)
    return t

def fit(rows, x0):
    return minimize(nll, x0, args=(rows,), method="Nelder-Mead",
            options={"maxiter": 40000, "maxfev": 40000, "xatol": 1e-5, "fatol": 1e-6})

def simple_rule(train):
    """Regla de comparacion: gana lo que mas gano en esa casilla (tipo de loco y cantidad de cuerdos)."""
    votes = collections.defaultdict(int)
    for r in train:
        votes[(r["loco"], len(r["cuerdos"]))] += 1 if r["outcome"] == "loco" else -1
    return lambda r: votes[(r["loco"], len(r["cuerdos"]))] > 0

def cross_validate(rows, x0, folds=5):
    """Acierto sobre peleas que no entraron al ajuste: formula contra regla simple."""
    order = list(range(len(rows)))
    random.Random(7).shuffle(order)
    formula = rule = 0
    for f in range(folds):
        test = [rows[i] for i in order[f::folds]]
        train = [rows[i] for i in order if i not in set(order[f::folds])]
        s, A, k, b = unpack(fit(train, x0).x)
        guess = simple_rule(train)
        formula += sum((prob(r, s, A, k, b) >= 0.5) == (r["outcome"] == "loco") for r in test)
        rule += sum(guess(r) == (r["outcome"] == "loco") for r in test)
    return formula, rule

def main():
    measure_hp(sys.argv[1:])
    rows = load(sys.argv[1:])
    count = collections.Counter(r["outcome"] for p in sys.argv[1:]
            for r in json.load(open(p, encoding="utf-8")).get("data", []))
    print("peleas con resultado:", len(rows), " timeouts:", count["timeout"], " fusiones:", count["fusion"])
    print("vida medida:", {"%s N%d" % key: value for key, value in sorted(HP.items())})
    # Tabla observada
    cell = collections.defaultdict(lambda: [0, 0])
    for r in rows:
        c = cell[(r["level"], r["loco"], len(r["cuerdos"]))]
        c[1] += 1
        c[0] += r["outcome"] == "loco"
    print("\nobservado (nivel, loco, cuerdos): gana loco / peleas")
    for key in sorted(cell):
        w, n = cell[key]
        print("  N%d %-10s %dv1: %2d/%2d = %3.0f%%" % (key[0], key[1], key[2], w, n, 100 * w / n))
    global MODEL
    res = fit(rows, np.array([0.0, 0.0, 0.0, 0.0, -2.0]))
    s, A, k, b = unpack(res.x)
    print("\nsimple: s_int %.2f s_fue %.2f  A %.2f  k %.2f  b %.3f  nll %.1f (AIC %.1f)" % (s["intermedia"], s["fuerte"], A, k, b, res.fun, 2 * res.fun + 10))
    MODEL = "full"
    x0 = np.concatenate([res.x, [res.x[2], res.x[2], 0.0]])
    res2 = fit(rows, x0)
    s2, A2, k2, b2 = unpack(res2.x)
    print("completo: s_int %.2f s_fue %.2f  A veloz %.2f int %.2f fue %.2f  x%.2f por nivel  k %.2f  b %.3f  nll %.1f (AIC %.1f)" % (s2["intermedia"], s2["fuerte"], A2["veloz"], A2["intermedia"], A2["fuerte"], A2["lvl"], k2, b2, res2.fun, 2 * res2.fun + 16))
    if 2 * res2.fun + 16 < 2 * res.fun + 10:
        s, A, k, b = s2, A2, k2, b2
        best = res2.x
        print("-> uso el completo")
    else:
        MODEL = "simple"
        best = res.x
        print("-> uso el simple")
    # Calibracion: prediccion media vs observado por celda
    print("\ncalibracion (predicho vs observado):")
    err = []
    for key in sorted(cell):
        rs = [r for r in rows if (r["level"], r["loco"], len(r["cuerdos"])) == key]
        pred = sum(prob(r, s, A, k, b) for r in rs) / len(rs)
        obs = cell[key][0] / cell[key][1]
        err.append(abs(pred - obs))
        print("  N%d %-10s %dv1: predice %3.0f%%  observado %3.0f%%  (n=%d)" % (key[0], key[1], key[2], 100 * pred, 100 * obs, len(rs)))
    # Acierto en peleas individuales
    hits = sum((prob(r, s, A, k, b) >= 0.5) == (r["outcome"] == "loco") for r in rows)
    print("\nsobre las peleas del ajuste (no es validacion): %d/%d (%.0f%%); error medio por celda %.0f puntos" % (hits, len(rows), 100 * hits / len(rows), 100 * sum(err) / len(err)))
    formula, rule = cross_validate(rows, best)
    print("validacion cruzada, peleas no vistas: formula %d/%d (%.0f%%), regla simple %d/%d (%.0f%%)" % (formula, len(rows), 100 * formula / len(rows), rule, len(rows), 100 * rule / len(rows)))
    # Duracion
    by_n = collections.defaultdict(list)
    for r in rows:
        by_n[(r["loco"], len(r["cuerdos"]))].append(r["time"])
    print("\nduracion media (s):")
    for key in sorted(by_n):
        v = by_n[key]
        print("  %-10s %dv1: %.0f s" % (key[0], key[1], sum(v) / len(v)))
    hp = {"%s N%d" % key: value for key, value in HP.items()}
    json.dump({"s": s, "A": A, "k": k, "b": b, "HP": hp}, open(sys.argv[1] + ".fit.json", "w"), indent=1)

if __name__ == "__main__":
    main()
