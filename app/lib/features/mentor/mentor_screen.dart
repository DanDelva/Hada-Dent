import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/ai/ai_service.dart';
import '../../core/content/local_search.dart';
import '../../core/db/entity_store.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/widgets/common.dart';

/// Respuesta local cuando la IA no está disponible: solo cita contenido real
/// de la app o de los documentos del usuario; nunca inventa.
({String text, List<AiSource> sources}) localAnswer(String question, List<Doc> userDocs) {
  final hits = searchContent(question, minScore: 0.6);
  final docHits = <SearchHit>[];
  final q = terms(question);
  for (final d in userDocs) {
    final text = '${d.data['text'] ?? ''}';
    if (text.isEmpty) continue;
    // Dividir en párrafos y puntuar.
    for (final para in text.split(RegExp(r'\n\s*\n'))) {
      final s = scoreText(q, '', para);
      if (s >= 0.6) docHits.add(SearchHit(kind: 'Documento', title: '${d.data['name']}', snippet: snippetFor(para, q, len: 260), route: '/learn/library', score: s));
    }
  }
  docHits.sort((a, b) => b.score.compareTo(a.score));
  final top = [...docHits.take(3), ...hits.take(4)];
  if (top.isEmpty) {
    return (
      text: 'No encontré información suficiente en el contenido local para responder con seguridad. '
          'Intenta con otras palabras, consulta la bibliografía de tu curso o pregunta a tu docente.',
      sources: const [],
    );
  }
  final b = StringBuffer('Esto es lo que encontré en el contenido disponible sin conexión:\n');
  for (final h in top) {
    b.writeln('\n• ${h.title} (${h.kind}): ${h.snippet}');
  }
  return (
    text: b.toString().trim(),
    sources: [for (final h in top) AiSource(title: h.source.isEmpty ? '${h.kind}: ${h.title}' : h.source, snippet: h.snippet)],
  );
}

final _patientLike = RegExp(r'\b(curp|rfc|nss|tel[eé]fono|domicilio|direcci[oó]n)\b|\b\d{10}\b', caseSensitive: false);

class MentorScreen extends ConsumerStatefulWidget {
  const MentorScreen({super.key});
  @override
  ConsumerState<MentorScreen> createState() => _MentorScreenState();
}

