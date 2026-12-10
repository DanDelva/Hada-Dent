import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/auth/session.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/widgets/common.dart';

/// Cliente de comunidad (grupos y publicaciones) del servidor HaDa Dent.
class CommunityApi {
  CommunityApi(this.baseUrl, this.token, {Dio? dio})
      : _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 20)));
  final String baseUrl;
  final String token;
  final Dio _dio;

  String get _b => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
  Options get _o => Options(headers: {'Authorization': 'Bearer $token'});

  Future<List<Map<String, dynamic>>> groups() async =>
      ((await _dio.get<List<dynamic>>('$_b/community/groups', options: _o)).data ?? []).map((e) => (e as Map).cast<String, dynamic>()).toList();

  Future<Map<String, dynamic>> createGroup(String name, String description) async =>
      (await _dio.post<Map<String, dynamic>>('$_b/community/groups', data: {'name': name, 'description': description}, options: _o)).data!;

  Future<Map<String, dynamic>> join(String code) async =>
      (await _dio.post<Map<String, dynamic>>('$_b/community/groups/join', data: {'code': code}, options: _o)).data!;

  Future<List<Map<String, dynamic>>> posts(String groupId) async =>
      ((await _dio.get<List<dynamic>>('$_b/community/groups/$groupId/posts', options: _o)).data ?? [])
          .map((e) => (e as Map).cast<String, dynamic>())
          .toList();

  Future<Map<String, dynamic>> post(String groupId, String text) async =>
      (await _dio.post<Map<String, dynamic>>('$_b/community/groups/$groupId/posts', data: {'text': text}, options: _o)).data!;
}

String communityError(Object e) {
  if (e is DioException) {
    final code = e.response?.statusCode;
    final detail = e.response?.data is Map ? '${(e.response!.data as Map)['detail'] ?? ''}' : '';
    if (code == 401) return 'Tu sesión expiró. Inicia sesión de nuevo.';
    if (code == 403) return detail.isNotEmpty ? detail : 'No tienes permiso para esta acción.';
    if (code == 404) return detail.isNotEmpty ? detail : 'No encontrado.';
    if (code == null) return 'Sin conexión con el servidor. Mostrando datos guardados.';
    return 'Error del servidor ($code). $detail';
  }
  return '$e';
}

class CommunityScreen extends ConsumerStatefulWidget {
  const CommunityScreen({super.key});
  @override
  ConsumerState<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends ConsumerState<CommunityScreen> {
  List<Map<String, dynamic>> _groups = [];
  String? _error;
  bool _loading = false;
  bool _cached = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<CommunityApi?> _api() async {
    final s = ref.read(settingsProvider);
    if (!s.hasBackend) return null;
    final session = await ref.read(authServiceProvider).validSession();
    if (session == null) return null;
    return CommunityApi(s.backendUrl, session.token);
  }

  Future<void> _load() async {
    final store = ref.read(storeProvider);
    final cached = await store.kvGet('community_groups');
    if (cached != null && mounted) {
      setState(() {
        _groups = (jsonDecode(cached) as List).map((e) => (e as Map).cast<String, dynamic>()).toList();
        _cached = true;
      });
    }
    setState(() => _loading = true);
    try {
      final api = await _api();
      if (api == null) {
        setState(() => _error = null);
        return;
      }
      final g = await api.groups();
      await store.kvSet('community_groups', jsonEncode(g));
      if (mounted) {
        setState(() {
          _groups = g;
          _cached = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = communityError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final session = ref.watch(sessionProvider).value;
    final ready = s.hasBackend && session != null;
    final teacher = (session?.role ?? s.role) == 'teacher' || session?.role == 'admin';
    return Scaffold(
      appBar: AppBar(title: const Text('Comunidad'), actions: [
        if (ready) IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
      ]),
      floatingActionButton: !ready
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _joinOrCreate(teacher),
              icon: const Icon(Icons.group_add_rounded),
              label: Text(teacher ? 'Crear o unirse' : 'Unirse a grupo'),
            ),
      body: PageBody(children: [
        if (!ready)
          EmptyState(
            icon: Icons.groups_outlined,
            title: 'Conéctate al servidor HaDa Dent',
            message: 'Los grupos de estudio con docentes requieren un servidor HaDa Dent (configurable en Ajustes) y una sesión iniciada. '
                'El resto de la app funciona sin conexión.',
            action: FilledButton(onPressed: () => context.push('/profile/account'), child: const Text('Cuenta y sincronización')),
          ),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) Padding(padding: const EdgeInsets.all(8), child: DisclaimerBanner(_error!)),
        if (_cached && ready) const Padding(padding: EdgeInsets.only(bottom: 8), child: Pill('Datos guardados (sin conexión)', color: HadaColors.amber)),
        if (ready && _groups.isEmpty && !_loading)
          const EmptyState(icon: Icons.group_outlined, title: 'Sin grupos', message: 'Únete con el código que te comparta tu docente.'),
        for (final g in _groups)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.groups_rounded)),
              title: Text('${g['name']}'),
              subtitle: Text([
                '${g['description'] ?? ''}',
                'Rol: ${switch (g['my_role']) { 'teacher' => 'Docente', 'admin' => 'Administrador', _ => 'Estudiante' }}',
                if (g['code'] != null && (g['my_role'] == 'teacher' || g['my_role'] == 'admin')) 'Código: ${g['code']}',
              ].where((e) => e.isNotEmpty).join(' · ')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GroupScreen(group: g, api: _api))),
            ),
          ),
      ]),
    );
  }

  Future<void> _joinOrCreate(bool teacher) async {
    final code = TextEditingController();
    final name = TextEditingController();
    final desc = TextEditingController();
    await showFormSheet<void>(context, title: teacher ? 'Grupos' : 'Unirse a un grupo', builder: (c) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: code, decoration: const InputDecoration(labelText: 'Código de invitación')),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () async {
            try {
              final api = await _api();
              if (api == null) return;
              await api.join(code.text.trim());
              if (c.mounted) Navigator.pop(c);
              await _load();
            } catch (e) {
              if (c.mounted) toast(c, communityError(e));
            }
          },
          child: const Text('Unirse'),
        ),
        if (teacher) ...[
          const Divider(height: 32),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Nombre del nuevo grupo')),
          const SizedBox(height: 8),
          TextField(controller: desc, decoration: const InputDecoration(labelText: 'Descripción')),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () async {
              if (name.text.trim().isEmpty) return toast(c, 'Escribe un nombre');
              try {
                final api = await _api();
                if (api == null) return;
                await api.createGroup(name.text.trim(), desc.text.trim());
                if (c.mounted) Navigator.pop(c);
                await _load();
              } catch (e) {
                if (c.mounted) toast(c, communityError(e));
              }
            },
            child: const Text('Crear grupo'),
          ),
        ],
      ]);
    });
  }
}

