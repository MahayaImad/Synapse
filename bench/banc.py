"""Banc d'essai TEMPORAIRE — lecture des ordonnances, en ligne de commande.

Exemples :
    uv run python banc.py --claude                              # Claude sur les ordonnances fictives
    uv run python banc.py --claude --data data                  # Claude sur les vraies (masquées) de data/
    uv run python banc.py --local-model qwen3-vl:8b --diagnostic
    uv run python banc.py --apercu --data data                  # seulement les images envoyées, sans appel
    uv run python banc.py --recherche --data data               # la recherche seule, sur les lignes « lu »

La clé Claude est lue dans ANTHROPIC_API_KEY (jamais en option : elle finirait dans l'historique du shell).
Résultats : tableaux dans le terminal + results/<horodatage>/ (rapport.html, CSV, images envoyées, trace JSON).
"""
from __future__ import annotations

import argparse
import html
import json
import os
import sys
import time
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import pandas as pd  # noqa: E402

from synapse_bench.dataset import load  # noqa: E402
from synapse_bench.display import COULEURS, avant_apres, graphique  # noqa: E402
from synapse_bench.runner import run  # noqa: E402
from synapse_bench.scoring import synthese  # noqa: E402

BENCH = Path(__file__).resolve().parent
pd.set_option("display.width", 200)
pd.set_option("display.max_columns", 30)
pd.set_option("display.max_colwidth", 60)


def options() -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Banc d'essai de lecture d'ordonnances (temporaire)")
    p.add_argument("--data", type=Path, default=Path(os.environ["SYNAPSE_DATA"]) if os.environ.get("SYNAPSE_DATA") else None,
                   help="dossier des ordonnances (image + YAML) ; sans option : examples/ (fictives)")
    p.add_argument("--nomenclature", type=Path,
                   default=Path(os.environ.get("SYNAPSE_NOMENCLATURE",
                                               BENCH.parent / "app/assets/nomenclature/nomenclature.sqlite")))
    p.add_argument("--only", nargs="*", help="identifiants d'ordonnances à garder (ex. ORD-001 ORD-004)")
    g = p.add_argument_group("Claude (API Anthropic, hors d'Algérie : images masquées seulement)")
    g.add_argument("--claude", action="store_true", help="activer Claude (clé dans ANTHROPIC_API_KEY)")
    g.add_argument("--claude-model", default="claude-opus-5-5", help="ex. claude-sonnet-5-5 pour comparer")
    g = p.add_argument_group("Modèles locaux (Ollama / vLLM)")
    g.add_argument("--local-url", default=os.environ.get("SYNAPSE_LOCAL_URL", "http://localhost:11434/v1"))
    g.add_argument("--local-model", action="append", default=[],
                   help="modèle de vision local, répétable (ex. --local-model qwen3-vl:8b)")
    g.add_argument("--no-structured", action="store_true", help="le serveur refuse la sortie JSON par schéma")
    g.add_argument("--think", action="store_true", help="laisser les modèles locaux raisonner (beaucoup plus lent)")
    g.add_argument("--ocr-model", help="deux temps : OCR local (ex. deepseek-ocr) puis structuration")
    g.add_argument("--ocr-url", help="URL du serveur OCR (défaut : --local-url)")
    g.add_argument("--ocr-prompt", help='consigne OCR (ex. "Free OCR.")')
    g.add_argument("--structurer-model", help="modèle texte local qui structure le texte OCR (ex. qwen3-coder:30b)")
    g = p.add_argument_group("Modes")
    g.add_argument("--diagnostic", action="store_true", help="tester d'abord chaque moteur local (4 appels courts)")
    g.add_argument("--apercu", action="store_true", help="écrire seulement les images envoyées, sans appel aux modèles")
    g.add_argument("--recherche", action="store_true",
                   help="sans modèle ni image : la recherche seule, sur les lignes « lu » annotées (rappel, statuts)")
    g.add_argument("--out", type=Path, default=BENCH / "results")
    return p.parse_args()


