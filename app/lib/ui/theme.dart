import 'package:flutter/material.dart';

import '../data/gravite.dart';

export '../data/gravite.dart';

/// Palette décidée le 2026-12-03 (PRODUCT.md § Brand Commitments, maquettes `docs/maquettes/`).
abstract final class SynapsePalette {
  static const acier = Color(0xFF355872); // bandeau, bouton principal, onglet actif, liens
  static const acierFonce = Color(0xFF284459);
  /// Contour des champs. `#7AAACE` des maquettes remplacé le 2026-12-03 : 2,5:1 sur blanc, sous le 3:1 exigé.
  static const bleuMoyen = Color(0xFF6494BA);
  static const bleuCiel = Color(0xFF9CD5FF); // boutons « + », pastilles, onglet actif de la barre
  static const fond = Color(0xFFF7F8F0);
  static const texte = Color(0xFF17293A);
  static const texteSecondaire = Color(0xFF4A5A68);
  static const separateur = Color(0xFFDCE6EC);
}


/// Ton d'un niveau de gravité : pastille avec sigle, bandeau clair avec texte foncé.
@immutable
class SeverityTone {
  const SeverityTone({required this.pastille, required this.surPastille, required this.fond, required this.texte});

  final Color pastille;
  final Color surPastille;
  final Color fond;
  final Color texte;

  static SeverityTone lerp(SeverityTone a, SeverityTone b, double t) => SeverityTone(
        pastille: Color.lerp(a.pastille, b.pastille, t)!,
        surPastille: Color.lerp(a.surPastille, b.surPastille, t)!,
        fond: Color.lerp(a.fond, b.fond, t)!,
        texte: Color.lerp(a.texte, b.texte, t)!,
      );
}

/// Couleurs réservées au risque : jamais décoratives, toujours accompagnées du sigle ou du libellé.
@immutable
class SeverityColors extends ThemeExtension<SeverityColors> {
  const SeverityColors({required this.ci, required this.ad, required this.pe, required this.apc});

  static const _blanc = Color(0xFFFFFFFF);

  static const light = SeverityColors(
    ci: SeverityTone(pastille: Color(0xFFB42318), surPastille: _blanc, fond: Color(0xFFFBE4E4), texte: Color(0xFF8E1B1B)),
    ad: SeverityTone(pastille: Color(0xFFA8320A), surPastille: _blanc, fond: Color(0xFFFDE7D9), texte: Color(0xFF7C2D12)),
    pe: SeverityTone(pastille: Color(0xFF8A5A00), surPastille: _blanc, fond: Color(0xFFFCEFD2), texte: Color(0xFF6E4700)),
    apc: SeverityTone(pastille: Color(0xFF5F6368), surPastille: _blanc, fond: Color(0xFFECEDEE), texte: Color(0xFF3C4043)),
  );

  static const dark = SeverityColors(
    ci: SeverityTone(pastille: Color(0xFFB42318), surPastille: _blanc, fond: Color(0xFF4A1F1F), texte: Color(0xFFFFD9D6)),
    ad: SeverityTone(pastille: Color(0xFFA8320A), surPastille: _blanc, fond: Color(0xFF4A2A17), texte: Color(0xFFFFD8C2)),
    pe: SeverityTone(pastille: Color(0xFF8A5A00), surPastille: _blanc, fond: Color(0xFF3F3214), texte: Color(0xFFF8DFA6)),
    apc: SeverityTone(pastille: Color(0xFF5F6368), surPastille: _blanc, fond: Color(0xFF33373B), texte: Color(0xFFDADCE0)),
  );

  final SeverityTone ci;
  final SeverityTone ad;
  final SeverityTone pe;
  final SeverityTone apc;

  SeverityTone of(Gravite g) => switch (g) { Gravite.ci => ci, Gravite.ad => ad, Gravite.pe => pe, Gravite.apc => apc };

  @override
  SeverityColors copyWith({SeverityTone? ci, SeverityTone? ad, SeverityTone? pe, SeverityTone? apc}) =>
      SeverityColors(ci: ci ?? this.ci, ad: ad ?? this.ad, pe: pe ?? this.pe, apc: apc ?? this.apc);

  @override
  SeverityColors lerp(SeverityColors? other, double t) => other == null
      ? this
      : SeverityColors(
          ci: SeverityTone.lerp(ci, other.ci, t),
          ad: SeverityTone.lerp(ad, other.ad, t),
          pe: SeverityTone.lerp(pe, other.pe, t),
          apc: SeverityTone.lerp(apc, other.apc, t),
        );
}

