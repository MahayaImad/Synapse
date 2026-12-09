"""Configuration de l'API, lue dans l'environnement."""
from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path


class ConfigInvalide(Exception):
    pass


@dataclass(frozen=True)
class Config:
    nomenclature: Path            # publication SQLite de la nomenclature
    analyse: Path                 # fichier d'analyse VIDAL (synapse-admin vidal publier)
    cles: tuple[str, ...] = ()    # clés d'accès acceptées (en-tête X-Cle-API)
    sans_cle: bool = False        # développement seulement
    fiches: Path | None = None    # fiches VIDAL par groupe (synapse-admin vidal fiches), facultatif
    embedding_url: str | None = None   # Ollama local (recherche par le sens) ; absent : plein texte seul
    embedding_modele: str = "bge-m3"
    embedding_seuil: float = 0.5       # similarité cosinus minimale d'un passage retenu par le sens
    llm: str = "off"                   # off | claude : Claude choisit les passages pertinents (clé ANTHROPIC_API_KEY)
    llm_modele: str = "claude-opus-5-5"
    conseils: Path | None = None       # conseils au patient (synapse-admin vidal conseils), facultatif
    conseils_non_valides: bool = True  # démonstration : servir aussi les conseils « à valider »


def lire_config() -> Config:
    manque = [v for v in ("SYNAPSE_NOMENCLATURE", "SYNAPSE_ANALYSE") if not os.environ.get(v)]
    if manque:
        raise ConfigInvalide(f"variables manquantes : {', '.join(manque)}")
    cles = tuple(c.strip() for c in os.environ.get("SYNAPSE_API_CLES", "").split(",") if c.strip())
    sans_cle = os.environ.get("SYNAPSE_API_SANS_CLE") == "1"
    if not cles and not sans_cle:
        raise ConfigInvalide("aucune clé d'accès : définir SYNAPSE_API_CLES (ou SYNAPSE_API_SANS_CLE=1 en développement)")
    fiches = os.environ.get("SYNAPSE_FICHES")
    try:
        seuil = float(os.environ.get("SYNAPSE_EMBEDDING_SEUIL", "0.5"))
    except ValueError as e:
        raise ConfigInvalide("SYNAPSE_EMBEDDING_SEUIL doit être un nombre (ex. 0.5)") from e
    llm = (os.environ.get("SYNAPSE_LLM") or "off").strip().lower()
    if llm not in ("off", "claude"):
        raise ConfigInvalide("SYNAPSE_LLM doit valoir off ou claude")
    if llm == "claude" and not os.environ.get("ANTHROPIC_API_KEY"):
        raise ConfigInvalide("SYNAPSE_LLM=claude sans ANTHROPIC_API_KEY : ajouter la clé dans api.env (chmod 600)")
    return Config(Path(os.environ["SYNAPSE_NOMENCLATURE"]), Path(os.environ["SYNAPSE_ANALYSE"]), cles, sans_cle,
                  Path(fiches) if fiches else None, os.environ.get("SYNAPSE_EMBEDDING_URL") or None,
                  os.environ.get("SYNAPSE_EMBEDDING_MODELE") or "bge-m3", seuil, llm,
                  os.environ.get("SYNAPSE_LLM_MODELE") or "claude-opus-5-5",
                  Path(conseils) if (conseils := os.environ.get("SYNAPSE_CONSEILS")) else None,
                  os.environ.get("SYNAPSE_CONSEILS_NON_VALIDES", "1") != "0")
