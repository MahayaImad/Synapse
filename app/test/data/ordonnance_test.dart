import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/data/analyse.dart';
import 'package:synapse/data/api_client.dart';
import 'package:synapse/data/conseils.dart';
import 'package:synapse/data/effets.dart';
import 'package:synapse/data/ordonnance.dart';
import 'package:synapse/data/product.dart';

Product produit(String id) => Product(
      id: id,
      marque: 'MARQUE $id',
      dci: 'DCI',
      codeDci: '01 A 001',
      forme: 'COMP.',
      dosage: '10MG',
      conditionnement: 'B/30',
      liste: null,
      statut: ProductStatus.enVigueur,
      origine: null,
      dateRetrait: null,
      typeRetrait: null,
      motifRetrait: null,
      labo: 'LABO',
      pays: 'ALGERIE',
      type: null,
      hopital: false,
      officine: true,
      nEnregistrement: '001/01 A 001/26',
    );

ResultatAnalyse resultat(String source) =>
    ResultatAnalyse(source: source, alertes: const [], nonVerifiables: const [], inconnus: const [], avertissement: '');

/// Serveur simulé : chaque appel attend qu'on le termine.
class FauxServeur {
  final appels = <(List<String>, Completer<ResultatAnalyse>)>[];

  Future<ResultatAnalyse> call(List<String> ids) {
    final c = Completer<ResultatAnalyse>();
    appels.add((ids, c));
    return c.future;
  }
}

ResultatEffets effets(String source) => ResultatEffets(
    produits: const [], appareils: const [], frequences: const [], inconnus: const [], source: source, avertissement: '');

/// Serveur d'effets simulé : chaque appel attend qu'on le termine.
class FauxEffets {
  final appels = <(List<String>, Completer<ResultatEffets>)>[];

  Future<ResultatEffets> call(List<String> ids) {
    final c = Completer<ResultatEffets>();
    appels.add((ids, c));
    return c.future;
  }
}

