import 'package:flutter/material.dart';

import '../../data/api_client.dart';
import '../../data/api_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../api_messages.dart';
import '../theme.dart';

/// Adresse et clé du serveur d'analyse. La clé saisie part au Keystore et n'est jamais réaffichée.
class ServerCard extends StatefulWidget {
  const ServerCard({super.key});

  @override
  State<ServerCard> createState() => _ServerCardState();
}

class _ServerCardState extends State<ServerCard> {
  final _url = TextEditingController();
  final _key = TextEditingController();
  bool _initialized = false;
  bool _busy = false;
  String? _urlError;

  /// Résultat du dernier test : message et succès.
  (String, bool)? _result;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _url.text = Services.of(context).api.address;
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  /// Enregistre la saisie ; faux si l'adresse est refusée.
  Future<bool> _store() async {
    final api = Services.of(context).api;
    final l = AppLocalizations.of(context);
    final error = _url.text.trim().isEmpty ? null : ApiSettings.addressError(_url.text);
    if (error != null) {
      setState(() {
        _urlError = error == AddressError.httpPublic ? l.serverAddressHttpPublic : l.serverAddressInvalid;
        _result = null;
      });
      return false;
    }
    await api.setAddress(_url.text);
    if (_key.text.trim().isNotEmpty) await api.setKey(_key.text);
    _key.clear();
    if (mounted) {
      setState(() {
        _urlError = null;
        _url.text = api.address;
      });
    }
    return true;
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context);
    setState(() => _result = null);
    if (await _store()) messenger.showSnackBar(SnackBar(content: Text(l.serverSaved)));
  }

  Future<void> _deleteKey() async {
    final api = Services.of(context).api;
    await api.setKey('');
    if (mounted) setState(() => _result = null);
  }

  Future<void> _test() async {
    final client = Services.of(context).apiClient;
    final l = AppLocalizations.of(context);
    if (!await _store()) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    (String, bool) result;
    try {
      final v = await client.testConnection();
      result = (l.serverTestOk(v.nomenclature, v.vidalDate, v.vidalLivraison), true);
    } on ApiException catch (e) {
      result = (apiFailureMessage(l, e.failure), false);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final api = Services.of(context).api;
    final accents = theme.extension<AccentColors>()!;
    return ListenableBuilder(
      listenable: api,
      builder: (context, _) => Card(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l.serverTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              api.configured ? l.serverKeySaved : l.serverNotConfigured,
              style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('api-url'),
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: l.serverAddress,
                helperText: l.serverAddressHelp,
                helperMaxLines: 2,
                errorText: _urlError,
                errorMaxLines: 2,
                prefixIcon: const Icon(Icons.dns_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('api-key'),
              controller: _key,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: l.serverKey,
                helperText: api.hasKey ? l.serverKeyReplace : l.serverKeyHelp,
                helperMaxLines: 2,
                prefixIcon: const Icon(Icons.key_outlined),
              ),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 4,
              children: [
                if (api.hasKey) TextButton(onPressed: _busy ? null : _deleteKey, child: Text(l.serverDeleteKey)),
                TextButton(onPressed: _busy ? null : _save, child: Text(l.serverSave)),
                FilledButton.icon(
                  onPressed: _busy ? null : _test,
                  icon: _busy
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.wifi_tethering),
                  label: Text(l.serverTest),
                ),
              ],
            ),
            if (_result case (final message, final ok))
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 8, bottom: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(ok ? Icons.check_circle_outline : Icons.error_outline,
                        color: ok ? accents.vert : theme.colorScheme.error),
                    const SizedBox(width: 8),
                    Expanded(child: Text(message, style: theme.textTheme.bodyMedium)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