/// Couleurs vives d'accent (tuiles de l'accueil, catégories, icônes d'information), jamais pour un risque.
@immutable
class AccentColors extends ThemeExtension<AccentColors> {
  const AccentColors({required this.bleu, required this.turquoise, required this.violet, required this.vert,
      required this.cyan, required this.surAccent});

  /// Turquoise `#00A896` des maquettes foncée d'un cran (`#00A391`) : icône blanche à 3,2:1 au lieu de 2,98:1.
  static const standard = AccentColors(
    bleu: Color(0xFF2F80ED),
    turquoise: Color(0xFF00A391),
    violet: Color(0xFF7C5CFF),
    vert: Color(0xFF2E9E4F),
    cyan: Color(0xFF0891B2),
    surAccent: Color(0xFFFFFFFF),
  );

  final Color bleu;
  final Color turquoise;
  final Color violet;
  final Color vert;
  final Color cyan;

  /// Icônes (et textes en gros caractères gras seulement) posés sur un accent.
  final Color surAccent;

  List<Color> get tous => [bleu, turquoise, violet, vert, cyan];

  @override
  AccentColors copyWith({Color? bleu, Color? turquoise, Color? violet, Color? vert, Color? cyan, Color? surAccent}) =>
      AccentColors(
        bleu: bleu ?? this.bleu,
        turquoise: turquoise ?? this.turquoise,
        violet: violet ?? this.violet,
        vert: vert ?? this.vert,
        cyan: cyan ?? this.cyan,
        surAccent: surAccent ?? this.surAccent,
      );

  @override
  AccentColors lerp(AccentColors? other, double t) => other == null
      ? this
      : AccentColors(
          bleu: Color.lerp(bleu, other.bleu, t)!,
          turquoise: Color.lerp(turquoise, other.turquoise, t)!,
          violet: Color.lerp(violet, other.violet, t)!,
          vert: Color.lerp(vert, other.vert, t)!,
          cyan: Color.lerp(cyan, other.cyan, t)!,
          surAccent: Color.lerp(surAccent, other.surAccent, t)!,
        );
}

/// Bandeau du haut et barre de navigation du bas.
@immutable
class ChromeColors extends ThemeExtension<ChromeColors> {
  const ChromeColors({required this.header, required this.onHeader, required this.navIndicator, required this.onNavIndicator,
      required this.headerFieldBorder, required this.headerFocus});

  static const light = ChromeColors(
      header: SynapsePalette.acier,
      onHeader: Color(0xFFFFFFFF),
      navIndicator: SynapsePalette.bleuCiel,
      onNavIndicator: SynapsePalette.texte,
      headerFieldBorder: Color(0xFFFFFFFF),
      headerFocus: SynapsePalette.bleuCiel);
  static const dark = ChromeColors(
      header: Color(0xFF1E3242),
      onHeader: Color(0xFFFFFFFF),
      navIndicator: Color(0xFF2C4A63),
      onNavIndicator: Color(0xFFE3EEF6),
      headerFieldBorder: SynapsePalette.bleuMoyen,
      headerFocus: SynapsePalette.bleuCiel);

  final Color header;
  final Color onHeader;
  final Color navIndicator;
  final Color onNavIndicator;

  /// Contour au repos d'un champ posé sur le bandeau (≥ 3:1 avec le bandeau).
  final Color headerFieldBorder;

  /// Anneau de focus d'un champ posé sur le bandeau (≥ 3:1 avec le bandeau).
  final Color headerFocus;

  @override
  ChromeColors copyWith({Color? header, Color? onHeader, Color? navIndicator, Color? onNavIndicator, Color? headerFieldBorder,
          Color? headerFocus}) =>
      ChromeColors(
        header: header ?? this.header,
        onHeader: onHeader ?? this.onHeader,
        navIndicator: navIndicator ?? this.navIndicator,
        onNavIndicator: onNavIndicator ?? this.onNavIndicator,
        headerFieldBorder: headerFieldBorder ?? this.headerFieldBorder,
        headerFocus: headerFocus ?? this.headerFocus,
      );