void main() {
  late FauxServeur serveur;
  late FauxEffets serveurEffets;
  late Ordonnance o;
  setUp(() {
    serveur = FauxServeur();
    serveurEffets = FauxEffets();
    o = Ordonnance(serveur.call, effets: serveurEffets.call);
  });
  tearDown(() => o.dispose());

  group('produits', () {
    test('ajout, doublon refusé', () {
      expect(o.ajouter(produit('a')), AjoutResultat.ajoute);
      expect(o.ajouter(produit('a')), AjoutResultat.dejaPresent);
      expect(o.produits.map((p) => p.id), ['a']);
      expect(o.contient('a'), isTrue);
      expect(o.contient('b'), isFalse);
    });

    test('30 produits au plus', () {
      for (var i = 0; i < Ordonnance.maximum; i++) {
        expect(o.ajouter(produit('p$i')), AjoutResultat.ajoute);
      }
      expect(o.ajouter(produit('x')), AjoutResultat.complete);
      expect(o.produits, hasLength(30));
    });

    test('liste non modifiable de l\'extérieur', () {
      o.ajouter(produit('a'));
      expect(() => o.produits.add(produit('b')), throwsUnsupportedError);
    });

    test('retrait puis annulation : même place', () {
      for (final id in ['a', 'b', 'c']) {
        o.ajouter(produit(id));
      }
      final r = o.retirer('b')!;
      expect(o.produits.map((p) => p.id), ['a', 'c']);
      o.annuler(r);
      expect(o.produits.map((p) => p.id), ['a', 'b', 'c']);
      expect(o.retirer('zzz'), isNull);
    });

    test('annulation sans effet si le produit est revenu entre-temps', () {
      o.ajouter(produit('a'));
      final r = o.retirer('a')!;
      o.ajouter(produit('a'));
      o.annuler(r);
      expect(o.produits.map((p) => p.id), ['a']);
    });

    test('vider', () {
      o.ajouter(produit('a'));
      o.ajouter(produit('b'));
      o.vider();
      expect(o.produits, isEmpty);
      expect(o.analyse, isA<AnalyseInactive>());
    });

    test('notifie à chaque changement', () {
      var n = 0;
      o.addListener(() => n++);
      o.ajouter(produit('a'));
      o.ajouter(produit('a')); // doublon : rien ne change
      o.retirer('a');
      expect(n, 2);
    });
  });

  group('analyse', () {
    test('moins de 2 produits : pas d\'analyse', () {
      o.ajouter(produit('a'));
      expect(o.analyse, isA<AnalyseInactive>());
      expect(serveur.appels, isEmpty);
    });

    test('relancée à chaque changement, avec les identifiants seulement', () async {
      o.ajouter(produit('a'));
      o.ajouter(produit('b'));
      expect(o.analyse, isA<AnalyseEnCours>());
      expect(serveur.appels.single.$1, ['a', 'b']);
      serveur.appels.single.$2.complete(resultat('r1'));
      await pumpEventQueue();
      expect((o.analyse as AnalyseTerminee).resultat.source, 'r1');
      o.ajouter(produit('c'));
      expect(serveur.appels.last.$1, ['a', 'b', 'c']);
      o.retirer('a');
      expect(serveur.appels.last.$1, ['b', 'c']);
      o.retirer('b');
      expect(o.analyse, isA<AnalyseInactive>());
      expect(serveur.appels, hasLength(3));
    });

    test('résultat périmé ignoré (réponse lente d\'une liste précédente)', () async {
      o.ajouter(produit('a'));
      o.ajouter(produit('b'));
      o.ajouter(produit('c'));
      final (ancien, recent) = (serveur.appels[0].$2, serveur.appels[1].$2);
      recent.complete(resultat('abc'));
      await pumpEventQueue();
      ancien.complete(resultat('ab'));
      await pumpEventQueue();
      expect((o.analyse as AnalyseTerminee).resultat.source, 'abc');
    });

    test('résultat arrivé après « vider » ignoré', () async {
      o.ajouter(produit('a'));
      o.ajouter(produit('b'));
      o.vider();
      serveur.appels.single.$2.complete(resultat('ab'));
      await pumpEventQueue();
      expect(o.analyse, isA<AnalyseInactive>());
    });

    test('échec : erreur typée, puis « Réessayer »', () async {
      o.ajouter(produit('a'));
      o.ajouter(produit('b'));
      serveur.appels.single.$2.completeError(const ApiException(ApiFailure.unreachable));
      await pumpEventQueue();
      expect((o.analyse as AnalyseEchec).echec, ApiFailure.unreachable);
      o.reanalyser();
      expect(o.analyse, isA<AnalyseEnCours>());
      serveur.appels.last.$2.complete(resultat('ok'));
      await pumpEventQueue();
      expect(o.analyse, isA<AnalyseTerminee>());
    });

    test('erreur inattendue : jamais bloqué « en cours »', () async {
      o.ajouter(produit('a'));
      o.ajouter(produit('b'));
      serveur.appels.single.$2.completeError(StateError('bug'));
      await pumpEventQueue();
      expect((o.analyse as AnalyseEchec).echec, ApiFailure.invalidResponse);
    });

    test('après dispose : réponse ignorée sans erreur', () async {
      final o2 = Ordonnance(serveur.call);
      o2.ajouter(produit('a'));
      o2.ajouter(produit('b'));
      o2.dispose();
      serveur.appels.last.$2.complete(resultat('x'));
      await pumpEventQueue();
    });
  });

  group('effets indésirables', () {
    test('chargés seulement à la demande (onglet ouvert), dès 1 produit', () async {
      o.ajouter(produit('a'));
      expect(serveurEffets.appels, isEmpty);
      expect(o.effets, isA<EffetsAttente>());
      o.suivreEffets();
      expect(o.effets, isA<EffetsEnCours>());
      expect(serveurEffets.appels.single.$1, ['a']);
      o.suivreEffets(); // déjà en cours : pas de nouvel appel
      expect(serveurEffets.appels, hasLength(1));
      serveurEffets.appels.single.$2.complete(effets('e1'));
      await pumpEventQueue();
      expect((o.effets as EffetsTermines).resultat.source, 'e1');
      o.suivreEffets(); // déjà à jour
      expect(serveurEffets.appels, hasLength(1));
    });

    test('une fois suivis, relancés à chaque changement ; réponse périmée ignorée', () async {
      o.ajouter(produit('a'));
      o.suivreEffets();
      o.ajouter(produit('b'));
      expect(serveurEffets.appels.last.$1, ['a', 'b']);
      serveurEffets.appels.last.$2.complete(effets('ab'));
      await pumpEventQueue();
      serveurEffets.appels.first.$2.complete(effets('a'));
      await pumpEventQueue();
      expect((o.effets as EffetsTermines).resultat.source, 'ab');
      o.vider();
      expect(o.effets, isA<EffetsAttente>());
      expect(serveurEffets.appels, hasLength(2));
    });

    test('échec typé puis « Réessayer »', () async {
      o.ajouter(produit('a'));
      o.suivreEffets();
      serveurEffets.appels.single.$2.completeError(const ApiException(ApiFailure.server, 'HTTP 503'));
      await pumpEventQueue();
      expect((o.effets as EffetsEchec).echec, ApiFailure.server);
      o.rechargerEffets();
      expect(o.effets, isA<EffetsEnCours>());
      serveurEffets.appels.last.$2.completeError(StateError('bug'));
      await pumpEventQueue();
      expect((o.effets as EffetsEchec).echec, ApiFailure.invalidResponse);
    });

    test('sans fonction d\'effets : jamais chargés', () {
      final o2 = Ordonnance(serveur.call);
      o2.ajouter(produit('a'));
      o2.suivreEffets();
      expect(o2.effets, isA<EffetsAttente>());
      o2.dispose();
    });
  });

  group('conseils', () {
    late List<(List<String>, Completer<ResultatConseils>)> appels;
    late Ordonnance oc;
    ResultatConseils vide(String s) =>
        ResultatConseils(produits: const [], inconnus: const [], aValider: false, source: s, avertissement: '');

    setUp(() {
      appels = [];
      oc = Ordonnance(serveur.call, conseils: (ids) {
        final c = Completer<ResultatConseils>();
        appels.add((ids, c));
        return c.future;
      });
    });
    tearDown(() => oc.dispose());

    test('chargés à l\'ouverture de l\'onglet, puis à chaque changement ; réponse périmée ignorée', () async {
      oc.ajouter(produit('a'));
      expect(appels, isEmpty);
      expect(oc.conseils, isA<ChargementAttente<ResultatConseils>>());
      oc.suivreConseils();
      expect(oc.conseils, isA<ChargementEnCours<ResultatConseils>>());
      oc.suivreConseils();
      expect(appels, hasLength(1));
      oc.ajouter(produit('b'));
      expect(appels.last.$1, ['a', 'b']);
      appels.last.$2.complete(vide('ab'));
      await pumpEventQueue();
      appels.first.$2.complete(vide('a'));
      await pumpEventQueue();
      expect((oc.conseils as ChargementTermine<ResultatConseils>).resultat.source, 'ab');
      oc.vider();
      expect(oc.conseils, isA<ChargementAttente<ResultatConseils>>());
    });

    test('échec typé puis « Réessayer »', () async {
      oc.ajouter(produit('a'));
      oc.suivreConseils();
      appels.single.$2.completeError(const ApiException(ApiFailure.server, 'HTTP 503'));
      await pumpEventQueue();
      expect((oc.conseils as ChargementEchec<ResultatConseils>).echec, ApiFailure.server);
      oc.rechargerConseils();
      expect(oc.conseils, isA<ChargementEnCours<ResultatConseils>>());
    });
  });
}
