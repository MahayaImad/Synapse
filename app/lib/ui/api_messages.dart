import '../data/api_client.dart';
import '../l10n/app_localizations.dart';

/// Message affiché au pharmacien pour un échec d'appel à l'API (jamais la clé ni un détail technique).
String apiFailureMessage(AppLocalizations l, ApiFailure f) => switch (f) {
      ApiFailure.notConfigured => l.apiNotConfigured,
      ApiFailure.unreachable => l.apiUnreachable,
      ApiFailure.timeout => l.apiTimeout,
      ApiFailure.unauthorized => l.apiUnauthorized,
      ApiFailure.server => l.apiServer,
      ApiFailure.invalidResponse => l.apiInvalidResponse,
    };