def moteurs(a: argparse.Namespace) -> list:
    engines = []
    if a.claude:
        from synapse_bench.engines.claude import ClaudeEngine
        engines.append(ClaudeEngine(model=a.claude_model))
    from synapse_bench.engines.openai_compat import OpenAICompatEngine
    structured = not a.no_structured
    for m in a.local_model:
        engines.append(OpenAICompatEngine(a.local_url, m.strip(), structured=structured, think=a.think))
    if a.ocr_model:
        from synapse_bench.engines.two_stage import TwoStageEngine
        ocr = OpenAICompatEngine(a.ocr_url or a.local_url, a.ocr_model, structured=False, think=a.think)
        if a.structurer_model:
            structurer = OpenAICompatEngine(a.local_url, a.structurer_model, structured=structured, think=a.think)
        elif engines:
            structurer = engines[0]
            if structurer.external:
                print(f"Attention : le texte OCR sera structuré par {structurer.name} (hors d'Algérie).")
        else:
            sys.exit("--ocr-model demande --structurer-model (ou un autre moteur).")
        engines.append(TwoStageEngine(ocr, structurer, a.ocr_prompt))
    return engines


MODELE_YAML = """# Créé par banc.py — à vérifier avec : uv run python banc.py --apercu --data {dossier}
type: manuscrite          # ou imprimee
# Zones noircies (x0, y0, x1, y1 en fractions 0–1) : en-tête (médecin, patient), bas (cachet, signature)
masques:
- [0.0, 0.0, 1.0, 0.20]
- [0.0, 0.82, 1.0, 1.0]
zone: [0.0, 0.20, 1.0, 0.82]   # seule bande envoyée : les lignes de médicaments
attendu:                  # facultatif : à remplir pour noter (voir README, « Annoter seulement ce qui est écrit »)
  lignes: []
"""


def modeles_yaml(dossier: Path) -> list[str]:
    """Crée un YAML prudent (masques larges) pour chaque image qui n'en a pas."""
    crees = []
    for img in sorted(dossier.iterdir()):
        if img.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp") and not img.with_suffix(".yaml").exists():
            img.with_suffix(".yaml").write_text(MODELE_YAML.format(dossier=dossier), encoding="utf-8")
            crees.append(img.name)
    return crees


def lectures_brutes(details: list[dict]) -> pd.DataFrame:
    rows = []
    for d in details:
        lignes = (d.get("lecture") or {}).get("lignes") or []
        for l, li in zip(lignes, d.get("liaisons") or []):
            choisi = li.get("choisie")
            p = l.get("posologie") or {}
            rows.append({"moteur": d["moteur"], "ordonnance": d["ordonnance"], "lu": l.get("texte_brut"),
                         "lisibilite": l.get("lisibilite"),
                         "posologie": " · ".join(f"{k}={v}" for k, v in p.items() if v not in (None, "")),
                         "produit": "incertain" if choisi is None else f"{choisi['nom']} {choisi['dosage']} {choisi['forme']}",
                         "raison": li.get("raison")})
    return pd.DataFrame(rows, columns=["moteur", "ordonnance", "lu", "lisibilite", "posologie", "produit", "raison"])


def titre(t: str) -> None:
    print(f"\n{'=' * 8} {t} {'=' * max(4, 70 - len(t))}")


def pourcent(df: pd.DataFrame) -> pd.DataFrame:
    df = df.copy()
    for c in ("exact", "incertain", "erreur", "posologie_ok", "cible_exact"):
        if c in df:
            df[c] = df[c].map(lambda v: "" if pd.isna(v) else f"{v:.0%}")
    for c in ("s_moyenne", "s_p95"):
        if c in df:
            df[c] = df[c].round(1)
    return df


def table_html(df: pd.DataFrame, couleur_verdict: bool = False) -> str:
    if df is None or df.empty:
        return "<p><em>vide</em></p>"
    tete = "".join(f"<th>{html.escape(str(c))}</th>" for c in df.columns)
    corps = []
    for _, r in df.iterrows():
        style = f' style="background:{COULEURS.get(r.get("verdict"), "")}"' if couleur_verdict else ""
        cellules = "".join(f"<td>{html.escape('' if pd.isna(v) else str(v))}</td>" for v in r)
        corps.append(f"<tr{style}>{cellules}</tr>")
    return f"<table><tr>{tete}</tr>{''.join(corps)}</table>"


