"""Exporte les listes nécessaires à la liaison DCI algériennes ↔ VIDAL, en fichiers TSV (UTF-8, tabulations).

    python3 scripts/vidal_export.py vidal_db/vidalmobile.db [publication.sqlite] [dossier_sortie]

Sorties (défaut : nomenclature/vidal/export/) :
  vidal_commonnamegroup.tsv  id, nom, voie, composition (moleculeId:nom:quantité unité | …), classes d'interaction (ids)
  vidal_molecule.tsv         id, nom, id de la molécule de base, synonymes
  dz_dci.tsv                 code_dci, dci, dosage, forme, nombre de produits, statuts
Lecture seule ; aucun texte d'interaction n'est exporté.
"""
import csv
import sqlite3
import sys
from pathlib import Path

RACINE = Path(__file__).resolve().parent.parent


def ro(path):
    return sqlite3.connect(f"file:{path}?mode=ro", uri=True)


def ecrire(path, entete, lignes):
    with open(path, "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\n")
        w.writerow(entete)
        n = 0
        for l in lignes:
            w.writerow(["" if v is None else str(v).replace("\t", " ").replace("\r", " ").replace("\n", " ") for v in l])
            n += 1
    print(f"{path} : {n} lignes")


def fmt_qte(q):
    if q is None:
        return ""
    q = float(q)
    return str(int(q)) if q.is_integer() else f"{q:g}"


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    vidal = Path(sys.argv[1])
    pubs = sorted((RACINE / "nomenclature/publications").glob("nomenclature-*.sqlite"))
    nomenclature = Path(sys.argv[2]) if len(sys.argv) > 2 else (pubs[-1] if pubs else RACINE / "app/assets/nomenclature/nomenclature.sqlite")
    out = Path(sys.argv[3]) if len(sys.argv) > 3 else RACINE / "nomenclature/vidal/export"
    out.mkdir(parents=True, exist_ok=True)

    v = ro(vidal)
    info = v.execute("SELECT DateOfData, livraisonNumber FROM database_info").fetchone()
    print(f"VIDAL {info[0]} (livraison {info[1]}) — nomenclature : {nomenclature}")
    molecules = dict(v.execute("SELECT moleculeId, name FROM molecule"))
    compo, classes = {}, {}
    for gid, mid, qte, unite in v.execute(
            "SELECT commonNameGroupId, moleculeId, perVolume, perVolumeUnit FROM commonnamegroup_composition "
            "ORDER BY commonNameGroupId, moleculeId"):
        compo.setdefault(gid, []).append(f"{mid}:{molecules.get(mid, '?')}:{fmt_qte(qte)} {unite or ''}".strip())
    for cid, gid in v.execute("SELECT drugInteractionClassId, commonnamegroupId FROM commonnamegroup_druginteractionclass"):
        classes.setdefault(gid, []).append(str(cid))

    def groupes():
        for gid, name in v.execute("SELECT commonNameGroupId, name FROM commonnamegroup ORDER BY commonNameGroupId"):
            voie = next((p.strip() for p in name.split(";") if p.strip().startswith("voie")), "")
            yield gid, name, voie, " | ".join(compo.get(gid, [])), ",".join(sorted(classes.get(gid, []), key=int))
    ecrire(out / "vidal_commonnamegroup.tsv", ["id", "nom", "voie", "composition", "classes_interaction"], groupes())

    synonymes = {}
    for mid, name in v.execute("SELECT ms.moleculeId, s.name FROM moleculesynonym s "
                               "JOIN molecule_moleculesynonym ms USING (moleculeSynonymId)"):
        synonymes.setdefault(mid, []).append(name)
    ecrire(out / "vidal_molecule.tsv", ["id", "nom", "base_id", "synonymes"],
           ((mid, name, base, " | ".join(synonymes.get(mid, [])))
            for mid, name, base in v.execute("SELECT moleculeId, name, basemoleculeId FROM molecule ORDER BY moleculeId")))
    v.close()

    n = ro(nomenclature)
    ecrire(out / "dz_dci.tsv", ["code_dci", "dci", "dosage", "forme", "produits", "statuts"], n.execute(
        "SELECT code_dci, dci, dosage, forme, count(*), group_concat(DISTINCT statut) FROM produit "
        "GROUP BY code_dci, dci, dosage, forme ORDER BY code_dci"))
    n.close()


if __name__ == "__main__":
    main()