class GroupScreen extends ConsumerStatefulWidget {
  const GroupScreen({super.key, required this.group, required this.api});
  final Map<String, dynamic> group;
  final Future<CommunityApi?> Function() api;
  @override
  ConsumerState<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends ConsumerState<GroupScreen> {
  List<Map<String, dynamic>> _posts = [];
  final _text = TextEditingController();
  String? _error;
  bool _sending = false;

  String get _key => 'community_posts_${widget.group['id']}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final store = ref.read(storeProvider);
    final cached = await store.kvGet(_key);
    if (cached != null && mounted) setState(() => _posts = (jsonDecode(cached) as List).map((e) => (e as Map).cast<String, dynamic>()).toList());
    try {
      final api = await widget.api();
      if (api == null) return;
      final p = await api.posts('${widget.group['id']}');
      await store.kvSet(_key, jsonEncode(p));
      if (mounted) {
        setState(() {
          _posts = p;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = communityError(e));
    }
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    if (RegExp(r'\b(curp|nss|domicilio|tel[eé]fono)\b', caseSensitive: false).hasMatch(t)) {
      final ok = await confirm(context, 'Posibles datos personales', message: 'No publiques datos de pacientes en la comunidad. ¿Publicar de todos modos?', ok: 'Publicar');
      if (!ok) return;
    }
    setState(() => _sending = true);
    try {
      final api = await widget.api();
      if (api == null) return;
      await api.post('${widget.group['id']}', t);
      _text.clear();
      await _load();
    } catch (e) {
      if (mounted) toast(context, communityError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.group['name']}')),
      body: Column(children: [
        if (_error != null) Padding(padding: const EdgeInsets.all(8), child: DisclaimerBanner(_error!)),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: PageBody(children: [
              if (_posts.isEmpty) const EmptyState(icon: Icons.forum_outlined, title: 'Sin publicaciones', message: 'Comparte dudas, avisos o material con tu grupo.'),
              for (final p in _posts)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Row(children: [
                      Text('${p['author_name'] ?? 'Usuario'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      if (p['author_role'] == 'teacher') const Pill('Docente', color: HadaColors.teal),
                    ]),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const SizedBox(height: 4),
                      Text('${p['text']}'),
                      const SizedBox(height: 4),
                      if (parseDate(p['created_at']) != null) Text(fmtDateTime(parseDate(p['created_at'])!), style: Theme.of(context).textTheme.bodySmall),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(child: TextField(controller: _text, minLines: 1, maxLines: 4, decoration: const InputDecoration(hintText: 'Escribe al grupo…'))),
              const SizedBox(width: 8),
              IconButton.filled(onPressed: _sending ? null : _send, icon: const Icon(Icons.send_rounded)),
            ]),
          ),
        ),
      ]),
    );
  }
}
