"""Sonde des effets indésirables VIDAL (lecture seule : structure, comptes et courts extraits).

    python3 scripts/vidal_sonde_effets.py vidal_db/vidalmobile.db > vidal_sonde_effets.txt

Montre la table commonnamegroup_sideeffect, les tables qu'elle référence (mêmes noms de colonnes *Id) et toutes
les tables dont le nom évoque les effets, fréquences ou appareils, puis un exemple complet pour un groupe courant.
"""
import re
import sqlite3
import sys

c = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)
q = lambda s, *a: c.execute(s, a).fetchall()
court = lambda v, n=90: (str(v if v is not None else "∅").replace("\r", " ").replace("\n", " "))[:n]

tables = [n for (n,) in q("SELECT name FROM sqlite_master WHERE type='table' ORDER BY name")]
colonnes = {t: [r[1] for r in q(f'PRAGMA table_info("{t}")')] for t in tables}


def montrer(t, lignes=6):
    print(f"\n### {t} ({q(f'SELECT count(*) FROM \"{t}\"')[0][0]} lignes)")
    print("colonnes :", ", ".join(colonnes[t]))
    for r in q(f'SELECT * FROM "{t}" LIMIT {lignes}'):
        print("  ", " | ".join(court(v, 60) for v in r))
    for col in colonnes[t]:
        n = q(f'SELECT count(DISTINCT "{col}") FROM "{t}"')[0][0]
        if 1 < n <= 12:
            vals = q(f'SELECT "{col}", count(*) FROM "{t}" GROUP BY 1 ORDER BY 2 DESC')
            print(f"   valeurs de {col} :", "; ".join(f"{court(v, 40)} ({k})" for v, k in vals))


cible = next((t for t in tables if t.lower() == "commonnamegroup_sideeffect"), None)
print("## table cible :", cible)
if cible:
    montrer(cible, 10)

print("\n## tables liées par un identifiant commun")
ids = [col for col in colonnes.get(cible, []) if col.lower().endswith("id")]
vues = {cible}
for col in ids:
    for t in tables:
        if t not in vues and col.lower() in (x.lower() for x in colonnes[t]) and t.lower() != "commonnamegroup":
            vues.add(t)
            print(f"\n-- {col} → {t}")
            montrer(t)

print("\n## autres tables au nom évocateur")
for t in tables:
    if t not in vues and re.search(r"side|effect|effet|freq|appar|organ|soc\b|system|meddra|indesir", t, re.IGNORECASE):
        vues.add(t)
        montrer(t)

print("\n## toutes les tables (pour repérer un nom inattendu)")
print(", ".join(tables))

if cible:
    print("\n## exemple : un groupe de paracétamol par voie orale, toutes ses lignes")
    gid = q("SELECT commonNameGroupId FROM commonnamegroup WHERE name LIKE 'paracétamol%' AND name LIKE '%orale%' "
            "LIMIT 1") or q("SELECT commonNameGroupId FROM commonnamegroup LIMIT 1")
    gid = gid[0][0]
    print("groupe", gid, court(q("SELECT name FROM commonnamegroup WHERE commonNameGroupId=?", gid)[0][0], 120))
    col_g = next(x for x in colonnes[cible] if x.lower() == "commonnamegroupid")
    lignes = q(f'SELECT * FROM "{cible}" WHERE "{col_g}"=?', gid)
    print(len(lignes), "lignes ; 15 premières :")
    for r in lignes[:15]:
        print("  ", " | ".join(court(v, 60) for v in r))
    print("\n## répartition : lignes par groupe (min, médiane, max) et groupes sans effet")
    n = sorted(k for (k,) in q(f'SELECT count(*) FROM "{cible}" GROUP BY "{col_g}"'))
    if n:
        print(n[0], n[len(n) // 2], n[-1], "sur", len(n), "groupes ;",
              q(f'SELECT count(*) FROM commonnamegroup g WHERE NOT EXISTS (SELECT 1 FROM "{cible}" x '
                f'WHERE x."{col_g}"=g.commonNameGroupId)')[0][0], "groupes sans aucune ligne")
