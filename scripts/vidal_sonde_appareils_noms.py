"""Sonde 3 : nom probable de chaque appareil VIDAL (sideeffect.apparatusId), déduit des données. Lecture seule.

    python3 scripts/vidal_sonde_appareils_noms.py vidal_db/vidalmobile.db

Les effets de `sideeffect` et ceux de `fs_sideeffects` portent les mêmes noms ; `fs_substances_sideeffects` range
ces derniers par système (`fs_sideeffects_system`). Pour chaque appareil : les systèmes de ses effets (votes),
puis 8 exemples d'effets. Le résultat est une proposition, à valider par le pharmacien avant publication.
"""
import sqlite3
import sys
import unicodedata
from collections import Counter

c = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)
q = lambda s, *a: c.execute(s, a).fetchall()


def cle(s):
    s = unicodedata.normalize("NFD", (s or "").lower().replace("’", "'"))
    return " ".join("".join(ch for ch in s if unicodedata.category(ch) != "Mn").split())


systemes = dict(q("SELECT id_system, name_system FROM fs_sideeffects_system"))
print("## fs_sideeffects_system (complète)")
for k in sorted(systemes):
    print(f"   {k} : {systemes[k]}")

par_nom: dict[str, Counter] = {}
for nom, sys_id in q("SELECT e.name_sideeffect, s.id_system FROM fs_substances_sideeffects s "
                     "JOIN fs_sideeffects e ON e.id_sideeffect = s.id_sideeffect"):
    par_nom.setdefault(cle(nom), Counter())[sys_id] += 1

print("\n## appareils : systèmes des effets de même nom (votes) et exemples")
print("# proposition au format du fichier d'appareils (id: nom), à valider :")
for app_id, n in q("SELECT apparatusId, count(*) FROM sideeffect GROUP BY apparatusId ORDER BY apparatusId"):
    votes, relies = Counter(), 0
    noms = [x for (x,) in q("SELECT name FROM sideeffect WHERE apparatusId IS ? ORDER BY name", app_id)]
    for nom in noms:
        if cle(nom) in par_nom:
            relies += 1
            votes[par_nom[cle(nom)].most_common(1)[0][0]] += 1
    tete = votes.most_common(3)
    proposition = systemes.get(tete[0][0], "?") if tete else "?"
    print(f"\n{app_id}: {proposition}   # {n} effets, {relies} rapprochés ; votes : "
          + ", ".join(f"{systemes.get(k, k)} {v}" for k, v in tete))
    pas = max(1, len(noms) // 8)
    print("   exemples :", " ; ".join(noms[::pas][:8]))
