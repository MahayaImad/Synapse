"""CLI d'administration : synapse-admin."""
from __future__ import annotations

from pathlib import Path

import typer

from . import repository
from .db import get_engine
from .decisions import DecisionsInvalid, render_report, write_decisions_template
from .excel_reader import WorkbookFormatError
from .importer import ImportRefused, run_import

app = typer.Typer(help="Administration de la nomenclature nationale (Synapse).", no_args_is_help=True)


@app.callback()
def main(ctx: typer.Context,
         workdir: Path = typer.Option(Path("nomenclature"), "--workdir", help="Répertoire des rapports, décisions et publications")):
    ctx.obj = {"workdir": workdir}


def _fail(message: str) -> None:
    typer.secho(f"Refusé : {message}", fg=typer.colors.RED, err=False)
    raise typer.Exit(1)


@app.command("import")
def import_cmd(fichier: Path = typer.Argument(..., exists=True, dir_okay=False, help="Fichier Excel du ministère"),
               version: str = typer.Option(..., "--version", help="Version AAAA-MM, ex. 2026-08"),
               remplacer: bool = typer.Option(False, "--remplacer", help="Refaire un brouillon existant")):
    """Importer un fichier mensuel en brouillon."""
    try:
        with get_engine().connect() as conn:
            s = run_import(conn, fichier, version, replace=remplacer)
    except (ImportRefused, WorkbookFormatError) as e:
        _fail(str(e))
    typer.echo(f"Brouillon {s.label} : {s.rows_read} lignes lues")
    for cat, n in sorted(s.counts_by_category.items()):
        typer.echo(f"  {cat:<10} {n}")
    typer.echo(f"  à trancher {s.cases}")
    typer.echo(f"  anomalies  {s.anomalies}")
    typer.echo(f"Suite : synapse-admin review {s.label}")


@app.command()
def status():
    """Lister les versions."""
    with get_engine().connect() as conn:
        versions = repository.list_versions(conn)
    if not versions:
        typer.echo("Aucune version importée.")
    for v in versions:
        typer.echo(f"{v.label}  {v.state:<10} {v.reference_date}  {v.source_filename}")


@app.command()
def review(ctx: typer.Context, version: str = typer.Argument(..., help="Version AAAA-MM")):
    """Écrire le rapport et le fichier de décisions d'un brouillon."""
    workdir: Path = ctx.obj["workdir"]
    with get_engine().connect() as conn:
        try:
            draft = repository.load_draft(conn, version)
        except LookupError as e:
            _fail(str(e))
    report = workdir / "reports" / f"{version}.md"
    report.parent.mkdir(parents=True, exist_ok=True)
    report.write_text(render_report(draft), encoding="utf-8")
    decisions = workdir / "decisions" / f"{version}.yaml"
    write_decisions_template(draft, decisions)
    typer.echo(f"Rapport : {report}")
    typer.echo(f"Décisions : {decisions} ({len(draft.cases)} cas à trancher)")
    typer.echo(f"Suite : remplir les choix puis synapse-admin publish {version}")


@app.command()
def publish(ctx: typer.Context, version: str = typer.Argument(..., help="Version AAAA-MM")):
    """Appliquer les décisions et publier la version."""
    from .publish import PublishRefused, apply_and_publish

    workdir: Path = ctx.obj["workdir"]
    try:
        with get_engine().connect() as conn:
            s = apply_and_publish(conn, version, workdir / "decisions" / f"{version}.yaml", workdir / "publications")
    except DecisionsInvalid as e:
        _fail("\n- " + "\n- ".join(e.problems))
    except PublishRefused as e:
        _fail(str(e))
    typer.echo(f"Version {s.label} publiée : {s.products} produits, {s.decisions} décisions enregistrées")
    if s.sqlite_path:
        typer.echo(f"Fichier pour l'app : {s.sqlite_path}")


@app.command()
def export(ctx: typer.Context, version: str = typer.Argument(..., help="Version publiée AAAA-MM")):
    """Régénérer le fichier SQLite et le manifeste d'une version publiée."""
    from .publish import PublishRefused, export_version

    try:
        with get_engine().connect() as conn:
            path = export_version(conn, version, ctx.obj["workdir"] / "publications")
    except PublishRefused as e:
        _fail(str(e))
    typer.echo(f"Fichier pour l'app : {path}")


