import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hada_dent/app/theme.dart';
import 'package:hada_dent/core/auth/session.dart';
import 'package:hada_dent/core/content/local_search.dart';
import 'package:hada_dent/core/content/teeth.dart';
import 'package:hada_dent/core/db/entity_store.dart';
import 'package:hada_dent/core/drive/drive_api.dart';
import 'package:hada_dent/core/settings.dart';
import 'package:hada_dent/core/sync/backends.dart';
import 'package:hada_dent/core/util/doc_text.dart';
import 'package:hada_dent/features/calculators/calculators_screen.dart';
import 'package:hada_dent/features/endolimpro/protocols.dart';
import 'package:hada_dent/features/gamification/gamification.dart';
import 'package:hada_dent/features/instruments/instruments_logic.dart';
import 'package:hada_dent/features/materials/materials_logic.dart';
import 'package:hada_dent/features/mentor/mentor_screen.dart';
import 'package:hada_dent/features/odontogram/odontogram_logic.dart';
import 'package:hada_dent/features/organizer/organizer_logic.dart';
import 'package:hada_dent/features/scanner/list_parser.dart';
import 'package:hada_dent/features/simulations/scenarios.dart';
import 'package:hada_dent/features/study/bank.dart';
import 'package:hada_dent/features/study/srs.dart';
import 'package:material_ui/material_ui.dart';

Doc doc(String type, Map<String, dynamic> data, {String? id}) =>
    Doc(id: id ?? EntityStore.newId(), type: type, data: data, createdAt: DateTime.utc(2026), updatedAt: DateTime.utc(2026));

