"""Sonde 2 des effets indésirables : où sont les noms des appareils (sideeffect.apparatusId) ? Lecture seule.

    python3 scripts/vidal_sonde_appareils.py vidal_db/vidalmobile.db

Cherche, dans toutes les tables, une colonne entière qui contient les identifiants d'appareil avec une colonne de
texte à côté ; affiche aussi la table frequency complète et la répartition des effets par appareil.
"""
import sqlite3
import sys

c = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)
q = lambda s, *a: c.execute(s, a).fetchall()

print("## frequency (complète)")
for r in q("SELECT * FROM frequency ORDER BY frequencyid"):
    print("  ", r)

appareils = dict(q("SELECT apparatusId, count(*) FROM sideeffect GROUP BY apparatusId"))
print(f"\n## {len(appareils)} identifiants d'appareil distincts (id : nombre d'effets)")
print("  ", ", ".join(f"{k}:{n}" for k, n in sorted(appareils.items(), key=lambda x: (x[0] is None, x[0] or 0))))
ids = {k for k in appareils if k is not None}

print("\n## tables qui contiennent ces identifiants (≥ 80 %) avec une colonne de texte")
for (t,) in q("SELECT name FROM sqlite_master WHERE type='table' ORDER BY name"):
    if t in ("sideeffect", "android_metadata"):
        continue
    info = q(f'PRAGMA table_info("{t}")')
    textes = [r[1] for r in info if "CHAR" in (r[2] or "").upper() or "TEXT" in (r[2] or "").upper()]
    for r in info:
        col = r[1]
        try:
            trouves = {v for (v,) in q(f'SELECT DISTINCT "{col}" FROM "{t}" WHERE "{col}" IN ({",".join("?" * len(ids))})',
                                       *ids)}
        except sqlite3.Error:
            continue
        if ids and len(trouves) >= 0.8 * len(ids):
            print(f"\n-- {t}.{col} : {len(trouves)}/{len(ids)} ; colonnes : {', '.join(x[1] for x in info)}")
            cols = ", ".join(f'"{x}"' for x in [col] + textes[:3]) if textes else "*"
            for ligne in q(f'SELECT {cols} FROM "{t}" WHERE "{col}" IN ({",".join("?" * len(ids))}) '
                           f'ORDER BY "{col}" LIMIT 40', *ids):
                print("  ", " | ".join(str(v)[:70] for v in ligne))

print("\n## exemples d'effets pour les 5 appareils les plus fournis")
for k, n in sorted(appareils.items(), key=lambda x: -x[1])[:5]:
    print(f"  {k} ({n}) :", " ; ".join(x for (x,) in q("SELECT name FROM sideeffect WHERE apparatusId=? LIMIT 6", k)))