@app.command()
def search(ctx: typer.Context, texte: str = typer.Argument(..., help="Marque, DCI, code DCI ou labo"),
           fichier: Path = typer.Option(None, "--fichier", help="Fichier SQLite (défaut : celui du manifeste)"),
           limite: int = typer.Option(20, "--limite")):
    """Chercher dans le fichier publié, comme le fera l'app hors connexion."""
    import json
    import time

    from .search import search as do_search

    if fichier is None:
        manifest = ctx.obj["workdir"] / "publications" / "manifest.json"
        if not manifest.exists():
            _fail(f"Aucun manifeste ({manifest}) : publier une version ou passer --fichier")
        fichier = manifest.parent / json.loads(manifest.read_text(encoding="utf-8"))["file"]
    t = time.perf_counter()
    hits = do_search(fichier, texte, limite)
    ms = (time.perf_counter() - t) * 1000
    for h in hits:
        typer.echo(f"{h.marque:<35} {h.dosage:<14} {h.forme[:30]:<30} {h.dci[:35]:<35} {h.statut}")
    typer.echo(f"{len(hits)} résultat(s) en {ms:.0f} ms")


vidal_app = typer.Typer(help="Liaison avec la base VIDAL (licence de recherche, fichier local au serveur).",
                        no_args_is_help=True)
app.add_typer(vidal_app, name="vidal")


@vidal_app.command("lier")
def vidal_lier(ctx: typer.Context,
               vidal: Path = typer.Option(..., "--vidal", exists=True, dir_okay=False, help="vidalmobile.db (lecture seule)"),
               nomenclature: Path = typer.Option(None, "--nomenclature", help="Publication SQLite (défaut : la plus récente)"),
               sortie: Path = typer.Option(None, "--sortie", help="Fichier de liaison (défaut : <workdir>/vidal/liaison-dci.yaml)")):
    """Relie chaque DCI de la nomenclature aux molécules VIDAL ; conserve les décisions déjà prises."""
    from .vidal_link import VidalIndex, dcis_de_publication, load_choices, write_liaison
    workdir = ctx.obj["workdir"]
    if nomenclature is None:
        pubs = sorted((workdir / "publications").glob("nomenclature-*.sqlite"))
        if not pubs:
            _fail(f"aucune publication dans {workdir / 'publications'} : préciser --nomenclature")
        nomenclature = pubs[-1]
    sortie = sortie or workdir / "vidal" / "liaison-dci.yaml"
    version, dcis = dcis_de_publication(nomenclature)
    idx = VidalIndex.load(vidal)
    try:
        resume = write_liaison(sortie, dcis, idx, nomenclature=version, choix=load_choices(sortie))
    except ValueError as e:
        _fail(str(e))
    typer.echo(f"Nomenclature {version} : {len(dcis)} DCI — VIDAL {idx.info.get('date')} (livraison {idx.info.get('livraison')})")
    typer.echo(f"  sûres : {resume['sur']}   validées : {resume['valide']}   "
               f"proposées par Claude : {resume['propose']}   à vérifier : {resume['a_verifier']}   "
               f"introuvables : {resume['introuvable']}")
    typer.echo(f"Fichier de liaison : {sortie}")
    typer.echo(f"Liste à vérifier   : {sortie.with_name(sortie.stem + '-a-verifier.txt')}")


def _liaison_par_defaut(ctx: typer.Context, fichier: Path | None) -> Path:
    fichier = fichier or ctx.obj["workdir"] / "vidal" / "liaison-dci.yaml"
    if not fichier.exists():
        _fail(f"fichier de liaison introuvable : {fichier} (lancer d'abord `synapse-admin vidal lier`)")
    return fichier


@vidal_app.command("revue")
def vidal_revue(ctx: typer.Context,
                fichier: Path = typer.Option(None, "--fichier", help="Fichier de liaison (défaut : <workdir>/vidal/liaison-dci.yaml)")):
    """Écrit la liste de relecture des propositions, triée par priorité (revue-propositions.tsv)."""
    from .vidal_link import PRIORITES, ecrire_revue
    fichier = _liaison_par_defaut(ctx, fichier)
    sortie = fichier.with_name("revue-propositions.tsv")
    lignes = ecrire_revue(fichier, sortie)
    for p, libelle in PRIORITES.items():
        typer.echo(f"  priorité {p} : {sum(l['priorite'] == p for l in lignes):>4}   {libelle}")
    typer.echo(f"Liste de relecture : {sortie}")


