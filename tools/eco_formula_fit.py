"""Ajusta la formula de pelea del ecosistema con los datos de eco_combat_probe.

Modelo (Lanchester cuadratico): poder de un bando = (suma de vida efectiva) x (suma de fuerza).
  vida efectiva: vida real de su tipo y nivel (medida de los datos) * (1 + b * puntos de nacimiento)
  fuerza: s_tipo * g^(nivel - 1)
  loco: su poder * A_cuerpo * L^(nivel - 1)   (A = todo lo que da la locura, ajustado)
P(gana loco) = 1 / (1 + (Pc / Pl)^k)
Cubre las siete variantes (puras, hibridas y fusiones con intermedia) y bandos de distinto nivel.
Se ajusta por maxima verosimilitud y se comparan modelos por AIC. El acierto que vale es el de las
peleas que el ajuste no vio: validacion cruzada y una fase entera afuera, contra una regla simple.

Uso (fuera de Godot):
python tools/eco_formula_fit.py tools/eco_formula_data_fase_1.json tools/eco_formula_data_fase_2.json tools/eco_formula_data_fase_3.json
Los datos salen del campo `data` del reporte de tools/eco_combat_probe.gd. Ver la boveda:
Gameplay/IA/Pruebas de Pelea del Ecosistema > La formula.
"""
import collections, json, random, sys
import numpy as np
from scipy.optimize import minimize

TYPES = ["veloz", "veloz+fuerte", "veloz+intermedia", "intermedia", "fuerte", "fuerte+veloz", "fuerte+intermedia"]
BODY = [0, 0, 0, 1, 2, 2, 2]  # cuerpo de cada variante: veloz, intermedia, fuerte
BODY_NAMES = ["veloz", "intermedia", "fuerte"]
MAX_GROUP = 5
# Vida que entro en vigor despues de las peleas: solo para predecir su efecto.
NEW_HP = {("fuerte", 2): 185.0, ("fuerte", 3): 225.0}


def load(paths):
    rows = []
    for i, p in enumerate(paths):
        for r in json.load(open(p, encoding="utf-8")).get("data", []):
            r["file"] = i
            rows.append(r)
    return rows


def measure_hp(rows):
    """Vida real por tipo y nivel: la de la sola. Si murio, la fila trae 0."""
    seen = collections.defaultdict(collections.Counter)
    for r in rows:
        if r.get("loco_max", 0) > 0:
            seen[(r["loco"], r["level"])][r["loco_max"]] += 1
    return {key: c.most_common(1)[0][0] for key, c in seen.items()}


class Data:
    """Las peleas en arreglos, para que el ajuste no recorra filas."""

    def __init__(self, rows, hp):
        n = len(rows)
        self.win = np.array([r["outcome"] == "loco" for r in rows])
        self.loco = np.array([TYPES.index(r["loco"]) for r in rows])
        self.lvl = np.array([r["level"] for r in rows], dtype=float)
        self.clvl = np.array([r["cuerdo_level"] for r in rows], dtype=float)
        self.hp = np.array([hp[(r["loco"], r["level"])] for r in rows], dtype=float)
        self.arm = np.array([(r.get("armor") or {}).get("loco", 0.0) for r in rows], dtype=float)
        self.ct = np.zeros((n, MAX_GROUP), dtype=int)
        self.cm = np.zeros((n, MAX_GROUP))
        self.chp = np.zeros((n, MAX_GROUP))
        self.carm = np.zeros((n, MAX_GROUP))
        for i, r in enumerate(rows):
            armor = (r.get("armor") or {}).get("cuerdos") or []
            for j, c in enumerate(r["cuerdos"]):
                self.ct[i, j] = TYPES.index(c)
                self.cm[i, j] = 1.0
                self.chp[i, j] = hp[(c, r["cuerdo_level"])]
                self.carm[i, j] = armor[j] if len(armor) == len(r["cuerdos"]) else 0.0

    def subset(self, mask):
        d = object.__new__(Data)
        for key, value in self.__dict__.items():
            d.__dict__[key] = value[mask]
        return d


