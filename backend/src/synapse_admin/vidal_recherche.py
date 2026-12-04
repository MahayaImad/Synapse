"""Recherche hybride dans les fiches VIDAL : plein texte (FTS5, BM25) + sens (vecteurs BGE-M3 locaux, via Ollama).

La recherche est toujours limitée aux groupes VIDAL des produits de l'ordonnance (quelques centaines de passages) :
les vecteurs de ces passages sont comparés directement à celui de la question, sans index approximatif.
Les deux classements sont fusionnés par rang réciproque (RRF). Le modèle ne fait que choisir quoi montrer : il ne
produit aucun texte ; si l'encodeur est absent ou en panne, la recherche continue en plein texte seul.
"""
from __future__ import annotations

import json
import math
import re
import sqlite3
import unicodedata
import urllib.error
import urllib.request
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Protocol

import numpy as np


class EncodeurIndisponible(RuntimeError):
    pass


class ModeleDifferent(RuntimeError):
    pass


class Encodeur(Protocol):
    modele: str

    def encoder(self, textes: list[str]) -> np.ndarray: ...   # (n, d), normés


class EncodeurOllama:
    """Encodeur servi par Ollama sur le serveur (`ollama pull bge-m3`) : rien ne sort de la machine."""

    def __init__(self, url: str = "http://127.0.0.1:11434", modele: str = "bge-m3", delai: float = 60.0):
        self.url, self.modele, self.delai = url.rstrip("/"), modele, delai

    def encoder(self, textes: list[str]) -> np.ndarray:
        req = urllib.request.Request(f"{self.url}/api/embed", method="POST",
                                     data=json.dumps({"model": self.modele, "input": textes}).encode(),
                                     headers={"Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=self.delai) as r:
                v = np.asarray(json.loads(r.read())["embeddings"], dtype=np.float32)
        except (urllib.error.URLError, OSError, KeyError, ValueError) as e:
            raise EncodeurIndisponible(f"encodeur {self.modele} injoignable ({self.url}) : {e}") from e
        if v.shape[0] != len(textes):
            raise EncodeurIndisponible("réponse de l'encodeur incomplète")
        return _normer(v)


def _normer(v: np.ndarray) -> np.ndarray:
    n = np.linalg.norm(v, axis=1, keepdims=True)
    return v / np.where(n == 0, 1, n)


def texte_a_encoder(contexte: str, texte: str) -> str:
    return f"{contexte} : {texte}" if contexte else texte


_VECTEURS = "CREATE TABLE IF NOT EXISTS vecteur (cle TEXT PRIMARY KEY, v BLOB) WITHOUT ROWID"


def _cle(contexte: str, texte: str) -> str:
    return f"{contexte}\n{texte}"


def calculer_vecteurs(fiches: Path, encodeur: Encodeur, lot: int = 32, refaire: bool = False,
                      progression: Callable[[int, int], None] | None = None) -> dict[str, int]:
    """Encode chaque couple (contexte, texte) distinct une seule fois ; reprend là où un calcul interrompu s'est arrêté."""
    c = sqlite3.connect(fiches)
    try:
        meta = dict(c.execute("SELECT cle, valeur FROM meta"))
        ancien = meta.get("vecteurs_modele")
        if ancien and ancien != encodeur.modele:
            if not refaire:
                raise ModeleDifferent(f"vecteurs déjà calculés avec {ancien} : relancer avec --refaire")
            c.execute("DROP TABLE IF EXISTS vecteur")
        c.execute(_VECTEURS)
        c.execute("INSERT OR REPLACE INTO meta VALUES ('vecteurs_modele', ?)", (encodeur.modele,))
        c.commit()
        a_faire = c.execute("SELECT DISTINCT contexte, texte FROM passage p WHERE NOT EXISTS "
                            "(SELECT 1 FROM vecteur v WHERE v.cle = p.contexte || char(10) || p.texte)").fetchall()
        for i in range(0, len(a_faire), lot):
            morceau = a_faire[i:i + lot]
            v = encodeur.encoder([texte_a_encoder(ctx, t) for ctx, t in morceau]).astype(np.float16)
            c.executemany("INSERT OR REPLACE INTO vecteur VALUES (?,?)",
                          [(_cle(ctx, t), v[j].tobytes()) for j, (ctx, t) in enumerate(morceau)])
            c.commit()
            if progression:
                progression(min(i + lot, len(a_faire)), len(a_faire))
        total = c.execute("SELECT count(*) FROM vecteur").fetchone()[0]
    finally:
        c.close()
    return {"nouveaux": len(a_faire), "total": total}


@dataclass
class Trouve:
    id: int
    groupe: int
    rubrique: str
    contexte: str
    texte: str
    niveau: str | None
    score: float


@dataclass
class Resultat:
    mode: str                  # hybride | mots-clés
    passages: list[Trouve]


_VIDES = {"a", "au", "aux", "avec", "ce", "ces", "cet", "cette", "ca", "dans", "de", "des", "du", "elle", "en", "est", "et", "il", "ils", "je", "la", "le", "les", "leur", "lui", "ma", "mais", "me", "mon", "ne", "ni", "nous", "on", "ou", "par", "pas", "peut", "peuvent", "pour", "qu", "que", "quel", "quelle", "quels", "qui", "sa", "se", "ses", "si", "son", "sur", "ta", "te", "ton", "tu", "un", "une", "vos", "votre", "vous", "y", "faut", "fait", "faire", "donner", "prendre", "est-ce", "quoi", "comment", "combien", "quand", "avoir", "etre", "sont", "deux", "trois", "medicament", "medicaments",
          "produit", "produits", "traitement", "patient", "patiente", "malade", "ordonnance"}

# Thème de la question → mots des titres VIDAL qui le traitent (règle fixe, aucun modèle). « Comment prendre ? » ne
# contient aucun mot des fiches : sans ce lien, la recherche ne trouverait pas la posologie. Texte sans accents.
THEMES: list[tuple[re.Pattern, tuple[str, ...]]] = [(re.compile(m), termes) for m, termes in [
    ((r"\bprendre\b|\bprise|\bdose|dosage|posolog|combien|par jour|\bfois\b|\bmatin|\bsoir|\brepas|a jeun|"
      r"administr|\bduree\b|اخذ|ياخذ|تناول|جرعه|جرعة"), ("posologie", "administration")),
    (r"enceinte|grossesse|\bprenatal|حامل|الحمل", ("grossesse",)),
    (r"allait|\bsein\b|رضاعه|الرضاعة|ترضع", ("allaitement",)),
    (r"\brein|renal|creatinin|dialys|كلى|كلي", ("renale", "creatinine")),
    (r"\bfoie\b|hepat|cirrho|كبد", ("hepatique",)),
    (r"enfant|pediatr|nourrisson|bebe|طفل|اطفال|رضيع", ("enfant",)),
    (r"effets? secondaire|indesirable|\btolera|جانبي", ("indesirables",)),
    (r"interaction|associer|ensemble|en meme temps|melanger|تداخل", ("interactions", "association")),
    (r"contre[- ]?indi|\binterdit|ممنوع", ("contre", "indication")),
    (r"conserv|frigo|refriger|temperature", ("conservation",)),
]]


def _themes(question: str) -> list[str]:
    q = _sans_accents(question)
    return [t for motif, termes in THEMES if motif.search(q) for t in termes]


def _sans_accents(s: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", s.lower()) if unicodedata.category(c) != "Mn")


def requete_fts(question: str) -> str | None:
    mots = [m for m in re.findall(r"\w+", _sans_accents(question)) if len(m) >= 3 and m not in _VIDES]
    return " OR ".join(f'"{m}"*' for m in dict.fromkeys(mots)) or None


def _termes(question: str) -> list[str]:
    mots = [m for m in re.findall(r"\w+", _sans_accents(question)) if len(m) >= 3 and m not in _VIDES]
    return list(dict.fromkeys([*mots, *_themes(question)]))


def _bm25(lignes: dict[int, tuple], question: str, profondeur: int, k1: float = 1.2, b: float = 0.75) -> list[int]:
    """BM25 sur les seuls passages des fiches de l'ordonnance (quelques centaines) : rapide même serveur chargé.
    Un mot de la question trouve aussi les mots qui commencent par lui (« créat » → « créatinine ») ;
    contexte et texte comptent ; accents ignorés."""
    termes = _termes(question)
    if not termes or not lignes:
        return []
    docs = {pid: re.findall(r"\w+", _sans_accents(f"{r[3]} {r[4]}")) for pid, r in lignes.items()}
    moyenne = sum(map(len, docs.values())) / len(docs) or 1
    tf = {pid: {t: sum(1 for m in mots if m.startswith(t)) for t in termes} for pid, mots in docs.items()}
    n = len(docs)
    df = {t: sum(1 for d in tf.values() if d[t]) for t in termes}
    idf = {t: math.log(1 + (n - df[t] + 0.5) / (df[t] + 0.5)) for t in termes}
    scores = {}
    for pid, f in tf.items():
        long_ = len(docs[pid])
        s = sum(idf[t] * f[t] * (k1 + 1) / (f[t] + k1 * (1 - b + b * long_ / moyenne)) for t in termes if f[t])
        if s > 0:
            scores[pid] = s
    return sorted(scores, key=lambda pid: (-scores[pid], pid))[:profondeur]


def _rrf(*classements: list[int], k: int = 60) -> dict[int, float]:
    score: dict[int, float] = {}
    for cl in classements:
        for rang, pid in enumerate(cl):
            score[pid] = score.get(pid, 0.0) + 1.0 / (k + rang + 1)
    return score


def rechercher(fiches: Path, groupes: list[int], question: str, encodeur: Encodeur | None, limite: int = 12,
               seuil: float = 0.5, profondeur: int = 50) -> Resultat:
    """Passages des fiches `groupes` les plus proches de la question ; liste vide = « incertain »."""
    groupes = sorted(set(groupes))
    if not groupes:
        return Resultat("mots-clés", [])
    marques = ",".join("?" * len(groupes))
    c = sqlite3.connect(f"file:{fiches}?mode=ro", uri=True)
    try:
        lignes = {r[0]: r for r in c.execute(
            f"SELECT id, groupe, rubrique, contexte, texte, niveau FROM passage WHERE groupe IN ({marques})", groupes)}
        mots = _bm25(lignes, question, profondeur)
        sens: list[int] = []
        hybride = False
        meta = dict(c.execute("SELECT cle, valeur FROM meta"))
        if encodeur is not None and meta.get("vecteurs_modele") == encodeur.modele:
            vecs = c.execute(f"SELECT p.id, v.v FROM passage p JOIN vecteur v ON v.cle = p.contexte || char(10) || p.texte "
                             f"WHERE p.groupe IN ({marques})", groupes).fetchall()
            if vecs:
                try:
                    qv = encodeur.encoder([question])[0].astype(np.float32)
                    hybride = True
                except EncodeurIndisponible:
                    qv = None
                if qv is not None:
                    m = np.stack([np.frombuffer(b, dtype=np.float16) for _, b in vecs]).astype(np.float32)
                    s = m @ qv
                    sens = [vecs[i][0] for i in np.argsort(-s)[:profondeur] if s[i] >= seuil]
    finally:
        c.close()
    score = _rrf(mots, sens)
    meilleurs = sorted(score, key=lambda pid: (-score[pid], pid))[:limite]
    return Resultat("hybride" if hybride else "mots-clés", [Trouve(*lignes[pid], score=score[pid]) for pid in meilleurs])
