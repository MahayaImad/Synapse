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


def lire_config() -> Config:
    manque = [v for v in ("SYNAPSE_NOMENCLATURE", "SYNAPSE_ANALYSE") if not os.environ.get(v)]
    if manque:
        raise ConfigInvalide(f"variables manquantes : {', '.join(manque)}")
    cles = tuple(c.strip() for c in os.environ.get("SYNAPSE_API_CLES", "").split(",") if c.strip())
    sans_cle = os.environ.get("SYNAPSE_API_SANS_CLE") == "1"
    if not cles and not sans_cle:
        raise ConfigInvalide("aucune clé d'accès : définir SYNAPSE_API_CLES (ou SYNAPSE_API_SANS_CLE=1 en développement)")
    fiches = os.environ.get("SYNAPSE_FICHES")
    return Config(Path(os.environ["SYNAPSE_NOMENCLATURE"]), Path(os.environ["SYNAPSE_ANALYSE"]), cles, sans_cle,
                  Path(fiches) if fiches else None)