class Model:
    """fuerza7: una fuerza por variante (si no, por cuerpo). locura7: una locura por variante."""

    def __init__(self, name, fuerza7, locura7):
        self.name, self.fuerza7, self.locura7 = name, fuerza7, locura7
        self.ns = 6 if fuerza7 else 2
        self.na = 7 if locura7 else 3
        self.size = self.ns + self.na + 4  # + g, L, k, b

    def start(self):
        x = np.zeros(self.size)
        x[self.ns:self.ns + self.na] = 1.2
        x[-2] = 1.2
        x[-1] = -3.0
        return x

    def unpack(self, x):
        raw = x[:self.ns]
        if self.fuerza7:
            s = np.exp(np.concatenate([[0.0], raw]))
        else:
            s = np.exp(np.concatenate([[0.0], raw]))[BODY]
        a = np.exp(x[self.ns:self.ns + self.na])
        if not self.locura7:
            a = a[BODY]
        g, big_l, k, b = np.exp(x[-4:])
        return s, a, g, big_l, k, b

    def prob(self, x, d):
        s, a, g, big_l, k, b = self.unpack(x)
        hl = d.hp * (1 + b * d.arm)
        pl = hl * s[d.loco] * g ** (d.lvl - 1) * a[d.loco] * big_l ** (d.lvl - 1)
        hc = (d.chp * (1 + b * d.carm) * d.cm).sum(axis=1)
        sc = (s[d.ct] * d.cm).sum(axis=1) * g ** (d.clvl - 1)
        z = np.clip(k * (np.log(hc * sc) - np.log(pl)), -30, 30)
        return 1 / (1 + np.exp(z))

    def nll(self, x, d):
        p = np.clip(self.prob(x, d), 1e-6, 1 - 1e-6)
        return -(np.log(p[d.win]).sum() + np.log(1 - p[~d.win]).sum())

    def fit(self, d):
        best = None
        for jitter in (0, 1):
            x0 = self.start() + jitter * np.random.default_rng(jitter).normal(0, 0.2, self.size)
            res = minimize(self.nll, x0, args=(d,), method="L-BFGS-B", bounds=[(-5, 5)] * self.size)
            if best is None or res.fun < best.fun:
                best = res
        return best


def cell_key(r):
    return (r["loco"], r["level"], r["cuerdo_level"], len(r["cuerdos"]))


def rule_hits(train_rows, test_rows):
    """Gana lo que mas gano en esa casilla; sin casilla, gana el grupo."""
    votes = collections.defaultdict(int)
    for r in train_rows:
        votes[cell_key(r)] += 1 if r["outcome"] == "loco" else -1
    return sum((votes[cell_key(r)] > 0) == (r["outcome"] == "loco") for r in test_rows)


def hits(model, x, d):
    return int(((model.prob(x, d) >= 0.5) == d.win).sum())


def cross_validate(model, d, rows, folds=5):
    order = list(range(len(rows)))
    random.Random(7).shuffle(order)
    total = rule = 0
    for f in range(folds):
        test = np.zeros(len(rows), dtype=bool)
        test[order[f::folds]] = True
        x = model.fit(d.subset(~test)).x
        total += hits(model, x, d.subset(test))
        rule += rule_hits([r for r, t in zip(rows, test) if not t], [r for r, t in zip(rows, test) if t])
    return total, rule


