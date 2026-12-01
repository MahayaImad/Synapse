#!/usr/bin/env python3
# Usage : python3 scripts/vidal_propositions.py nomenclature/vidal/liaison-dci.yaml nomenclature/vidal/propositions-claude.tsv
"""Reporte les propositions de Claude (decisions.tsv : texte, choix, raison) dans le fichier de liaison.
Ne touche jamais un choix signé par une personne."""
import sys, yaml
liaison, decisions = sys.argv[1], sys.argv[2]
dec = {}
for l in open(decisions, encoding="utf-8"):
    if l.strip() and not l.startswith("#"):
        t, c, r = (l.rstrip("\n").split("\t") + ["", ""])[:3]
        dec[t.strip()] = (c.strip(), r.strip())
txt = open(liaison, encoding="utf-8").read()
entete = "".join(l for l in txt.splitlines(True) if l.startswith("#"))
doc = yaml.safe_load(txt)
n = 0
for e in doc["dci"]:
    for k in e["composants"]:
        if k["texte"] in dec and k["statut"] != "sur" and not (k.get("par") and not str(k["par"]).startswith("claude")):
            c, r = dec[k["texte"]]
            k.update(choix=c, par="claude (proposition)", le="2026-12-01", raison=r)
            n += 1
open(liaison, "w", encoding="utf-8").write(entete + yaml.safe_dump(doc, allow_unicode=True, sort_keys=False, width=200))
print(f"{n} composants mis à jour, {len(dec)} décisions")
