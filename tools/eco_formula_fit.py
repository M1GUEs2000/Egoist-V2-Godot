"""Ajusta la formula de pelea del ecosistema con los datos de eco_combat_probe.

Modelo (Lanchester cuadratico): poder de un bando = (suma de vida efectiva) x (suma de fuerza).
  loco: vida * L^(nivel-1) * A   (A = armadura de locura, ajustada)   fuerza = s_tipo
  cuerdos: suma vida * L^(nivel-1)  y  suma s_tipo
P(gana loco) = 1 / (1 + (Pc / Pl)^k)
Se ajustan s_intermedia, s_fuerte (s_veloz = 1), A y k por maxima verosimilitud. El modelo
"completo" separa A por tipo de loco y suma un factor por nivel; se queda con el de menor AIC.

Uso (fuera de Godot): python tools/eco_formula_fit.py tools/eco_formula_data.json
Los datos salen del campo `data` del reporte de tools/eco_combat_probe.gd. Ver la boveda:
Gameplay/IA/Pruebas de Pelea del Ecosistema > La formula.
"""
import json, sys, math, itertools, collections
import numpy as np
from scipy.optimize import minimize

HP = {"veloz": 75.0, "intermedia": 100.0, "fuerte": 130.0}
L = 1.2
TYPES = ["veloz", "intermedia", "fuerte"]

def load(paths):
    rows = []
    for p in paths:
        d = json.load(open(p, encoding="utf-8"))
        rows += [r for r in d.get("data", []) if r["outcome"] != "timeout"]
    return rows

MODEL = "simple"

def powers(r, s, A):
    g = L ** (r["level"] - 1)
    a = A[r["loco"]] * A["lvl"] ** (r["level"] - 1) if isinstance(A, dict) else A
    pl = HP[r["loco"]] * g * a * s[r["loco"]]
    hc = sum(HP[c] * g for c in r["cuerdos"])
    sc = sum(s[c] for c in r["cuerdos"])
    return pl, hc * sc

def prob(r, s, A, k):
    pl, pc = powers(r, s, A)
    return 1.0 / (1.0 + (pc / pl) ** k)

def unpack(x):
    s = {"veloz": 1.0, "intermedia": math.exp(x[0]), "fuerte": math.exp(x[1])}
    if MODEL == "simple":
        return s, math.exp(x[2]), math.exp(x[3])
    A = {"veloz": math.exp(x[2]), "intermedia": math.exp(x[4]), "fuerte": math.exp(x[5]), "lvl": math.exp(x[6])}
    return s, A, math.exp(x[3])

def nll(x, rows):
    s, A, k = unpack(x)
    t = 0.0
    for r in rows:
        p = min(max(prob(r, s, A, k), 1e-6), 1 - 1e-6)
        t -= math.log(p) if r["outcome"] == "loco" else math.log(1 - p)
    return t

def main():
    rows = load(sys.argv[1:])
    raw = json.load(open(sys.argv[1], encoding="utf-8"))
    timeouts = sum(1 for r in raw.get("data", []) if r["outcome"] == "timeout")
    print("peleas con resultado:", len(rows), " timeouts:", timeouts)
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
    res = minimize(nll, np.zeros(4), args=(rows,), method="Nelder-Mead", options={"maxiter": 8000, "xatol": 1e-6, "fatol": 1e-7})
    s, A, k = unpack(res.x)
    print("\nsimple: s_int %.2f s_fue %.2f  A %.2f  k %.2f  nll %.1f (AIC %.1f)" % (s["intermedia"], s["fuerte"], A, k, res.fun, 2 * res.fun + 8))
    MODEL = "full"
    x0 = np.concatenate([res.x, [res.x[2], res.x[2], 0.0]])
    res2 = minimize(nll, x0, args=(rows,), method="Nelder-Mead", options={"maxiter": 40000, "maxfev": 40000, "xatol": 1e-6, "fatol": 1e-7})
    s2, A2, k2 = unpack(res2.x)
    print("completo: s_int %.2f s_fue %.2f  A veloz %.2f int %.2f fue %.2f  x%.2f por nivel  k %.2f  nll %.1f (AIC %.1f)" % (s2["intermedia"], s2["fuerte"], A2["veloz"], A2["intermedia"], A2["fuerte"], A2["lvl"], k2, res2.fun, 2 * res2.fun + 14))
    if 2 * res2.fun + 14 < 2 * res.fun + 8:
        s, A, k = s2, A2, k2
        print("-> uso el completo")
    else:
        MODEL = "simple"
        print("-> uso el simple")
    # Calibracion: prediccion media vs observado por celda
    print("\ncalibracion (predicho vs observado):")
    err = []
    for key in sorted(cell):
        rs = [r for r in rows if (r["level"], r["loco"], len(r["cuerdos"])) == key]
        pred = sum(prob(r, s, A, k) for r in rs) / len(rs)
        obs = cell[key][0] / cell[key][1]
        err.append(abs(pred - obs))
        print("  N%d %-10s %dv1: predice %3.0f%%  observado %3.0f%%  (n=%d)" % (key[0], key[1], key[2], 100 * pred, 100 * obs, len(rs)))
    # Acierto en peleas individuales
    hits = sum((prob(r, s, A, k) >= 0.5) == (r["outcome"] == "loco") for r in rows)
    print("\nacierta el ganador en %d/%d (%.0f%%); error medio por celda %.0f puntos" % (hits, len(rows), 100 * hits / len(rows), 100 * sum(err) / len(err)))
    # Duracion
    by_n = collections.defaultdict(list)
    for r in rows:
        by_n[(r["loco"], len(r["cuerdos"]))].append(r["time"])
    print("\nduracion media (s):")
    for key in sorted(by_n):
        v = by_n[key]
        print("  %-10s %dv1: %.0f s" % (key[0], key[1], sum(v) / len(v)))
    json.dump({"s": s, "A": A, "k": k, "L": L, "HP": HP}, open(sys.argv[1] + ".fit.json", "w"), indent=1)

main()