def rapport(out: Path, sections: list[tuple[str, str]]) -> Path:
    css = ("body{font-family:system-ui,sans-serif;margin:24px;color:#1b2430}table{border-collapse:collapse;"
           "font-size:13px;margin:8px 0 24px}td,th{border:1px solid #ccd3dc;padding:4px 8px;text-align:left;"
           "vertical-align:top}th{background:#eef2f7}img{max-width:100%;border:1px solid #ccd3dc}")
    corps = "".join(f"<h2>{html.escape(t)}</h2>{h}" for t, h in sections)
    f = out / "rapport.html"
    f.write_text(f"<!doctype html><meta charset=utf-8><title>Banc d'essai</title><style>{css}</style>"
                 f"<h1>Banc d'essai — lecture des ordonnances</h1>{corps}", encoding="utf-8")
    return f


def recherche_seule(ordonnances: list, nomenclature: Path, out: Path) -> None:
    """Mode sans modèle : rappel des propositions et statuts, à partir des lignes telles que lues (« lu »)."""
    from synapse_admin.lecture import IndexNomenclature

    from synapse_bench.recherche import mesurer, synthese_recherche
    df = mesurer(ordonnances, IndexNomenclature.depuis(nomenclature))
    s = synthese_recherche(df)
    titre("Recherche seule (sans modèle) : objectif rappel ≈ 98 %, identifié faux = 0")
    if s.empty:
        print("Aucune ligne annotée avec « lu » : ajoutez-en (voir README).")
    else:
        aff = s.copy()
        for c in ("rappel", "identifie_juste", "a_confirmer", "absent", "identifie_faux"):
            aff[c] = aff[c].map(lambda v: f"{v:.0%}")
        print(aff.to_string(index=False))
    a_revoir = df[df.verdict.isin(["identifie_faux", "absent"])]
    if not a_revoir.empty:
        titre("À revoir : identifiées fausses et absentes")
        print(a_revoir[["ordonnance", "ecrit_en", "lu", "attendu", "statut", "propose", "verdict"]].to_string(index=False))
    sans = int((df.verdict == "sans_lecture").sum())
    if sans:
        print(f"\n{sans} ligne(s) sans « lu » ignorée(s).")
    out.mkdir(parents=True, exist_ok=True)
    df.to_csv(out / "recherche_lignes.csv", index=False)
    s.to_csv(out / "recherche_synthese.csv", index=False)
    print(f"\nCSV : {out / 'recherche_lignes.csv'}, {out / 'recherche_synthese.csv'}")