class _MentorScreenState extends ConsumerState<MentorScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;
  bool _useDocs = true;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _busy) return;
    if (_patientLike.hasMatch(text)) {
      final ok = await confirm(context, 'Posibles datos personales',
          message: 'Tu mensaje parece contener datos que podrían identificar a una persona. No compartas datos de pacientes con la IA. ¿Enviar de todos modos?',
          ok: 'Enviar');
      if (!ok) return;
    }
    final store = ref.read(storeProvider);
    _input.clear();
    setState(() => _busy = true);
    await store.put(T.aiMessage, {'role': 'user', 'text': text, 'at': DateTime.now().toUtc().toIso8601String()});
    _scrollDown();

    final ai = ref.read(aiProvider.notifier);
    final client = ai.client();
    final history = (await store.all(T.aiMessage))..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    try {
      if (client == null || ref.read(aiProvider).status == AiStatus.quotaExceeded) {
        throw AiUnavailable(ref.read(aiProvider).status, ref.read(aiProvider).message ?? 'IA no disponible');
      }
      final msgs = [
        for (final m in history.reversed.take(12).toList().reversed)
          if (m.data['local'] != true) {'role': '${m.data['role']}', 'content': '${m.data['text']}'},
      ];
      final r = await client.chat(msgs, useDocuments: _useDocs);
      ai.report(null);
      await store.put(T.aiMessage, {
        'role': 'assistant',
        'text': r.text,
        'grounded': r.grounded,
        'provider': r.provider,
        'sources': [for (final s in r.sources) s.toJson()],
        'at': DateTime.now().toUtc().toIso8601String(),
      });
    } on AiUnavailable catch (e) {
      if (client != null) ai.report(e);
      final docs = await store.all(T.document);
      final la = localAnswer(text, docs);
      await store.put(T.aiMessage, {
        'role': 'assistant',
        'local': true,
        'text': la.text,
        'notice': e.message,
        'sources': [for (final s in la.sources) s.toJson()],
        'at': DateTime.now().toUtc().toIso8601String(),
      });
    } finally {
      if (mounted) setState(() => _busy = false);
      _scrollDown();
    }
  }

  void _scrollDown() {
    Future.delayed(const Duration(milliseconds: 120), () {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ai = ref.watch(aiProvider);
    final s = ref.watch(settingsProvider);
    final msgs = [...?ref.watch(docsProvider(T.aiMessage)).value]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final color = switch (ai.status) {
      AiStatus.available => HadaColors.green,
      AiStatus.connecting => HadaColors.blue,
      AiStatus.quotaExceeded => HadaColors.amber,
      AiStatus.error => HadaColors.red,
      _ => const Color(0xFF94A3B8),
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mentor HaDa IA'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ActionChip(
              avatar: Icon(Icons.circle, size: 10, color: color),
              label: Text(aiStatusLabel(ai.status)),
              onPressed: () => _statusSheet(context, ai, s),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'clear' && await confirm(context, '¿Borrar la conversación?')) {
                final store = ref.read(storeProvider);
                for (final m in msgs) {
                  await store.delete(m.id);
                }
              }
              if (v == 'library' && context.mounted) context.push('/learn/library');
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'library', child: Text('Mis documentos')),
              PopupMenuItem(value: 'clear', child: Text('Borrar conversación')),
            ],
          ),
        ],
      ),
      body: Column(children: [
        if (!ai.usable)
          Material(
            color: color.withValues(alpha: 0.10),
            child: ListTile(
              dense: true,
              leading: Icon(Icons.info_outline_rounded, color: color),
              title: Text(ai.message ?? 'IA: ${aiStatusLabel(ai.status)}'),
              subtitle: const Text('Mientras tanto respondo con búsqueda local en el contenido de la app y tus documentos.'),
              trailing: ai.status == AiStatus.disabled || !s.hasBackend
                  ? TextButton(onPressed: () => context.push('/profile/settings'), child: const Text('Ajustes'))
                  : TextButton(onPressed: () => ref.read(aiProvider.notifier).refresh(), child: const Text('Reintentar')),
            ),
          ),
        Expanded(
          child: msgs.isEmpty
              ? _Intro(onAsk: _send)
              : Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                      itemCount: msgs.length + (_busy ? 1 : 0),
                      itemBuilder: (c, i) => i == msgs.length ? const _Typing() : _Bubble(msgs[i]),
                    ),
                  ),
                ),
        ),
        SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      FilterChip(
                        label: const Text('Basar en mis documentos'),
                        selected: _useDocs,
                        onSelected: ai.usable ? (v) => setState(() => _useDocs = v) : null,
                      ),
                      Text('No compartas datos de pacientes', style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(hintText: 'Pregunta sobre endodoncia, anatomía, tus apuntes…'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(onPressed: _busy ? null : _send, icon: const Icon(Icons.send_rounded)),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  void _statusSheet(BuildContext context, AiState ai, AppSettings s) {
    showFormSheet<void>(context, title: 'Estado del Mentor IA', builder: (c) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(title: const Text('Estado'), trailing: Text(aiStatusLabel(ai.status))),
        if ((ai.provider ?? '').isNotEmpty) ListTile(title: const Text('Proveedor'), trailing: Text(ai.provider!)),
        ListTile(title: const Text('Servidor'), subtitle: Text(s.hasBackend ? s.backendUrl : 'No configurado')),
        if (ai.message != null) Padding(padding: const EdgeInsets.all(12), child: Text(ai.message!)),
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('La IA es opcional y gratuita: funciona con modelos locales (Ollama o llama.cpp) en tu propio equipo. '
              'Si la IA falla, el resto de la app sigue funcionando y el Mentor responde con búsqueda local.'),
        ),
        Row(children: [
          TextButton(
              onPressed: () {
                Navigator.pop(c);
                context.push('/profile/settings');
              },
              child: const Text('Ajustes')),
          const Spacer(),
          FilledButton(
              onPressed: () {
                ref.read(aiProvider.notifier).refresh();
                Navigator.pop(c);
              },
              child: const Text('Comprobar')),
        ]),
      ]);
    });
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.onAsk});
  final void Function(String) onAsk;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.all(24), children: [
      const Icon(Icons.auto_awesome_rounded, size: 48, color: HadaColors.blue),
      const SizedBox(height: 12),
      Text('Mentor HaDa', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800), textAlign: TextAlign.center),
      const SizedBox(height: 6),
      Text(
        'Responde con base en tus documentos y el contenido de la app, citando fuentes. '
        'Si no hay información suficiente, te lo dirá. Es apoyo de estudio: no sustituye a tus docentes ni la supervisión clínica.',
        style: t.bodyMedium,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 20),
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        for (final q in [
          '¿Cuántos conductos suele tener el primer molar superior?',
          '¿Qué es la conductometría?',
          'Clasificación de Spaulding',
          'Errores comunes en el aislamiento absoluto',
        ])
          ActionChip(label: Text(q), onPressed: () => onAsk(q)),
      ]),
    ]);
  }
}

class _Typing extends StatelessWidget {
  const _Typing();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(12),
        child: Row(children: [SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 10), Text('Pensando…')]),
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.doc);
  final Doc doc;
  @override
  Widget build(BuildContext context) {
    final user = doc.data['role'] == 'user';
    final local = doc.data['local'] == true;
    final scheme = Theme.of(context).colorScheme;
    final sources = ((doc.data['sources'] as List?) ?? const []).map((e) => AiSource.fromJson((e as Map).cast<String, dynamic>())).toList();
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: user ? scheme.primary : Theme.of(context).cardTheme.color,
            borderRadius: BorderRadius.circular(16),
            border: user ? null : Border.all(color: Theme.of(context).dividerTheme.color ?? Colors.grey),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!user)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(spacing: 6, children: [
                  if (local) const Pill('Búsqueda local (sin IA)', color: HadaColors.amber),
                  if (!local && doc.data['grounded'] == true) const Pill('Basado en documentos', color: HadaColors.green),
                  if (!local && doc.data['grounded'] != true) const Pill('Respuesta general — verifica con bibliografía', color: HadaColors.amber),
                ]),
              ),
            SelectableText('${doc.data['text']}', style: TextStyle(color: user ? scheme.onPrimary : null)),
            if (sources.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Fuentes', style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
              for (final s in sources)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('• ${s.title}${s.page != null ? ', p. ${s.page}' : ''}', style: Theme.of(context).textTheme.bodySmall),
                ),
            ],
            if (local && doc.data['notice'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('IA: ${doc.data['notice']}', style: Theme.of(context).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
              ),
          ]),
        ),
      ),
    );
  }
}
