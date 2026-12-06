"""Jeu d'essai : une image + un fichier YAML d'annotation par ordonnance.

data/ORD-001.jpg
data/ORD-001.yaml :
    type: manuscrite            # ou imprimee
    masques: [[0.0, 0.0, 1.0, 0.18]]   # zones à noircir (patient, médecin, cachet), fractions 0–1
    zone: [0.0, 0.18, 1.0, 0.85]       # optionnel : seule zone envoyée (lignes de médicaments)
    attendu:
      age: null
      poids: null
      lignes:
        - produit_id: "…"        # identifiant dans la nomenclature (ou null si absent de la nomenclature)
          marque: AUGMENTIN
          dosage: 1G/125MG
          forme: COMPRIME
          posologie: {dose_par_prise: 1, unite: cp, frequence: 2/j, duree: 7 j, voie: null}  # voie : seulement si écrite
          produits_acceptes: []      # optionnel : autres identifiants également justes
          incertain_accepte: false   # optionnel : true si l'ordonnance ne permet pas de trancher
          ecrit_en: marque           # ou dci : le médecin a écrit la DCI (nom commun)
          lu: "Augmentin 1g sachet"  # la ligne telle que le pharmacien la lit (mode --recherche, sans modèle)
        - ecrit_en: dci              # ligne en DCI : groupe attendu = code_dci + dosage (+ forme si écrite)
          marque: OMEPRAZOLE         # la DCI telle qu'écrite
          code_dci: 09 A 044
          dosage: 20MG
          forme: GELULE
"""
from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path

import yaml

IMAGE_EXT = (".jpg", ".jpeg", ".png", ".webp")


@dataclass
class Attendu:
    produit_id: str | None
    marque: str
    dosage: str | None
    forme: str | None
    posologie: dict
    # Plusieurs présentations également justes (ex. « SMECTA » sans arôme : fraise ou orange-vanille).
    acceptes: list[str] = field(default_factory=list)
    # L'ordonnance ne permet pas de trancher : « incertain » est alors la bonne réponse.
    incertain_accepte: bool = False
    # Écrit par le médecin en nom commercial (marque) ou en DCI : une DCI attend un groupe d'équivalents.
    ecrit_en: str = "marque"
    code_dci: str | None = None
    # La ligne telle que le pharmacien la lit : mesure de la recherche seule (banc.py --recherche).
    lu: str | None = None


@dataclass
class Ordonnance:
    id: str
    image_path: Path
    type: str  # imprimee | manuscrite
    masques: list[tuple[float, float, float, float]]
    zone: tuple[float, float, float, float] | None
    lignes: list[Attendu]
    age: str | None = None
    poids: str | None = None
    notes: str = ""
    extra: dict = field(default_factory=dict)

    @property
    def anonymisee(self) -> bool:
        """Au moins un masque ou une zone : condition minimale avant tout envoi hors du serveur local."""
        return bool(self.masques) or self.zone is not None


def _attendu(fichier: str, l: dict) -> Attendu:
    ecrit_en = l.get("ecrit_en") or "marque"
    if ecrit_en not in ("marque", "dci"):
        raise ValueError(f"{fichier} : ecrit_en doit valoir marque ou dci")
    if ecrit_en == "dci" and not l.get("code_dci"):
        raise ValueError(f"{fichier} : une ligne écrite en DCI demande son code_dci (groupe attendu)")
    lu = l.get("lu")
    return Attendu(l.get("produit_id"), l["marque"], l.get("dosage"), l.get("forme"), l.get("posologie") or {},
                   list(l.get("produits_acceptes") or []), bool(l.get("incertain_accepte")),
                   ecrit_en, l.get("code_dci"), str(lu) if lu is not None else None)


def load(folder: Path) -> list[Ordonnance]:
    folder = Path(folder)
    out = []
    for y in sorted(folder.glob("*.yaml")):
        meta = yaml.safe_load(y.read_text(encoding="utf-8")) or {}
        img = next((y.with_suffix(e) for e in IMAGE_EXT if y.with_suffix(e).exists()), None)
        if img is None:
            raise FileNotFoundError(f"image absente pour {y.name}")
        if meta.get("type") not in ("imprimee", "manuscrite"):
            raise ValueError(f"{y.name} : type doit valoir imprimee ou manuscrite")
        att = meta.get("attendu") or {}
        out.append(Ordonnance(
            id=y.stem,
            image_path=img,
            type=meta["type"],
            masques=[tuple(m) for m in meta.get("masques") or []],
            zone=tuple(meta["zone"]) if meta.get("zone") else None,
            lignes=[_attendu(y.name, l) for l in att.get("lignes") or []],
            age=att.get("age"),
            poids=att.get("poids"),
            notes=meta.get("notes", ""),
        ))
    return out