def main() -> None:
    a = options()
    data = a.data or BENCH / "examples"
    if not data.is_dir():
        sys.exit(f"Dossier introuvable : {data}")
    nouveaux = modeles_yaml(data)
    if nouveaux:
        print(f"{len(nouveaux)} fichier(s) YAML créé(s) avec des masques par défaut : {', '.join(nouveaux)}")
        print("  Vérifiez les images envoyées (--apercu) et ajustez masques/zone avant tout envoi à Claude.")
        print("  Sans « attendu », le banc montre seulement ce que le moteur lit (section « Lectures »).")
        if not a.apercu:
            sys.exit("Relancez d'abord avec --apercu pour contrôler les masques.")
    ordonnances = load(data)
    if a.only:
        ordonnances = [o for o in ordonnances if o.id in set(a.only)]
    if not ordonnances:
        sys.exit(f"Aucune ordonnance dans {data}.")
    if not a.nomenclature.exists():
        sys.exit(f"Nomenclature introuvable : {a.nomenclature}")
    out = a.out / time.strftime("%Y%m%d-%H%M%S")
    if a.recherche:
        recherche_seule(ordonnances, a.nomenclature, out)
        return
    (out / "envoyees").mkdir(parents=True, exist_ok=True)
    print(f"{len(ordonnances)} ordonnances dans {data}{' (FICTIVES)' if data.name == 'examples' else ''}"
          f" — nomenclature : {a.nomenclature.name}")

    sections: list[tuple[str, str]] = []
    images = []
    for o in ordonnances:
        fig = avant_apres(o)
        nom = f"envoyees/{o.id}.png"
        fig.savefig(out / nom, dpi=110)
        plt.close(fig)
        images.append(f"<h3>{html.escape(o.id)}</h3><img src='{nom}'>")
        if not o.anonymisee:
            print(f"  {o.id} : ni masque ni zone — ne sera envoyée à aucun moteur hors d'Algérie.")
    sections.append(("Ce qui part vers le modèle (gauche : original, droite : image envoyée)", "".join(images)))
    print(f"Images envoyées (à vérifier : aucun nom, aucun cachet) : {out / 'envoyees'}")
    if a.apercu:
        print(f"Rapport : {rapport(out, sections)}")
        return

    if a.claude:
        # Ces variables servent souvent à brancher Claude Code sur Ollama : ignorées ici (ce processus seulement).
        for v in ("ANTHROPIC_BASE_URL", "ANTHROPIC_AUTH_TOKEN"):
            if os.environ.pop(v, None):
                print(f"{v} ignorée pour ce banc : Claude est appelé sur api.anthropic.com.")
        if not os.environ.get("ANTHROPIC_API_KEY", "").startswith("sk-ant-"):
            sys.exit("ANTHROPIC_API_KEY absente ou invalide (doit commencer par sk-ant-). Dans ce terminal :\n"
                     "  read -s ANTHROPIC_API_KEY && export ANTHROPIC_API_KEY")
    engines = moteurs(a)
    if not engines:
        sys.exit("Aucun moteur : ajouter --claude et/ou --local-model … (voir --help).")
    print("Moteurs :", [e.name for e in engines])

    if a.diagnostic:
        from synapse_bench.diagnostic import diagnostic
        for e in engines:
            if e.name.startswith("local:"):
                titre(f"Diagnostic {e.name}")
                d = diagnostic(e)
                print(d.to_string(index=False))
                sections.append((f"Diagnostic {e.name}", table_html(d)))

    titre("Lecture en cours")
    lignes, par_ordonnance, details = run(engines, ordonnances, a.nomenclature, out)
    resume = synthese(lignes, par_ordonnance)

    echecs = par_ordonnance[par_ordonnance.erreur.notna()][["moteur", "ordonnance", "secondes", "erreur"]].round(1)
    titre("Échecs de lecture")
    print(echecs.to_string(index=False) if len(echecs) else "Aucun échec de lecture.")
    titre("Synthèse par moteur et par type, face aux cibles")
    print(pourcent(resume).to_string(index=False) if not resume.empty else "vide")
    cols = ["moteur", "ordonnance", "attendu", "lu", "choisi", "verdict", "posologie_ok", "dose_inventee", "raison"]
    titre("Détail ligne par ligne")
    print(lignes[cols].to_string(index=False))
    titre("Temps par ordonnance")
    print(par_ordonnance.round(1).to_string(index=False))

    lectures = lectures_brutes(details)
    titre("Lectures (ce que chaque moteur a lu, et le produit retenu)")
    print(lectures.to_string(index=False) if len(lectures) else "aucune")
    lectures.to_csv(out / "lectures.csv", index=False)

    lignes.to_csv(out / "lignes.csv", index=False)
    par_ordonnance.to_csv(out / "ordonnances.csv", index=False)
    resume.to_csv(out / "synthese.csv", index=False)
    graphe = ""
    fig = graphique(resume)
    if fig is not None:
        fig.savefig(out / "synthese.png", dpi=110)
        plt.close(fig)
        graphe = "<img src='synthese.png'>"
    (out / "details.json").write_text(json.dumps(details, ensure_ascii=False, indent=1, default=str), encoding="utf-8")
    sections[:0] = [
        ("Synthèse face aux cibles (exact ≥ 95 % imprimée / ≥ 85 % manuscrite, posologie ≥ 90 %, 0 dose inventée)",
         table_html(pourcent(resume)) + graphe),
        ("Échecs de lecture", table_html(echecs)),
        ("Détail ligne par ligne (vert : exact · jaune : incertain/manquée · rouge : erreur)",
         table_html(lignes[cols], couleur_verdict=True)),
        ("Lectures (ce que chaque moteur a lu, et le produit retenu)", table_html(lectures)),
        ("Temps par ordonnance", table_html(par_ordonnance.round(1))),
    ]
    print(f"\nRapport : {rapport(out, sections)}")
    print(f"Trace complète (lecture, candidats, choix) : {out / 'details.json'}")


if __name__ == "__main__":
    main()