@vidal_app.command("valider")
def vidal_valider(ctx: typer.Context,
                  par: str = typer.Option(..., "--par", help="Nom de la personne qui valide"),
                  priorite: list[int] = typer.Option(None, "--priorite", help="Priorité à valider (répétable : --priorite 3 --priorite 4)"),
                  composant: list[str] = typer.Option(None, "--composant", help="Composant précis à valider (répétable)"),
                  le: str = typer.Option(None, "--le", help="Date AAAA-MM-JJ (défaut : aujourd'hui)"),
                  simulation: bool = typer.Option(False, "--simulation", help="Compter sans rien écrire"),
                  fichier: Path = typer.Option(None, "--fichier", help="Fichier de liaison")):
    """Valide en masse les propositions de Claude d'une ou plusieurs priorités, ou des composants nommés."""
    from datetime import date
    from .vidal_link import valider
    fichier = _liaison_par_defaut(ctx, fichier)
    try:
        n = valider(fichier, par=par, le=le or date.today().isoformat(), priorites=set(priorite or []),
                    composants=set(composant or []), simulation=simulation)
    except ValueError as e:
        _fail(str(e))
    typer.echo(f"{n} proposition(s) {'à valider (simulation)' if simulation else 'validée(s)'} au nom de {par}.")
    if not simulation:
        typer.echo("Relancer `synapse-admin vidal lier` pour recalculer les statuts.")


@vidal_app.command("publier")
def vidal_publier(ctx: typer.Context,
                  vidal: Path = typer.Option(..., "--vidal", exists=True, dir_okay=False, help="vidalmobile.db (lecture seule)"),
                  nomenclature: Path = typer.Option(None, "--nomenclature", help="Publication SQLite (défaut : la plus récente)"),
                  liaison: Path = typer.Option(None, "--liaison", help="Liaison DCI (défaut : <workdir>/vidal/liaison-dci.yaml)"),
                  decisions: Path = typer.Option(None, "--decisions", help="Décisions produits (défaut : <workdir>/vidal/decisions-produits.yaml)"),
                  sortie: Path = typer.Option(None, "--sortie", help="Fichier d'analyse (défaut : <workdir>/vidal/analyse-<nomenclature>-vidal-<livraison>.sqlite)")):
    """Construit le fichier SQLite d'analyse des interactions (serveur seulement : contenu VIDAL)."""
    from .vidal_analyse import IndexGroupes, publier
    workdir = ctx.obj["workdir"]
    if nomenclature is None:
        pubs = sorted((workdir / "publications").glob("nomenclature-*.sqlite"))
        if not pubs:
            _fail(f"aucune publication dans {workdir / 'publications'} : préciser --nomenclature")
        nomenclature = pubs[-1]
    liaison = _liaison_par_defaut(ctx, liaison)
    decisions = decisions or workdir / "vidal" / "decisions-produits.yaml"
    if sortie is None:
        import sqlite3
        version = dict(sqlite3.connect(f"file:{nomenclature}?mode=ro", uri=True).execute("SELECT * FROM meta")).get("version", "x")
        sortie = workdir / "vidal" / f"analyse-{version}-vidal-{IndexGroupes.load(vidal).info.get('livraison')}.sqlite"
    sortie.parent.mkdir(parents=True, exist_ok=True)
    r = publier(vidal, nomenclature, liaison, decisions, sortie)
    typer.echo(f"{r['produits']} produits — sûrs : {r['sur']}   validés : {r['valide']}   proposés : {r['propose']}   "
               f"à vérifier : {r['a_verifier']}")
    typer.echo(f"  couverture VIDAL : complète {r['complet']}   partielle {r['partiel']}   aucune {r['aucun']}")
    typer.echo(f"  effets indésirables : {r['effets']} liens groupe-effet")
    typer.echo(f"Fichier d'analyse : {sortie}")
    typer.echo(f"Produits à vérifier : {sortie.parent / 'produits-a-verifier.tsv'}")


