import 'package:flutter/material.dart';

import '../theme.dart';
import 'product_tile.dart' show tabular;

/// Ligne d'information : icône blanche dans un carré d'accent vif, libellé puis valeur (maquette C).
///
/// L'accent est décoratif (jamais un signal de risque) ; l'icône est exclue de la lecture d'écran.
class InfoRow extends StatelessWidget {
  const InfoRow(this.icon, this.label, this.value, {super.key, required this.accent, this.valueKey, this.numeric = false});

  final IconData icon;
  final String label;
  final String value;
  final Color accent;
  final Key? valueKey;
  /// Valeur codée ou chiffrée : chiffres tabulaires et sens gauche-à-droite imposé.
  final bool numeric;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onAccent = theme.extension<AccentColors>()!.surAccent;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8),
      child: MergeSemantics(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ExcludeSemantics(
            child: Container(
              width: 32,
              height: 32,
              margin: const EdgeInsetsDirectional.only(top: 2),
              decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 18, color: onAccent),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: theme.textTheme.labelMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              // Codes et numéros (code DCI, n° d'enregistrement, conditionnement) toujours lus de gauche à droite :
              // en arabe, l'algorithme bidi réordonnerait « 01 A 003 » en « A 003 01 ».
              Text(value, key: valueKey, textDirection: numeric ? TextDirection.ltr : null,
                  style: theme.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w700, fontFeatures: numeric ? tabular : null)),
            ]),
          ),
        ]),
      ),
    );
  }
}
