"""Points d'accès de l'API (préfixe /v1). Lancement :

    SYNAPSE_NOMENCLATURE=… SYNAPSE_ANALYSE=… SYNAPSE_API_CLES=… \
    uv run --project backend uvicorn --factory synapse_api.app:depuis_environnement --host 127.0.0.1 --port 8100
"""
from __future__ import annotations

import hmac
import json
import logging
import sqlite3
from typing import Literal

from fastapi import Depends, FastAPI, Header, HTTPException, Query
from pydantic import BaseModel, Field, model_validator

from synapse_admin.axone import (
    Axone,
    Medicament,
    ReponseAxone,
    detecteur,
    perimetre,
    requete,
)
from synapse_admin.search import search
from synapse_admin.vidal_analyse import analyser
from synapse_admin.vidal_claude import SelecteurClaude
from synapse_admin.vidal_effets import effets as effets_vidal
from synapse_admin.vidal_fiches import lignes_grossesse
from synapse_admin.vidal_recherche import Encodeur, EncodeurOllama
from synapse_admin.vidal_recherche import rechercher as rechercher_passages

from .config import Config, lire_config

AVERTISSEMENT = "Outil d'aide à la dispensation : la décision reste au pharmacien."


class DemandeAnalyse(BaseModel):
    produits: list[str] = Field(min_length=2, max_length=30, description="Identifiants de produits de la nomenclature")


class DemandeConseils(BaseModel):
    produits: list[str] = Field(min_length=1, max_length=30, description="Identifiants des produits de l'ordonnance")


class DemandeEffets(BaseModel):
    produits: list[str] = Field(min_length=1, max_length=30, description="Identifiants des produits de l'ordonnance")


class DemandeQuestion(BaseModel):
    produits: list[str] = Field(min_length=1, max_length=30, description="Identifiants des produits de l'ordonnance")
    question: str = Field(min_length=3, max_length=500, description="Question du pharmacien, sans donnée patient")


class Tour(BaseModel):
    role: Literal["pharmacien", "axone"]
    texte: str = Field(min_length=1, max_length=4000)


class DemandeAxone(BaseModel):
    produits: list[str] = Field(default_factory=list, max_length=30, description="Ordonnance en cours (identifiants)")
    messages: list[Tour] = Field(min_length=1, max_length=20, description="Conversation, sans donnée patient")

    @model_validator(mode="after")
    def _dernier_tour(self):
        dernier = self.messages[-1]
        if dernier.role != "pharmacien" or not 2 <= len(dernier.texte.strip()) <= 1000:
            raise ValueError("le dernier message est une question du pharmacien (2 à 1 000 caractères)")
        return self


class ProduitRef(BaseModel):
    id: str
    marque: str


class AlerteOut(BaseModel):
    produit_a: ProduitRef
    produit_b: ProduitRef
    gravite: int
    libelle: str
    risque: str
    conduite: str
    classes: list[str]
    liaison_a_verifier: bool
    source: str


class NonVerifiableOut(BaseModel):
    id: str
    marque: str
    couverture: str
    manquants: list[str]


class AnalyseOut(BaseModel):
    source: str
    alertes: list[AlerteOut]
    non_verifiables: list[NonVerifiableOut]
    inconnus: list[str]
    avertissement: str = AVERTISSEMENT


def citation(groupe: int, revise_le: str | None) -> str:
    """Mention exigée par la licence VIDAL sur tout contenu affiché, mot à mot ou résumé."""
    if not revise_le:
        return f"© VIDAL — fiche VMP {groupe}"
    return f"© VIDAL — fiche VMP {groupe}, révision du {'/'.join(reversed(revise_le.split('-')))}"


def _lecture(path) -> sqlite3.Connection:
    return sqlite3.connect(f"file:{path}?mode=ro", uri=True)