void main() {

  group('SM-2', () {
    test('intervalos 1, 6 y luego × facilidad', () {
      var s = const SrsState();
      s = review(s, 4);
      expect(s.intervalDays, 1);
      s = review(s, 4);
      expect(s.intervalDays, 6);
      s = review(s, 4);
      expect(s.intervalDays, 15);
      expect(s.ease, closeTo(2.5, 1e-9));
    });
    test('olvido reinicia repeticiones y la facilidad no baja de 1.3', () {
      var s = const SrsState(ease: 1.35, intervalDays: 20, reps: 4);
      s = review(s, 0);
      expect(s.reps, 0);
      expect(s.intervalDays, 1);
      expect(s.lapses, 1);
      expect(s.ease, 1.3);
    });
    test('nextDue', () => expect(nextDue(DateTime(2026, 1, 30, 15), const SrsState(intervalDays: 3)), DateTime(2026, 2, 2)));
  });

  group('Organizador', () {
    final now = DateTime(2026, 5, 4, 9); // lunes
    TaskItem t(String kind, DateTime due, {int prio = 2, bool done = false}) =>
        TaskItem(doc('task', {'title': kind, 'kind': kind, 'dueAt': due.toIso8601String(), 'priority': prio, 'status': done ? 'done' : 'pending'}));

    test('ordena por urgencia: pendientes, fecha, prioridad', () {
      final a = t('task', now.add(const Duration(days: 3)));
      final b = t('exam', now.add(const Duration(days: 1)));
      final c = t('task', now.add(const Duration(days: 1)), prio: 1);
      final d = t('task', now, done: true);
      final r = sortByUrgency([a, b, c, d]);
      expect(r.last, d);
      expect(r.first.dueAt, now.add(const Duration(days: 1)));
      expect(r.indexOf(a), 2);
    });
    test('detecta sobrecarga semanal y exámenes el mismo día', () {
      final w = detectOverload([
        t('exam', now.add(const Duration(days: 1))),
        t('exam', now.add(const Duration(days: 1, hours: 3))),
        t('delivery', now.add(const Duration(days: 3))),
      ], now: now);
      expect(w.length, 2);
      expect(detectOverload([t('task', now.add(const Duration(days: 1)))], now: now), isEmpty);
    });
    test('plan local respeta el máximo diario y no planifica en el pasado', () {
      final plan = buildLocalPlan([t('exam', now.add(const Duration(days: 4)), prio: 1)], from: now, dailyMinutes: 120);
      final byDay = <DateTime, int>{};
      for (final p in plan) {
        byDay[p.day] = (byDay[p.day] ?? 0) + p.minutes;
        expect(p.day.isBefore(DateTime(now.year, now.month, now.day)), isFalse);
      }
      expect(byDay.values.every((m) => m <= 120), isTrue);
      expect(plan, isNotEmpty);
    });
  });

  group('Instrumental', () {
    final now = DateTime.utc(2026, 5, 10);
    final inst = Instrument(doc('instrument', {'name': 'Espejo', 'quantity': 3, 'status': 'available', 'condition': 'good'}, id: 'i1'));
    Loan loan(DateTime due, {DateTime? returned}) => Loan(doc('instrument_loan',
        {'instrumentId': 'i1', 'borrower': 'Ana', 'quantity': 1, 'dueAt': due.toIso8601String(), 'returnedAt': returned?.toIso8601String()}));
    test('semáforo de préstamos', () {
      expect(loanSignal(loan(now.add(const Duration(days: 5))), now: now), Signal.green);
      expect(loanSignal(loan(now.add(const Duration(hours: 20))), now: now), Signal.amber);
      expect(loanSignal(loan(now.subtract(const Duration(hours: 1))), now: now), Signal.red);
      expect(loanSignal(loan(now.subtract(const Duration(days: 1)), returned: now), now: now), Signal.green);
    });
    test('unidades disponibles y semáforo del instrumento', () {
      final loans = [loan(now.add(const Duration(days: 1)))];
      expect(availableUnits(inst, loans), 2);
      expect(instrumentSignal(inst, loans, now: now), Signal.amber);
      final lost = Instrument(doc('instrument', {'quantity': 3, 'status': 'lost'}, id: 'i1'));
      expect(availableUnits(lost, loans), 0);
      expect(instrumentSignal(lost, const [], now: now), Signal.red);
    });
  });

  group('Materiales', () {
    Purchase p(double amount, DateTime d) => Purchase(doc('purchase', {'amount': amount, 'date': d.toIso8601String(), 'category': 'Endodoncia'}));
    test('totales mensuales y comparación', () {
      final ps = [p(100, DateTime(2026, 4, 2)), p(50, DateTime(2026, 4, 20)), p(300, DateTime(2026, 5, 3))];
      expect(monthlyTotals(ps), {'2026-04': 150.0, '2026-05': 300.0});
      final c = compareWithPreviousMonth(ps, DateTime(2026, 5, 15));
      expect(c.current, 300);
      expect(c.previous, 150);
      expect(c.change, 100);
    });
    test('alerta de stock y faltantes', () {
      final m = MaterialItem(doc('material', {'name': 'Gasas', 'stock': 2, 'minStock': 5}));
      expect(m.low, isTrue);
      expect(missingFromInventory([
        {'name': 'gasas', 'qty': 1},
        {'name': 'Resina', 'qty': 1},
        {'name': 'Ya tengo', 'have': true},
      ], [m]), ['Resina']);
      expect(listCost([{'qty': 2, 'price': 10}, {'price': 5}]), 25);
    });
  });

  group('Odontograma', () {
    test('alternar superficies, condición total y hallazgos', () {
      var s = OdontogramState({});
      s = s.toggleSurface(16, 'O', 'caries').toggleSurface(16, 'M', 'caries').setWhole(36, 'missing');
      expect(s.surfacesOf(16), {'O': 'caries', 'M': 'caries'});
      s = s.toggleSurface(16, 'O', 'caries');
      expect(s.surfacesOf(16), {'M': 'caries'});
      expect(s.findings(), ['16: Caries (M)', '36: Ausente']);
      expect(OdontogramState.fromJson(jsonDecode(jsonEncode(s.toJson()))).wholeOf(36), 'missing');
    });
    test('superficie tocada', () {
      const size = Size(100, 100);
      expect(surfaceAt(const Offset(50, 50), size, mesialRight: true), 'O');
      expect(surfaceAt(const Offset(50, 5), size, mesialRight: true), 'V');
      expect(surfaceAt(const Offset(50, 5), size, mesialRight: true, upper: false), 'L');
      expect(surfaceAt(const Offset(95, 50), size, mesialRight: true), 'M');
      expect(surfaceAt(const Offset(95, 50), size, mesialRight: false), 'D');
    });
  });

  group('Simulaciones', () {
    test('mapa de conductos: aciertos, errores y no duplicados', () {
      const item = CanalMapItem('p', 16, [Orifice('MV', 0.2, 0.2), Orifice('P', 0.5, 0.8)], 'f');
      final r = scoreCanalMap(item, [(0.21, 0.2), (0.2, 0.21), (0.9, 0.9)], 0.08);
      expect(r.hits, 1);
      expect(r.misses, 2);
      expect(r.missed, ['P']);
    });
    test('orden y recomendaciones', () {
      expect(scoreOrder(['a', 'b', 'c'], ['a', 'c', 'b']), 1);
      expect(recommendationsFor({}).single, contains('Excelente'));
      expect(recommendationsFor({'Anatomía': 2, 'Bio': 0}).single, contains('Anatomía'));
    });
    test('todos los escenarios existen en todos los niveles', () {
      for (final s in scenarios) {
        expect(scenarioById(s.id), s);
        expect(timeLimitFor(s, SimLevel.beginner), 0, reason: 'principiante sin límite');
        expect(timeLimitFor(s, SimLevel.exam), lessThan(timeLimitFor(s, SimLevel.intermediate)));
      }
    });
  });

  group('Contenido', () {
    test('52 dientes FDI válidos y únicos', () {
      expect(allTeeth.length, 52);
      expect(allTeeth.map((t) => t.fdi).toSet().length, 52);
      expect(allTeeth.every((t) => isValidFdi(t.fdi)), isTrue);
      expect(isValidFdi(19), isFalse);
      expect(isValidFdi(55), isTrue);
    });
    test('protocolos con pasos, referencias y estado de revisión', () {
      expect(endoProtocols.length, greaterThanOrEqualTo(7));
      for (final p in endoProtocols) {
        expect(p.steps, isNotEmpty);
        expect(p.references, isNotEmpty);
        expect(p.reviewStatus, contains('revisión'));
      }
    });
    test('banco de preguntas consistente', () {
      final ids = questionBank.map((q) => q.id).toSet();
      expect(ids.length, questionBank.length);
      for (final q in questionBank) {
        expect(q.answer, inInclusiveRange(0, q.options.length - 1));
      }
    });
  });

  group('Gamificación', () {
    test('niveles', () {
      expect(levelForXp(0), 1);
      expect(levelForXp(99), 1);
      expect(levelForXp(100), 2);
      expect(levelForXp(300), 3);
      expect(xpForLevel(4), 600);
    });
    test('racha', () {
      final today = DateTime(2026, 5, 10);
      expect(streakDays([DateTime(2026, 5, 10), DateTime(2026, 5, 9), DateTime(2026, 5, 7)], today: today), 2);
      expect(streakDays([DateTime(2026, 5, 9), DateTime(2026, 5, 8)], today: today), 2);
      expect(streakDays([DateTime(2026, 5, 1)], today: today), 0);
    });
  });

  group('Calculadoras', () {
    test('promedio ponderado y calificación necesaria', () {
      expect(weightedAverage([(score: 8, weight: 50), (score: 10, weight: 50)]), 9);
      expect(weightedAverage([(score: 6, weight: 0), (score: 8, weight: 0)]), 7);
      expect(neededScore([(score: 6, weight: 50)], 8), 10);
      expect(neededScore([(score: 6, weight: 100)], 8), isNull);
    });
    test('unidades, temperatura y soluciones', () {
      expect(convert(25, 'Longitud', 'mm', 'cm'), 2.5);
      expect(convert(1, 'Volumen', 'L', 'ml'), 1000);
      expect(celsiusToF(134), closeTo(273.2, 1e-9));
      expect(percentToMgPerMl(2), 20);
      expect(dilutionV1(c1: 5, c2: 2.5, v2: 100), 50);
    });
  });

  group('Escáner de listas', () {
    test('interpreta cantidades, unidades, categorías y materia', () {
      final r = parseMaterialList('''
Materia: Endodoncia I
Lista de materiales:
- 2 cajas de guantes de nitrilo talla M
- Limas K #15-40 x2
• Resina A2 (1 jeringa)
3 Espejos
Hipoclorito de sodio 5.25%
1. Gasas estériles
''');
      expect(r.subject, 'Endodoncia I');
      expect(r.items.length, 6);
      final g = r.items[0];
      expect([g.name, g.qty, g.unit, g.category], ['Guantes de nitrilo talla M', 2, 'caja', 'Bioseguridad']);
      expect([r.items[1].name, r.items[1].qty, r.items[1].category], ['Limas K #15-40', 2, 'Endodoncia']);
      expect([r.items[2].name, r.items[2].unit, r.items[2].category], ['Resina A2', 'jeringa', 'Restaurador']);
      expect([r.items[3].name, r.items[3].qty], ['Espejos', 3]);
      expect([r.items[4].name, r.items[4].qty], ['Hipoclorito de sodio 5.25%', 1]);
      expect(r.items[5].name, 'Gasas estériles');
    });
  });

  group('Búsqueda local y Mentor sin IA', () {
    test('normaliza acentos y encuentra protocolos y dientes', () {
      expect(normalize('Conductometría'), 'conductometria');
      final hits = searchContent('conductometria');
      expect(hits, isNotEmpty);
      expect(hits.first.score, greaterThan(0));
      expect(searchContent('primer molar superior').any((h) => h.route.startsWith('/learn/anatomy/')), isTrue);
    });
    test('respuesta local cita fuentes o admite falta de información', () {
      final r = localAnswer('aislamiento absoluto con dique de hule', const []);
      expect(r.sources, isNotEmpty);
      final none = localAnswer('xyzzy plutonio galáctico', const []);
      expect(none.sources, isEmpty);
      expect(none.text, contains('No encontré información suficiente'));
    });
    test('usa el texto de los documentos del usuario', () {
      final d = doc('document', {'name': 'apuntes.txt', 'text': 'Intro\n\nEl ionómero de vidrio libera flúor y se adhiere químicamente.'});
      final r = localAnswer('ionómero de vidrio flúor', [d]);
      expect(r.text, contains('apuntes.txt'));
    });
  });

  group('Extracción de texto', () {
    test('DOCX y PPTX', () {
      Archive zip(Map<String, String> files) {
        final a = Archive();
        files.forEach((k, v) => a.addFile(ArchiveFile(k, utf8.encode(v).length, utf8.encode(v))));
        return a;
      }

      final docx = ZipEncoder().encode(zip({
        'word/document.xml': '<w:document><w:body><w:p><w:r><w:t>Hola</w:t></w:r><w:r><w:t xml:space="preserve"> mundo &amp; más</w:t></w:r></w:p><w:p><w:r><w:t>Segundo</w:t></w:r></w:p></w:body></w:document>'
      }))!;
      expect(extractText('a.docx', docx), 'Hola mundo & más\n\nSegundo');
      final pptx = ZipEncoder().encode(zip({
        'ppt/slides/slide2.xml': '<p:sld><a:p><a:r><a:t>Dos</a:t></a:r></a:p></p:sld>',
        'ppt/slides/slide1.xml': '<p:sld><a:p><a:r><a:t>Uno</a:t></a:r></a:p></p:sld>',
      }))!;
      final t = extractText('b.pptx', pptx)!;
      expect(t.indexOf('Uno') < t.indexOf('Dos'), isTrue);
      expect(extractText('c.txt', utf8.encode('texto')), 'texto');
      expect(extractText('d.pdf', [1, 2, 3]), isNull);
    });
  });

  group('Firestore', () {
    test('codificar y decodificar documentos', () {
      final c = SyncChange(id: 'abc', type: 'task', data: {'title': 'Ñandú', 'n': 2}, updatedAt: 123, createdAt: 100, deleted: false, version: 3, deviceId: 'dev');
      final back = FirestoreSyncBackend.decodeDoc({'name': 'projects/p/databases/(default)/documents/users/u/records/abc', 'fields': FirestoreSyncBackend.encodeFields(c)});
      expect(back.toJson(), c.toJson());
    });
  });

  test('PIN local: sal aleatoria, verificación y formato', () async {
    final store = MemorySecretStore();
    final lock = AppLock(store);
    expect(await lock.isEnabled(), isFalse);
    expect(() => lock.setPin('12a4'), throwsA(isA<AuthException>()));
    await lock.setPin('4821');
    expect(await lock.verify('4821'), isTrue);
    expect(await lock.verify('4822'), isFalse);
    final first = await store.read('hada_pin_hash');
    await lock.setPin('4821');
    expect(await store.read('hada_pin_hash'), isNot(first), reason: 'la sal debe ser aleatoria');
    await lock.clear();
    expect(await lock.isEnabled(), isFalse);
  });

  group('Inicio con Google (Firebase REST)', () {
    const cfg = AppSettings(firebaseApiKey: 'clave-web', firebaseProjectId: 'demo');

    test('intercambia el ID token con signInWithIdp y guarda la sesión', () async {
      final http = _FakeHttp((o) => (200, {
            'localId': 'uid-1',
            'email': 'ana@gmail.com',
            'idToken': 'fb-token',
            'refreshToken': 'fb-refresh',
            'expiresIn': '3600',
          }));
      final store = MemorySecretStore();
      final auth = AuthService(store, () => cfg, dio: Dio()..httpClientAdapter = http);
      final s = await auth.signInWithGoogleIdToken('tok&en=1');
      final req = http.requests.single;
      expect(req.uri.path, '/v1/accounts:signInWithIdp');
      expect(req.uri.queryParameters['key'], 'clave-web');
      final body = req.data as Map;
      expect(Uri.splitQueryString(body['postBody'] as String), {'id_token': 'tok&en=1', 'providerId': 'google.com'});
      expect(body['returnSecureToken'], isTrue);
      expect(s.userId, 'uid-1');
      expect(s.provider, SyncProvider.firebase);
      expect((await auth.load())?.token, 'fb-token');
    });

    test('cuenta existente con contraseña: pide usar correo y no guarda sesión', () async {
      final store = MemorySecretStore();
      final auth = AuthService(store, () => cfg,
          dio: Dio()..httpClientAdapter = _FakeHttp((o) => (200, {'needConfirmation': true, 'email': 'ana@gmail.com'})));
      await expectLater(auth.signInWithGoogleIdToken('t'),
          throwsA(isA<AuthException>().having((e) => e.message, 'message', contains('correo y contraseña'))));
      expect(await auth.load(), isNull);
    });

    test('errores de Firebase en español y exige configuración', () async {
      final auth = AuthService(MemorySecretStore(), () => cfg,
          dio: Dio()..httpClientAdapter = _FakeHttp((o) => (400, {'error': {'message': 'INVALID_IDP_RESPONSE : bad aud'}})));
      await expectLater(auth.signInWithGoogleIdToken('t'),
          throwsA(isA<AuthException>().having((e) => e.message, 'message', contains('Client ID web'))));
      final sinConfig = AuthService(MemorySecretStore(), () => const AppSettings());
      await expectLater(sinConfig.signInWithGoogleIdToken('t'), throwsA(isA<AuthException>()));
    });

    test('el Client ID se guarda con los ajustes', () {
      const s = AppSettings(googleClientId: '1-a.apps.googleusercontent.com');
      final back = AppSettings.fromJson(s.toJson());
      expect(back.googleClientId, s.googleClientId);
      expect(back.hasGoogleClient, isTrue);
      expect(const AppSettings(googleClientId: 'no-valido').hasGoogleClient, isFalse);
    });
  });

  group('Google Drive (solo lectura)', () {
    Future<String> Function({required bool interactive, bool refresh}) tokens(List<String> log) =>
        ({required bool interactive, bool refresh = false}) async {
          log.add(refresh ? 'refresh' : 'token');
          return refresh ? 'nuevo' : 'viejo';
        };

    test('la consulta escapa comillas y filtra formatos compatibles', () {
      final q = driveQuery(folderId: 'abc', search: "Endo d'Ana");
      expect(q, contains(r"name contains 'Endo d\'Ana'"));
      expect(q, contains('trashed = false'));
      expect(q, contains("mimeType = 'application/pdf'"));
      expect(q, isNot(contains('in parents')));
      expect(driveQuery(folderId: 'abc'), contains("'abc' in parents"));
      expect(driveQuery(view: DriveView.sharedWithMe), contains('sharedWithMe = true'));
    });

    test('lista archivos y exporta Documentos de Google a Word', () async {
      final log = <String>[];
      final http = _FakeHttp((o) {
        if (o.path.endsWith('/files')) {
          return (200, {
            'nextPageToken': 'p2',
            'files': [
              {'id': 'f1', 'name': 'Apuntes endo', 'mimeType': 'application/vnd.google-apps.document'},
              {'id': 'f2', 'name': 'Guía.pdf', 'mimeType': 'application/pdf', 'size': '2048'},
              {'id': 'd1', 'name': 'Clínica', 'mimeType': DriveFile.folderMime},
            ],
          });
        }
        return (200, {'ok': true});
      });
      final api = DriveApi(tokens(log), dio: Dio()..httpClientAdapter = http);
      final page = await api.list(folderId: 'root');
      expect(page.nextPageToken, 'p2');
      expect(page.files.map((f) => f.importName), ['Apuntes endo.docx', 'Guía.pdf', 'Clínica']);
      expect(page.files[2].isFolder, isTrue);
      expect(page.files[1].size, 2048);
      expect(http.requests.single.headers['Authorization'], 'Bearer viejo');

      await api.download(page.files[0]);
      final exp = http.requests.last;
      expect(exp.path, endsWith('/files/f1/export'));
      expect(exp.queryParameters['mimeType'], contains('wordprocessingml'));
      await api.download(page.files[1]);
      expect(http.requests.last.queryParameters['alt'], 'media');
    });

    test('ante 401 pide un token nuevo una sola vez', () async {
      final log = <String>[];
      final http = _FakeHttp((o) => o.headers['Authorization'] == 'Bearer viejo' ? (401, {'error': {'code': 401}}) : (200, {'files': []}));
      final api = DriveApi(tokens(log), dio: Dio()..httpClientAdapter = http);
      await api.list();
      expect(log, ['token', 'refresh']);
      expect(http.requests.length, 2);
    });

    test('errores en español: API deshabilitada y archivos muy grandes', () async {
      final api = DriveApi(tokens([]),
          dio: Dio()
            ..httpClientAdapter = _FakeHttp((o) => (403, {
                  'error': {'message': 'Google Drive API has not been used in project 1', 'errors': [{'reason': 'accessNotConfigured'}]},
                })));
      await expectLater(api.list(), throwsA(isA<AuthException>().having((e) => e.message, 'm', contains('Google Drive API'))));
      const big = DriveFile(id: 'x', name: 'enorme.pdf', mimeType: 'application/pdf', size: 30 * 1024 * 1024);
      await expectLater(api.download(big), throwsA(isA<AuthException>().having((e) => e.message, 'm', contains('25 MB'))));
      const video = DriveFile(id: 'v', name: 'clase.mp4', mimeType: 'video/mp4');
      expect(video.importable, isFalse);
    });
  });
}

/// Adaptador HTTP falso para Dio: registra las peticiones y responde JSON.
class _FakeHttp implements HttpClientAdapter {
  _FakeHttp(this.reply);
  final (int, Map<String, dynamic>) Function(RequestOptions) reply;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<List<int>>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final (code, body) = reply(options);
    return ResponseBody.fromString(jsonEncode(body), code, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}