def main():
    rows_all = load(sys.argv[1:])
    hp = measure_hp(rows_all)
    rows = [r for r in rows_all if r["outcome"] in ("loco", "cuerdos")]
    d = Data(rows, hp)
    print("peleas con ganador:", len(rows))
    print("vida medida:", {"%s N%d" % k: v for k, v in sorted(hp.items())})
    models = [Model("por cuerpo", False, False), Model("fuerza por variante", True, False), Model("fuerza y locura por variante", True, True)]
    fits = []
    print("\nmodelo | parametros | AIC | validacion cruzada | regla simple")
    for m in models:
        res = m.fit(d)
        cv, rule = cross_validate(m, d, rows)
        fits.append((2 * res.fun + 2 * m.size, cv, m, res.x))
        print("%s | %d | %.1f | %d/%d (%.1f%%) | %d (%.1f%%)" % (m.name, m.size, 2 * res.fun + 2 * m.size, cv, len(rows), 100 * cv / len(rows), rule, 100 * rule / len(rows)))
    # A menos de 2 puntos de AIC no hay diferencia: gana el de menos parametros.
    best_aic = min(f[0] for f in fits)
    aic, cv, model, x = min((f for f in fits if f[0] - best_aic < 2), key=lambda f: f[2].size)
    print("\nelegido:", model.name)
    s, a, g, big_l, k, b = model.unpack(x)
    print("fuerza:", {t: round(float(v), 2) for t, v in zip(TYPES, s)})
    print("locura:", {t: round(float(v), 2) for t, v in zip(TYPES, a)})
    print("g %.3f  L %.3f  k %.2f  b %.3f" % (g, big_l, k, b))

    print("\nuna fase afuera (ajusta con el resto, predice esa):")
    files = np.array([r["file"] for r in rows])
    for f in sorted(set(files)):
        test = files == f
        xx = model.fit(d.subset(~test)).x
        rr = rule_hits([r for r, t in zip(rows, test) if not t], [r for r, t in zip(rows, test) if t])
        print("  archivo %d: formula %d/%d (%.0f%%), regla simple %d" % (f + 1, hits(model, xx, d.subset(test)), test.sum(), 100 * hits(model, xx, d.subset(test)) / test.sum(), rr))

    print("\nremuestreo (200): intervalo 90 %")
    rng = np.random.default_rng(3)
    samples = []
    for _ in range(200):
        idx = rng.integers(0, len(rows), len(rows))
        res = minimize(model.nll, x, args=(d.subset(idx),), method="L-BFGS-B", bounds=[(-5, 5)] * model.size)
        samples.append(res.x)
    samples = np.array(samples)
    un = [model.unpack(v) for v in samples]
    for name, i in (("g", 2), ("L", 3), ("k", 4), ("b", 5)):
        v = [u[i] for u in un]
        print("  %s: %.3f a %.3f" % (name, np.percentile(v, 5), np.percentile(v, 95)))
    for i, t in enumerate(TYPES):
        print("  fuerza %s: %.2f a %.2f | locura: %.2f a %.2f" % (t, np.percentile([u[0][i] for u in un], 5), np.percentile([u[0][i] for u in un], 95), np.percentile([u[1][i] for u in un], 5), np.percentile([u[1][i] for u in un], 95)))

    print("\ncalibracion por formato y nivel (predicho / observado):")
    p = model.prob(x, d)
    groups = collections.defaultdict(list)
    for i, r in enumerate(rows):
        groups[(r["level"], r["cuerdo_level"], len(r["cuerdos"]))].append(i)
    err = []
    for key in sorted(groups):
        idx = groups[key]
        pred, obs = p[idx].mean(), d.win[idx].mean()
        err.append(abs(pred - obs))
        print("  N%d vs N%d 1v%d: %3.0f%% / %3.0f%% (n=%d)" % (key[0], key[1], key[2], 100 * pred, 100 * obs, len(idx)))
    cells = collections.defaultdict(list)
    for i, r in enumerate(rows):
        cells[(r["loco"], r["level"], r["cuerdo_level"])].append(i)
    print("\ncalibracion por capsula (predicho / observado):")
    cerr = []
    for key in sorted(cells):
        idx = cells[key]
        pred, obs = p[idx].mean(), d.win[idx].mean()
        cerr.append(abs(pred - obs))
        print("  %s N%d vs N%d: %3.0f%% / %3.0f%% (n=%d)" % (key[0], key[1], key[2], 100 * pred, 100 * obs, len(idx)))
    print("error medio: %.1f puntos por formato, %.1f por capsula" % (100 * sum(err) / len(err), 100 * sum(cerr) / len(cerr)))
    print("sobre las peleas del ajuste (no es validacion): %d/%d" % (hits(model, x, d), len(rows)))

    # Efecto previsto de la vida nueva: mismas peleas, otra vida.
    hp2 = dict(hp)
    hp2.update(NEW_HP)
    p2 = model.prob(x, Data(rows, hp2))
    print("\nefecto previsto de la vida nueva (antes -> despues, modelo):")
    for t, lv in (("fuerte", 2), ("fuerte", 3)):
        idx = [i for i, r in enumerate(rows) if r["loco"] == t and r["level"] == lv and r["cuerdo_level"] == lv]
        print("  %s N%d sola, mismo nivel: %.0f%% -> %.0f%%" % (t, lv, 100 * p[idx].mean(), 100 * p2[idx].mean()))
        idx2 = [i for i, r in enumerate(rows) if r["loco"] == t and r["level"] == lv and r["cuerdo_level"] == lv and 2 <= len(r["cuerdos"]) <= 4]
        print("    contra 2 a 4: %.0f%% -> %.0f%%" % (100 * p[idx2].mean(), 100 * p2[idx2].mean()))
        idx3 = [i for i in idx2 if len(rows[i]["cuerdos"]) == 2]
        print("    1v2: %.0f%% -> %.0f%%" % (100 * p[idx3].mean(), 100 * p2[idx3].mean()))
    idx = [i for i, r in enumerate(rows) if r["loco"] != "fuerte" and "fuerte" in r["cuerdos"] and r["cuerdo_level"] >= 2]
    print("  otras contra grupos con fuerte N2/N3: %.0f%% -> %.0f%%" % (100 * p[idx].mean(), 100 * p2[idx].mean()))


if __name__ == "__main__":
    main()
