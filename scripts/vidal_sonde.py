"""Sonde de la base VIDAL avant le moteur d'interactions (lecture seule, comptes et courts extraits).

    python3 scripts/vidal_sonde.py vidal_db/vidalmobile.db > vidal_sonde.txt
"""
import sqlite3
import sys
from collections import Counter

c = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)
q = lambda s, *a: c.execute(s, a).fetchall()
court = lambda v, n=110: (str(v or "").replace("\r", " ").replace("\n", " "))[:n]

print("## gravités des interactions (nombre, puis un exemple : risque | conduite à tenir)")
for sev, n in q("SELECT severity, count(*) FROM interaction GROUP BY severity ORDER BY severity"):
    for risque, conduite in q("SELECT riskComment, precautionComment FROM interaction WHERE severity=? LIMIT 2", sev):
        print(f"{sev} ({n}) | {court(risque)} | {court(conduite)}")

print("\n## couples présents dans les deux sens ?")
print(q("SELECT count(*) FROM interaction a JOIN interaction b ON a.druginteractionclassId1=b.druginteractionclassId2 "
        "AND a.druginteractionclassId2=b.druginteractionclassId1 AND a.interactionId=b.interactionId")[0][0], "sur",
      q("SELECT count(*) FROM interaction")[0][0])

print("\n## voies des groupes de DC")
voies = Counter(next((p.strip() for p in n.split(";") if p.strip().startswith("voie")), "?")
                for (n,) in q("SELECT name FROM commonnamegroup"))
for k, n in voies.most_common(40):
    print(n, k)

print("\n## classes d'interaction qui citent une voie :", q("SELECT count(*) FROM druginteractionclass WHERE name LIKE '%voie%'")[0][0])
for (n,) in q("SELECT name FROM druginteractionclass WHERE name LIKE '%voie%' LIMIT 10"):
    print("  ", court(n))

print("\n## groupes de DC sans classe d'interaction :",
      q("SELECT count(*) FROM commonnamegroup g WHERE NOT EXISTS (SELECT 1 FROM commonnamegroup_druginteractionclass x "
        "WHERE x.commonnamegroupId=g.commonNameGroupId)")[0][0], "sur", q("SELECT count(*) FROM commonnamegroup")[0][0])

print("\n## cas tests : groupes de DC et leurs classes")
for mol in ("amoxicilline", "paracetamol", "salbutamol", "acide acetylsalicylique", "valproate de sodium",
            "warfarine", "clarithromycine", "simvastatine", "fluconazole", "betamethasone"):
    print(f"\n{mol}")
    for gid, name in q("SELECT g.commonNameGroupId, g.name FROM commonnamegroup g JOIN commonnamegroup_composition k "
                       "USING(commonNameGroupId) JOIN molecule m ON m.moleculeId=k.moleculeId "
                       "WHERE m.nameWithoutAccent=? LIMIT 4", mol):
        cl = q("SELECT d.name FROM commonnamegroup_druginteractionclass x JOIN druginteractionclass d "
               "ON d.druginteractionclassId=x.drugInteractionClassId WHERE x.commonnamegroupId=?", gid)
        print(f"  {gid} {court(name, 70)} -> {[court(r[0], 45) for r in cl]}")

print("\n## exemple complet : interactions warfarine × clarithromycine")
for sev, risque, conduite in q(
        "SELECT DISTINCT i.severity, i.riskComment, i.precautionComment FROM interaction i "
        "JOIN commonnamegroup_druginteractionclass a ON a.drugInteractionClassId=i.druginteractionclassId1 "
        "JOIN commonnamegroup_druginteractionclass b ON b.drugInteractionClassId=i.druginteractionclassId2 "
        "JOIN commonnamegroup_composition ka ON ka.commonNameGroupId=a.commonnamegroupId "
        "JOIN commonnamegroup_composition kb ON kb.commonNameGroupId=b.commonnamegroupId "
        "JOIN molecule ma ON ma.moleculeId=ka.moleculeId JOIN molecule mb ON mb.moleculeId=kb.moleculeId "
        "WHERE ma.nameWithoutAccent='warfarine' AND mb.nameWithoutAccent='clarithromycine' LIMIT 3"):
    print(sev, "|", court(risque, 200), "|", court(conduite, 200))