def creer_app(config: Config, encodeur: Encodeur | None = None, selecteur: SelecteurClaude | None = None,
              axone: Axone | None = None) -> FastAPI:
    if encodeur is None and config.embedding_url:
        # Question : 3 s au plus pour le sens (Ollama occupé, par ex. pendant le calcul des vecteurs), puis mots-clés seuls
        encodeur = EncodeurOllama(config.embedding_url, config.embedding_modele, delai=3)
    if selecteur is None and config.llm == "claude":
        import os

        import anthropic  # clé lue dans ANTHROPIC_API_KEY ; 20 s au plus, puis passages de la recherche seule
        # Toujours api.anthropic.com avec ANTHROPIC_API_KEY (jamais un autre serveur réglé dans l'environnement)
        reglages = {"api_key": os.environ.get("ANTHROPIC_API_KEY"), "auth_token": None,
                    "base_url": "https://api.anthropic.com", "max_retries": 1}
        selecteur = SelecteurClaude(anthropic.Anthropic(timeout=20.0, **reglages), config.llm_modele)
        if axone is None:
            axone = Axone(anthropic.Anthropic(timeout=30.0, **reglages), config.llm_modele)
    # Journal des motifs de refus et des pannes de Claude (jamais le texte des questions) : sortie standard → journald
    j = logging.getLogger("synapse")
    if not j.handlers:
        h = logging.StreamHandler()
        h.setFormatter(logging.Formatter("%(levelname)s %(name)s : %(message)s"))
        j.addHandler(h)
        j.setLevel(logging.INFO)
    app = FastAPI(title="API Synapse", version="1", docs_url="/v1/docs", openapi_url="/v1/openapi.json")

    def cle(x_cle_api: str | None = Header(default=None)) -> None:
        if config.sans_cle:
            return
        if not x_cle_api or not any(hmac.compare_digest(x_cle_api, k) for k in config.cles):
            raise HTTPException(status_code=401, detail="clé d'accès absente ou invalide")

    @app.get("/v1/sante")
    def sante() -> dict:
        return {"statut": "ok"}

    @app.get("/v1/version", dependencies=[Depends(cle)])
    def version() -> dict:
        c = _lecture(config.analyse)
        try:
            meta = dict(c.execute("SELECT cle, valeur FROM meta"))
        finally:
            c.close()
        return {"nomenclature": meta.get("nomenclature"), "publie_le": meta.get("publie_le"),
                "vidal": {"date": meta.get("vidal_date"), "livraison": meta.get("vidal_livraison")}}

    @app.get("/v1/produits", dependencies=[Depends(cle)])
    def rechercher(q: str = Query(min_length=2, max_length=100), limite: int = Query(20, ge=1, le=50)) -> list[dict]:
        return [{"id": h.product_id, "marque": h.marque, "dci": h.dci, "dosage": h.dosage, "forme": h.forme,
                 "conditionnement": h.conditionnement, "statut": h.statut} for h in search(config.nomenclature, q, limite)]

    @app.get("/v1/produits/{produit_id}", dependencies=[Depends(cle)])
    def fiche(produit_id: str) -> dict:
        c = _lecture(config.analyse)
        try:
            r = c.execute("SELECT id, marque, dci, dosage, forme, voie, statut, methode, couverture, non_couverts "
                          "FROM produit WHERE id=?", (produit_id,)).fetchone()
        finally:
            c.close()
        if r is None:
            raise HTTPException(status_code=404, detail="produit inconnu")
        cles_ = ("id", "marque", "dci", "dosage", "forme", "voie", "liaison", "methode", "couverture")
        d = dict(zip(cles_, r[:9]))
        d["non_couverts"] = [m for m in (r[9] or "").split(" | ") if m]
        return d

    @app.get("/v1/produits/{produit_id}/vidal", dependencies=[Depends(cle)])
    def fiches_vidal(produit_id: str) -> dict:
        """Fiches VIDAL des groupes DCI liés au produit : texte exact par rubrique, toujours cité (« © VIDAL »)."""
        if config.fiches is None:
            raise HTTPException(status_code=503, detail="fiches VIDAL non installées sur le serveur")
        c = _lecture(config.analyse)
        try:
            r = c.execute("SELECT groupes FROM produit WHERE id=?", (produit_id,)).fetchone()
        finally:
            c.close()
        if r is None:
            raise HTTPException(status_code=404, detail="produit inconnu")
        groupes = [int(g) for g in (r[0] or "").split()]
        f = _lecture(config.fiches)
        try:
            meta = dict(f.execute("SELECT cle, valeur FROM meta"))
            lignes = {g: (t, m, rv, atc, vig, contenu) for g, t, m, rv, atc, vig, contenu in f.execute(
                f"SELECT groupe, titre, modifie_le, revise_le, atc, vigilance, contenu FROM fiche "
                f"WHERE groupe IN ({','.join('?' * len(groupes))})", groupes)} if groupes else {}
        finally:
            f.close()
        fiches = []
        for g in groupes:
            if g not in lignes:
                continue
            titre, modifie, revise, atc, vig, contenu = lignes[g]
            fiches.append({"groupe": g, "titre": titre, "modifie_le": modifie, "revise_le": revise, "atc": atc,
                           "vigilance": vig, "citation": citation(g, revise), **json.loads(contenu)})
        return {"source": f"© VIDAL, livraison {meta.get('vidal_livraison')} ({meta.get('vidal_date')})",
                "fiches": fiches, "sans_fiche": [g for g in groupes if g not in lignes],
                "avertissement": AVERTISSEMENT}

    @app.get("/v1/fiches/{groupe}", dependencies=[Depends(cle)])
    def fiche_vidal(groupe: int) -> dict:
        """Une fiche VIDAL complète (référence d'une réponse) : texte exact par rubrique, citée."""
        if config.fiches is None:
            raise HTTPException(status_code=503, detail="fiches VIDAL non installées sur le serveur")
        f = _lecture(config.fiches)
        try:
            meta = dict(f.execute("SELECT cle, valeur FROM meta"))
            r = f.execute("SELECT titre, modifie_le, revise_le, atc, vigilance, contenu FROM fiche WHERE groupe=?",
                          (groupe,)).fetchone()
        finally:
            f.close()
        if r is None:
            raise HTTPException(status_code=404, detail="fiche inconnue")
        titre, modifie, revise, atc, vig, contenu = r
        rubriques = json.loads(contenu)["rubriques"]
        for rb in rubriques:   # grille grossesse en lignes, au même texte que les passages cités
            rb["grossesse"] = [{"texte": t, "niveau": n} for t, n in lignes_grossesse(rb["grossesse"])]
        return {"groupe": groupe, "titre": titre, "modifie_le": modifie, "revise_le": revise, "atc": atc,
                "vigilance": vig, "citation": citation(groupe, revise), "rubriques": rubriques,
                "source": f"© VIDAL, livraison {meta.get('vidal_livraison')} ({meta.get('vidal_date')})",
                "avertissement": AVERTISSEMENT}

    @app.post("/v1/question", dependencies=[Depends(cle)])
    def question(demande: DemandeQuestion) -> dict:
        """Passages VIDAL exacts et cités des fiches des produits, les plus proches de la question.

        Avec SYNAPSE_LLM=claude, Claude rédige une réponse courte dont chaque phrase cite ses extraits (`sources` =
        indices dans `extraits`) ; chaque phrase est vérifiée contre ses extraits (nombres, gravités, négations, noms),
        sinon la réponse est retirée. Les extraits VIDAL exacts sont toujours renvoyés. Seuls la question et les
        passages lui sont envoyés. La question n'est ni enregistrée ni journalisée ; liste vide = « incertain »."""
        if config.fiches is None:
            raise HTTPException(status_code=503, detail="fiches VIDAL non installées sur le serveur")
        ids = list(dict.fromkeys(demande.produits))
        c = _lecture(config.analyse)
        try:
            connus = {pid: (marque, [int(g) for g in (gr or "").split()]) for pid, marque, gr in c.execute(
                f"SELECT id, marque, groupes FROM produit WHERE id IN ({','.join('?' * len(ids))})", ids)}
        finally:
            c.close()
        f = _lecture(config.fiches)
        try:
            meta = dict(f.execute("SELECT cle, valeur FROM meta"))
            tous = sorted({g for _, gs in connus.values() for g in gs})
            fiches_ = {g: (t, rv) for g, t, rv in f.execute(
                f"SELECT groupe, titre, revise_le FROM fiche WHERE groupe IN ({','.join('?' * len(tous))})",
                tous)} if tous else {}
        finally:
            f.close()
        par_groupe: dict[int, list[dict]] = {}
        for pid in ids:
            if pid in connus:
                for g in connus[pid][1]:
                    par_groupe.setdefault(g, []).append({"id": pid, "marque": connus[pid][0]})
        r = rechercher_passages(config.fiches, list(fiches_), demande.question, encodeur, seuil=config.embedding_seuil)
        passages, reponse, selection = r.passages, [], "recherche"
        if selecteur is not None and passages:
            marques = {g: [p["marque"] for p in ps] for g, ps in par_groupe.items()}
            choix = selecteur.choisir(demande.question, passages, marques)
            passages, selection = choix.passages, choix.selection
            reponse = [{"texte": p.texte, "sources": p.sources} for p in choix.reponse]
        extraits = [{"groupe": p.groupe, "fiche": fiches_[p.groupe][0], "produits": par_groupe[p.groupe],
                     "rubrique": p.rubrique, "rubrique_titre": p.contexte.split(" > ")[0], "contexte": p.contexte,
                     "texte": p.texte, "niveau": p.niveau, "citation": citation(p.groupe, fiches_[p.groupe][1])}
                    for p in passages]
        return {"mode": r.mode, "selection": selection, "reponse": reponse, "incertain": not extraits,
                "extraits": extraits,
                "source": f"© VIDAL, livraison {meta.get('vidal_livraison')} ({meta.get('vidal_date')})",
                "sans_fiche": [pid for pid in ids if pid in connus and any(g not in fiches_ for g in connus[pid][1])],
                "inconnus": [pid for pid in ids if pid not in connus], "avertissement": AVERTISSEMENT}

    @app.post("/v1/axone", dependencies=[Depends(cle)])
    def axone_tour(demande: DemandeAxone) -> dict:
        """Un tour de conversation avec Axone, limité aux fiches VIDAL des médicaments de l'ordonnance et de ceux
        nommés dans la conversation. Chaque phrase de contenu cite ses extraits et est vérifiée contre eux.
        Rien n'est conservé ni journalisé ; seuls les textes de la conversation et les passages partent chez Claude."""
        if config.fiches is None:
            raise HTTPException(status_code=503, detail="fiches VIDAL non installées sur le serveur")
        messages = [m.model_dump() for m in demande.messages]
        ids = list(dict.fromkeys(demande.produits))
        c = _lecture(config.analyse)
        try:
            ordonnance = [Medicament(marque, tuple(int(g) for g in (gr or "").split()), "ordonnance")
                          for _, marque, gr in sorted(c.execute(
                              f"SELECT id, marque, groupes FROM produit WHERE id IN ({','.join('?' * len(ids))})", ids),
                              key=lambda r: ids.index(r[0]))] if ids else []
        finally:
            c.close()
        medicaments = perimetre(messages, ordonnance, detecteur(config.analyse))
        tous = sorted({g for m in medicaments for g in m.groupes})
        f = _lecture(config.fiches)
        try:
            meta = dict(f.execute("SELECT cle, valeur FROM meta"))
            fiches_ = {g: (t, rv) for g, t, rv in f.execute(
                f"SELECT groupe, titre, revise_le FROM fiche WHERE groupe IN ({','.join('?' * len(tous))})",
                tous)} if tous else {}
        finally:
            f.close()
        noms: dict[int, list[str]] = {}
        for m in medicaments:
            for g in m.groupes:
                if g in fiches_ and m.nom not in noms.setdefault(g, []):
                    noms[g].append(m.nom)
        r = (rechercher_passages(config.fiches, list(fiches_), requete(messages), encodeur, limite=16,
                                 seuil=config.embedding_seuil) if fiches_ else None)
        passages = r.passages if r else []
        if axone is not None:
            rep = axone.repondre(messages, passages, noms, [m.nom for m in medicaments])
        else:
            rep = ReponseAxone(passages[:8], [], "recherche")
        extraits = [{"groupe": p.groupe, "fiche": fiches_[p.groupe][0], "medicaments": noms[p.groupe],
                     "rubrique": p.rubrique, "rubrique_titre": p.contexte.split(" > ")[0], "contexte": p.contexte,
                     "texte": p.texte, "niveau": p.niveau, "citation": citation(p.groupe, fiches_[p.groupe][1])}
                    for p in rep.passages]
        reponse = [{"texte": p.texte, "sources": p.sources} for p in rep.reponse]
        return {"reponse": reponse, "extraits": extraits, "selection": rep.selection, "retirees": rep.retirees,
                "mode": r.mode if r else "mots-clés", "incertain": not reponse and not extraits,
                "medicaments": [{"nom": m.nom, "origine": m.origine, "fiche": any(g in fiches_ for g in m.groupes)}
                                for m in medicaments],
                "source": f"© VIDAL, livraison {meta.get('vidal_livraison')} ({meta.get('vidal_date')})",
                "avertissement": AVERTISSEMENT}

    @app.post("/v1/conseils", dependencies=[Depends(cle)])
    def conseils(demande: DemandeConseils) -> dict:
        """Conseils au patient par produit, rédigés à l'avance à partir des fiches VIDAL, avec leurs passages.
        Démonstration : conseils « à valider » servis (SYNAPSE_CONSEILS_NON_VALIDES), signalés dans la réponse."""
        if config.conseils is None or not config.conseils.exists():
            raise HTTPException(status_code=503, detail="conseils non installés sur le serveur")
        ids = list(dict.fromkeys(demande.produits))
        a = _lecture(config.analyse)
        try:
            connus = {pid: (marque, [int(g) for g in (gr or "").split()]) for pid, marque, gr in a.execute(
                f"SELECT id, marque, groupes FROM produit WHERE id IN ({','.join('?' * len(ids))})", ids)}
        finally:
            a.close()
        statuts = ("valide", "a_valider") if config.conseils_non_valides else ("valide",)
        c = _lecture(config.conseils)
        try:
            meta = dict(c.execute("SELECT cle, valeur FROM meta"))
            revises = dict(c.execute("SELECT groupe, revise_le FROM groupe"))
            produits, a_valider = [], False
            for pid in ids:
                if pid not in connus:
                    continue
                marque, groupes = connus[pid]
                vus, liste = set(), []
                for g in groupes:
                    for cid, theme, fr, ar, statut in c.execute(
                            "SELECT id, theme, texte_fr, texte_ar, statut FROM conseil WHERE groupe = ? AND statut IN "
                            f"({','.join('?' * len(statuts))}) ORDER BY ordre", (g, *statuts)):
                        if (theme, fr) in vus:
                            continue
                        vus.add((theme, fr))
                        a_valider |= statut != "valide"
                        sources = [{"groupe": g, "rubrique": r, "contexte": ctx, "texte": tx,
                                    "citation": citation(g, revises.get(g))}
                                   for r, ctx, tx in c.execute("SELECT rubrique, contexte, texte FROM conseil_source "
                                                               "WHERE conseil = ? ORDER BY ordre", (cid,))]
                        liste.append({"theme": theme, "texte_fr": fr, "texte_ar": ar, "statut": statut,
                                      "sources": sources})
                produits.append({"id": pid, "marque": marque, "conseils": liste, "sans_conseil": not liste})
        finally:
            c.close()
        return {"produits": produits, "inconnus": [pid for pid in ids if pid not in connus],
                "a_valider": a_valider,
                "source": f"© VIDAL, livraison {meta.get('vidal_livraison')} ({meta.get('vidal_date')})",
                "avertissement": AVERTISSEMENT}

    @app.post("/v1/effets", dependencies=[Depends(cle)])
    def effets(demande: DemandeEffets) -> dict:
        """Effets indésirables VIDAL des produits, par appareil, avec la fréquence citée pour chaque produit."""
        try:
            e = effets_vidal(config.analyse, demande.produits)
        except LookupError as x:
            raise HTTPException(status_code=503, detail=str(x)) from x
        return {"produits": e.produits, "appareils": e.appareils, "frequences": e.frequences,
                "inconnus": e.inconnus, "source": e.source, "avertissement": AVERTISSEMENT}

    @app.post("/v1/analyse", dependencies=[Depends(cle)], response_model=AnalyseOut)
    def analyse(demande: DemandeAnalyse) -> AnalyseOut:
        a = analyser(config.analyse, demande.produits)
        return AnalyseOut(
            source=a.source,
            alertes=[AlerteOut(produit_a=ProduitRef(id=al.produit_a, marque=al.marque_a),
                               produit_b=ProduitRef(id=al.produit_b, marque=al.marque_b), gravite=al.gravite,
                               libelle=al.libelle, risque=al.risque, conduite=al.conduite, classes=al.classes,
                               liaison_a_verifier=al.liaison_a_verifier, source=al.source) for al in a.alertes],
            non_verifiables=[NonVerifiableOut(id=n.produit, marque=n.marque, couverture=n.couverture,
                                              manquants=n.manquants) for n in a.non_verifiables],
            inconnus=a.inconnus)

    return app


def depuis_environnement() -> FastAPI:
    return creer_app(lire_config())