  @override
  ChromeColors lerp(ChromeColors? other, double t) => other == null
      ? this
      : ChromeColors(
          header: Color.lerp(header, other.header, t)!,
          onHeader: Color.lerp(onHeader, other.onHeader, t)!,
          navIndicator: Color.lerp(navIndicator, other.navIndicator, t)!,
          onNavIndicator: Color.lerp(onNavIndicator, other.onNavIndicator, t)!,
          headerFieldBorder: Color.lerp(headerFieldBorder, other.headerFieldBorder, t)!,
          headerFocus: Color.lerp(headerFocus, other.headerFocus, t)!,
        );
}

/// Statut « non renouvelé » : même ton que la précaution d'emploi, pour ne pas ajouter un 5ᵉ ambre.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({required this.warning, required this.onWarning, required this.warningContainer,
      required this.onWarningContainer});

  factory StatusColors.from(SeverityColors g) => StatusColors(
      warning: g.pe.pastille, onWarning: g.pe.surPastille, warningContainer: g.pe.fond, onWarningContainer: g.pe.texte);

  final Color warning;
  final Color onWarning;
  final Color warningContainer;
  final Color onWarningContainer;

  @override
  StatusColors copyWith({Color? warning, Color? onWarning, Color? warningContainer, Color? onWarningContainer}) =>
      StatusColors(
        warning: warning ?? this.warning,
        onWarning: onWarning ?? this.onWarning,
        warningContainer: warningContainer ?? this.warningContainer,
        onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      );

  @override
  StatusColors lerp(StatusColors? other, double t) => other == null
      ? this
      : StatusColors(
          warning: Color.lerp(warning, other.warning, t)!,
          onWarning: Color.lerp(onWarning, other.onWarning, t)!,
          warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
          onWarningContainer: Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
        );
}

/// Champs de saisie : fond blanc, contour bleu moyen (maquettes).
@immutable
class FieldColors extends ThemeExtension<FieldColors> {
  const FieldColors({required this.fill, required this.border});

  final Color fill;
  final Color border;

  @override
  FieldColors copyWith({Color? fill, Color? border}) => FieldColors(fill: fill ?? this.fill, border: border ?? this.border);

  @override
  FieldColors lerp(FieldColors? other, double t) => other == null
      ? this
      : FieldColors(fill: Color.lerp(fill, other.fill, t)!, border: Color.lerp(border, other.border, t)!);
}

/// Schéma Synapse : palette du 2026-12-03 en clair ; en sombre, dérivé (gris ardoise, actions bleu ciel).
ColorScheme fallbackScheme(Brightness brightness) {
  final base = ColorScheme.fromSeed(seedColor: SynapsePalette.acier, brightness: brightness);
  return brightness == Brightness.light
      ? base.copyWith(
          primary: SynapsePalette.acier,
          onPrimary: Colors.white,
          secondary: SynapsePalette.acierFonce,
          onSecondary: Colors.white,
          secondaryContainer: SynapsePalette.bleuCiel,
          onSecondaryContainer: SynapsePalette.texte,
          tertiary: const Color(0xFF0891B2),
          onTertiary: Colors.white,
          surface: SynapsePalette.fond,
          onSurface: SynapsePalette.texte,
          onSurfaceVariant: SynapsePalette.texteSecondaire,
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: const Color(0xFFFBFCF7),
          outline: SynapsePalette.bleuMoyen,
          outlineVariant: SynapsePalette.separateur,
          error: const Color(0xFFB42318),
          onError: Colors.white,
          errorContainer: const Color(0xFFFBE4E4),
          onErrorContainer: const Color(0xFF8E1B1B),
        )
      : base.copyWith(
          primary: SynapsePalette.bleuCiel,
          onPrimary: const Color(0xFF0F1E2A),
          secondaryContainer: const Color(0xFF2C4A63),
          onSecondaryContainer: const Color(0xFFE3EEF6),
          surface: const Color(0xFF1B1F25),
          onSurface: const Color(0xFFE3E6EB),
          onSurfaceVariant: const Color(0xFFAEB7C2),
          surfaceContainerLowest: const Color(0xFF262B33),
          surfaceContainerLow: const Color(0xFF222730),
          outline: const Color(0xFF4F7B9C),
          outlineVariant: const Color(0xFF353B45),
          errorContainer: const Color(0xFF4A1F1F),
          onErrorContainer: const Color(0xFFFFD9D6),
        );
}

