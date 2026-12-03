"""Points d'accès de l'API (préfixe /v1). Lancement :

    SYNAPSE_NOMENCLATURE=… SYNAPSE_ANALYSE=… SYNAPSE_API_CLES=… \
    uv run --project backend uvicorn --factory synapse_api.app:depuis_environnement --host 127.0.0.1 --port 8100
"""
from __future__ import annotations

import hmac
import json
import sqlite3

from fastapi import Depends, FastAPI, Header, HTTPException, Query
from pydantic import BaseModel, Field

from synapse_admin.search import search
from synapse_admin.vidal_analyse import analyser

from .config import Config, lire_config

AVERTISSEMENT = "Outil d'aide à la dispensation : la décision reste au pharmacien."


class DemandeAnalyse(BaseModel):
    produits: list[str] = Field(min_length=2, max_length=30, description="Identifiants de produits de la nomenclature")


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
    date = "/".join(reversed(revise_le.split("-"))) if revise_le else "inconnue"
    return f"© VIDAL — fiche VMP {groupe}, révision du {date}"


def _lecture(path) -> sqlite3.Connection:
    return sqlite3.connect(f"file:{path}?mode=ro", uri=True)


def creer_app(config: Config) -> FastAPI:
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