@vidal_app.command("fiches")
def vidal_fiches(ctx: typer.Context,
                 vidal: Path = typer.Option(..., "--vidal", exists=True, dir_okay=False, help="vidalmobile.db (lecture seule)"),
                 dossier: Path = typer.Option(..., "--dossier", exists=True, file_okay=False, help="Dossier des vmp_<groupe>.html"),
                 sortie: Path = typer.Option(None, "--sortie", help="Fichier des fiches (défaut : <workdir>/vidal/fiches-vidal-<livraison>.sqlite)")):
    """Construit le fichier SQLite des fiches VIDAL par groupe DCI (serveur seulement : contenu VIDAL)."""
    from .vidal_analyse import IndexGroupes
    from .vidal_fiches import publier_fiches
    info = IndexGroupes.load(vidal).info
    sortie = sortie or ctx.obj["workdir"] / "vidal" / f"fiches-vidal-{info.get('livraison')}.sqlite"
    sortie.parent.mkdir(parents=True, exist_ok=True)
    r = publier_fiches(dossier, sortie, info)
    typer.echo(f"{r['fiches']} fiches   {r['passages']} passages indexés")
    if r["invalides"]:
        typer.secho(f"{len(r['invalides'])} illisible(s) : {', '.join(r['invalides'][:20])}", fg=typer.colors.YELLOW)
    typer.echo(f"Fichier des fiches : {sortie}")


@vidal_app.command("conseils")
def vidal_conseils(ctx: typer.Context,
                   fiches: Path = typer.Option(..., "--fiches", exists=True, dir_okay=False, help="Fichier des fiches (vidal fiches)"),
                   analyse: Path = typer.Option(..., "--analyse", exists=True, dir_okay=False, help="Fichier d'analyse (vidal publier)"),
                   sortie: Path = typer.Option(None, "--sortie", help="Fichier des conseils (défaut : <workdir>/vidal/conseils-vidal-<livraison>.sqlite)"),
                   limite: int = typer.Option(None, "--limite", min=1, help="Nombre de groupes à traiter dans ce lot"),
                   modele: str = typer.Option("claude-opus-5-5", "--modele", help="Modèle Claude")):
    """Rédige les conseils au patient par groupe DCI (Claude, clé ANTHROPIC_API_KEY) ; reprend là où il s'est arrêté.
    Démonstration : conseils publiés « à valider »."""
    import os
    import sqlite3

    from . import vidal_conseils as vc
    if not os.environ.get("ANTHROPIC_API_KEY"):
        _fail("ANTHROPIC_API_KEY absente : la définir dans ce terminal (read -s ANTHROPIC_API_KEY && export ANTHROPIC_API_KEY)")
    if sortie is None:
        with sqlite3.connect(f"file:{fiches}?mode=ro", uri=True) as c:
            livraison = dict(c.execute("SELECT cle, valeur FROM meta")).get("vidal_livraison", "inconnue")
        sortie = ctx.obj["workdir"] / "vidal" / f"conseils-vidal-{livraison}.sqlite"
    sortie.parent.mkdir(parents=True, exist_ok=True)

    def progression(n: int, total: int, groupe: int, nb: int) -> None:
        typer.echo(f"  {n}/{total}   groupe {groupe} : {nb} conseil(s)")
    for v in ("ANTHROPIC_BASE_URL", "ANTHROPIC_AUTH_TOKEN"):
        if os.environ.get(v):
            typer.echo(f"{v} ignorée : les conseils sont rédigés par api.anthropic.com avec ANTHROPIC_API_KEY.")
    r = vc.publier_conseils(fiches, analyse, sortie, vc.Redacteur(vc.client_claude(), modele), limite, progression)
    typer.echo(f"{r['traites']} groupe(s) traité(s), {r['conseils']} conseil(s) publiés « à valider », "
               f"{r['refus']} retiré(s) par la vérification ; {r['en_panne']} en panne (à refaire) ; "
               f"{r['deja_faits']} groupe(s) déjà faits")
    typer.echo(f"Fichier des conseils : {sortie}")
    if r["arret"]:
        _fail(f"Arrêt : Claude ne répond pas ({r['arret']}). Vérifier la clé ANTHROPIC_API_KEY, le crédit et le "
              f"modèle (--modele), puis relancer : les groupes en panne seront refaits.")