ThemeData buildTheme(ColorScheme scheme) {
  final light = scheme.brightness == Brightness.light;
  final chrome = light ? ChromeColors.light : ChromeColors.dark;
  final field = FieldColors(fill: scheme.surfaceContainerLowest, border: scheme.outline);
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: 'Nunito', scaffoldBackgroundColor: scheme.surface);
  final text = base.textTheme.copyWith(
    titleLarge: base.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w800),
    titleMedium: base.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800),
    labelLarge: base.textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w800),
  );
  // Pilule sur une ligne ; sur plusieurs lignes (police agrandie), coins arrondis qui ne rognent pas le texte.
  const pill = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(28)));
  OutlineInputBorder contour(Color c, double w) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: c, width: w));
  return base.copyWith(
    textTheme: text,
    extensions: [
      StatusColors.from(light ? SeverityColors.light : SeverityColors.dark),
      light ? SeverityColors.light : SeverityColors.dark,
      AccentColors.standard,
      chrome,
      field,
    ],
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest,
      // Carte blanche à ombre douce ; pas de teinte de surface.
      elevation: light ? 1.5 : 0,
      shadowColor: const Color(0x33355872),
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsetsDirectional.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    // Bandeau bleu acier, titre blanc centré en Nunito 800.
    appBarTheme: AppBarTheme(
      centerTitle: true,
      backgroundColor: chrome.header,
      foregroundColor: chrome.onHeader,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      iconTheme: IconThemeData(color: chrome.onHeader),
      actionsIconTheme: IconThemeData(color: chrome.onHeader),
      titleTextStyle: text.titleLarge!.copyWith(color: chrome.onHeader, fontSize: 20),
    ),
    // Barre du bas : fond bleu acier, onglet actif bleu ciel.
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: chrome.header,
      surfaceTintColor: Colors.transparent,
      indicatorColor: chrome.navIndicator,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      height: 72,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith((s) =>
          IconThemeData(color: s.contains(WidgetState.selected) ? chrome.onNavIndicator : chrome.onHeader, size: 24)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => text.labelMedium!.copyWith(
          color: chrome.onHeader, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w700)),
    ),
    // Champs : fond blanc, contour bleu, arrondis ; contour épais en primaire au focus.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: field.fill,
      iconColor: scheme.primary,
      prefixIconColor: scheme.primary,
      hintStyle: text.bodyLarge!.copyWith(color: scheme.onSurfaceVariant),
      border: contour(field.border, 1),
      enabledBorder: contour(field.border, 1),
      focusedBorder: contour(scheme.primary, 2),
      errorBorder: contour(scheme.error, 1.5),
      focusedErrorBorder: contour(scheme.error, 2),
      contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: 16, vertical: 14),
    ),
    searchBarTheme: SearchBarThemeData(
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(field.fill),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      constraints: const BoxConstraints(minHeight: 52),
      shape: const WidgetStatePropertyAll(pill),
      side: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused)
          ? BorderSide(color: scheme.primary, width: 2)
          : BorderSide(color: field.border)),
      textStyle: WidgetStatePropertyAll(text.bodyLarge!.copyWith(color: scheme.onSurface)),
      hintStyle: WidgetStatePropertyAll(text.bodyLarge!.copyWith(color: scheme.onSurfaceVariant)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: pill,
        textStyle: text.labelLarge!.copyWith(fontSize: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: pill,
        side: BorderSide(color: scheme.primary, width: 1.5),
        textStyle: text.labelLarge!.copyWith(fontSize: 16),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: text.labelLarge),
    ),
    // Bouton « + » rond bleu ciel, icône seule (maquette C).
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.secondaryContainer,
      foregroundColor: scheme.onSecondaryContainer,
      elevation: 2,
      shape: const CircleBorder(),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: scheme.onSurface,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: scheme.primary,
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: scheme.outlineVariant,
      labelStyle: text.titleSmall!.copyWith(fontWeight: FontWeight.w800),
      unselectedLabelStyle: text.titleSmall!.copyWith(fontWeight: FontWeight.w700),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: light ? SynapsePalette.texte : const Color(0xFFE3E6EB),
      contentTextStyle: text.bodyLarge!.copyWith(color: light ? Colors.white : SynapsePalette.texte, fontWeight: FontWeight.w700),
      actionTextColor: light ? SynapsePalette.bleuCiel : SynapsePalette.acier,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    chipTheme: ChipThemeData(
      shape: pill,
      side: BorderSide(color: field.border),
      labelStyle: text.labelLarge!.copyWith(color: scheme.onSurface),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1, thickness: 1),
    listTileTheme: ListTileThemeData(minVerticalPadding: 8, iconColor: scheme.primary),
    iconTheme: IconThemeData(color: scheme.primary),
  );
}
