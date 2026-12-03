/// Niveaux de gravité VIDAL affichés (40 CI, 30 AD, 20 PE, 10 APC).
enum Gravite { ci, ad, pe, apc }

/// Code VIDAL reçu du serveur → niveau ; code inconnu → null, affiché « incertain ».
Gravite? graviteDe(int code) => switch (code) {
      40 => Gravite.ci,
      30 => Gravite.ad,
      20 => Gravite.pe,
      10 => Gravite.apc,
      _ => null,
    };