@vidal_app.command("vecteurs")
def vidal_vecteurs(fiches: Path = typer.Option(..., "--fiches", exists=True, dir_okay=False, help="Fichier des fiches (vidal fiches)"),
                   url: str = typer.Option("http://127.0.0.1:11434", "--url", help="Ollama local"),
                   modele: str = typer.Option("bge-m3", "--modele", help="Modèle d'embedding servi par Ollama"),
                   lot: int = typer.Option(32, "--lot", min=1, help="Textes encodés par appel"),
                   refaire: bool = typer.Option(False, "--refaire", help="Tout recalculer (changement de modèle)")):
    """Calcule les vecteurs des passages (recherche par le sens) ; long, reprend là où il s'est arrêté."""
    import time

    from .vidal_recherche import EncodeurIndisponible, EncodeurOllama, ModeleDifferent, calculer_vecteurs
    debut, dernier = time.monotonic(), [0.0]

    def progression(fait: int, total: int) -> None:
        if time.monotonic() - dernier[0] >= 30 or fait == total:
            dernier[0] = time.monotonic()
            ecoule = dernier[0] - debut
            reste = ecoule / fait * (total - fait) if fait else 0
            typer.echo(f"  {fait}/{total}   reste environ {int(reste // 60)} min")
    try:
        r = calculer_vecteurs(fiches, EncodeurOllama(url, modele), lot=lot, refaire=refaire, progression=progression)
    except ModeleDifferent as e:
        _fail(str(e))
    except EncodeurIndisponible as e:
        _fail(f"{e}. Ollama est-il lancé, et le modèle installé ? (`ollama pull {modele}`, ex. `ollama pull bge-m3`)")
    typer.echo(f"{r['nouveaux']} vecteurs calculés ({modele}), {r['total']} au total — {fiches}")


@app.command("analyse")
def analyse_cmd(produits: list[str] = typer.Argument(..., help="Identifiants de produits, ou marque (+ dosage) à chercher"),
                base: Path = typer.Option(..., "--base", exists=True, dir_okay=False, help="Fichier d'analyse publié"),
                detail: bool = typer.Option(False, "--detail", help="Montrer la liaison VIDAL de chaque produit")):
    """Interactions entre des produits (test en ligne de commande ; l'API viendra au jalon suivant)."""
    import sqlite3
    from .normalize import strip_accents
    from .vidal_analyse import analyser
    c = sqlite3.connect(f"file:{base}?mode=ro", uri=True)
    ids = []
    for p in produits:
        if c.execute("SELECT 1 FROM produit WHERE id=?", (p,)).fetchone():
            ids.append(p)
            continue
        mots = strip_accents(p).upper().split()
        trouves = [r for r in c.execute("SELECT id, marque, dosage, forme FROM produit ORDER BY marque")
                   if all(m in strip_accents(" ".join(str(v or "") for v in r[1:])).upper() for m in mots)]
        if not trouves:
            typer.echo(f"« {p} » : aucun produit trouvé")
            continue
        typer.echo(f"« {p} » → {trouves[0][1]} {trouves[0][2]} {trouves[0][3]} ({len(trouves)} correspondance(s))")
        ids.append(trouves[0][0])
    c.close()
    a = analyser(base, ids)
    if detail:
        c = sqlite3.connect(f"file:{base}?mode=ro", uri=True)
        for pid in ids:
            r = c.execute("SELECT marque, dci, dosage, forme, voie, statut, methode, couverture, groupes FROM produit "
                          "WHERE id=?", (pid,)).fetchone()
            cls = [n for (n,) in c.execute("SELECT nom FROM classe JOIN produit_classe ON classe_id=id "
                                           "WHERE produit_id=? ORDER BY nom", (pid,))]
            typer.echo(f"\n{r[0]} — {r[1]} {r[2]} {r[3]}")
            typer.echo(f"  voie {r[4]} · liaison {r[5]} ({r[6]}) · couverture {r[7]} · groupes VIDAL {r[8] or '-'}")
            typer.echo(f"  {len(cls)} classe(s) : {' / '.join(cls) or '-'}")
        c.close()
    typer.echo(f"\nSource : {a.source}")
    if not a.alertes:
        typer.echo("Aucune interaction trouvée entre les produits vérifiables.")
    for al in a.alertes:
        typer.secho(f"\n[{al.gravite}] {al.libelle.upper()} — {al.marque_a} × {al.marque_b}", bold=True)
        typer.echo(f"  Classes : {' / '.join(al.classes)}")
        typer.echo(f"  Risque : {al.risque}")
        if al.conduite:
            typer.echo(f"  Conduite à tenir : {al.conduite}")
        if al.liaison_a_verifier:
            typer.echo("  (liaison VIDAL de l'un des produits à vérifier)")
    for n in a.non_verifiables:
        detail = f" — absent de VIDAL : {', '.join(n.manquants)}" if n.manquants else ""
        typer.secho(f"\n{n.marque} : interactions non vérifiables ({n.couverture}){detail}", fg=typer.colors.YELLOW)
    for i in a.inconnus:
        typer.echo(f"\n{i} : produit inconnu dans ce fichier d'analyse")
    typer.echo("\nOutil d'aide : la décision reste au pharmacien.")
