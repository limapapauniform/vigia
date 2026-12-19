import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../main.dart' show launchArgs;
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'editor_page.dart';
import 'settings_page.dart';
import 'widgets.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  String? selection;
  final focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final args = launchArgs;
      if (args.contains('--teste') && store.projects.isEmpty) {
        final pr = await store.createSample();
        if (mounted) open(pr);
      } else if (args.contains('--abrir')) {
        final video = args.contains('--video');
        final pr = store.projects.where((x) => (x.kind == MediaKind.video) == video).firstOrNull;
        if (pr != null) open(pr);
      } else if (args.contains('--ajustes')) {
        openSettings(context);
      }
    });
  }

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  Store get store => AppScope.of(context).store;

  Future<void> open(Project pr) async {
    setState(() => selection = pr.id);
    await Navigator.of(context).push(fadeRoute(EditorPage(project: pr)));
    store.touch();
    focus.requestFocus();
  }

  Future<void> newTranscription() async {
    final result = await FilePicker.pickFiles(allowMultiple: true, type: FileType.any);
    if (!mounted) return;
    String? media, transcript;
    for (final f in result) {
      final path = f.path;
      if (path == null) continue;
      if (Store.isMedia(path)) {
        media ??= path;
      } else {
        transcript ??= path;
      }
    }
    final pr = await showDialog<Project>(
      context: context,
      builder: (_) => NewProjectDialog(media: media, transcript: transcript),
    );
    if (pr != null && mounted) open(pr);
  }

  Future<void> confirmDelete(Project pr) async {
    final p = Palette.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: p.card,
        title: Text('Apagar “${pr.name}”?', style: TextStyle(color: p.text, fontSize: 18)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Cancelar', style: TextStyle(color: p.text))),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Apagar', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok == true) {
      final ids = store.projects.map((e) => e.id).toList();
      final i = ids.indexOf(pr.id);
      await store.delete(pr);
      final rest = store.projects;
      setState(() => selection = rest.isEmpty ? null : rest[(i).clamp(0, rest.length - 1)].id);
    }
  }

  void move(int delta) {
    final ids = store.projects.map((e) => e.id).toList();
    if (ids.isEmpty) return;
    final current = selection == null ? -1 : ids.indexOf(selection!);
    setState(() => selection = ids[(current + delta).clamp(0, ids.length - 1)]);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final settings = AppScope.of(context).settings;
    final colors = AppColors(settings, p);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): newTranscription,
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true): newTranscription,
        const SingleActivator(LogicalKeyboardKey.comma, control: true): () => openSettings(context),
        const SingleActivator(LogicalKeyboardKey.slash, control: true): () => openShortcuts(context),
      },
      child: Focus(
        focusNode: focus,
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
          final key = event.logicalKey;
          if (key == LogicalKeyboardKey.arrowDown) {
            move(1);
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.arrowUp) {
            move(-1);
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.enter && selection != null) {
            final pr = store.project(selection!);
            if (pr != null) open(pr);
            return KeyEventResult.handled;
          }
          if ((key == LogicalKeyboardKey.delete || key == LogicalKeyboardKey.backspace) &&
              (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed) &&
              selection != null) {
            final pr = store.project(selection!);
            if (pr != null) confirmDelete(pr);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Scaffold(
          backgroundColor: p.background,
          body: SafeArea(
            child: ListenableBuilder(
              listenable: store,
              builder: (context, _) {
                final projects = store.projects;
                if (selection == null && projects.isNotEmpty) selection = projects.first.id;
                return Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 12, 8),
                    child: Row(children: [
                      Expanded(
                        child: Text('Transcrições',
                            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: p.text, letterSpacing: -0.4)),
                      ),
                      CircleButton(icon: Icons.settings_outlined, tooltip: 'Ajustes', onTap: () => openSettings(context)),
                      const SizedBox(width: 8),
                      CircleButton(icon: Icons.add, tooltip: 'Nova transcrição', onTap: newTranscription),
                    ]),
                  ),
                  Expanded(
                    child: projects.isEmpty
                        ? _EmptyState(colors: colors, onNew: newTranscription, onSample: () async {
                            final pr = await store.createSample();
                            if (mounted) open(pr);
                          })
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
                            itemCount: projects.length,
                            itemBuilder: (context, i) {
                              final pr = projects[i];
                              return _ProjectRow(
                                project: pr,
                                selected: pr.id == selection,
                                colors: colors,
                                onTap: () => open(pr),
                                onDelete: () => confirmDelete(pr),
                              );
                            },
                          ),
                  ),
                ]);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final AppColors colors;
  final VoidCallback onNew;
  final VoidCallback onSample;
  const _EmptyState({required this.colors, required this.onNew, required this.onSample});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 60),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.graphic_eq, size: 48, color: p.tertiary),
          const SizedBox(height: 20),
          Text('Nenhuma transcrição', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: p.text)),
          const SizedBox(height: 28),
          FilledButton.icon(
            onPressed: onNew,
            style: FilledButton.styleFrom(
              backgroundColor: colors.button,
              foregroundColor: colors.onButton,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            icon: const Icon(Icons.add, size: 20),
            label: const Text('Nova transcrição'),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: onSample,
            style: TextButton.styleFrom(foregroundColor: p.secondary),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Transcrição de teste', style: TextStyle(fontSize: 15)),
          ),
        ]),
      ),
    );
  }
}

class _ProjectRow extends StatelessWidget {
  final Project project;
  final bool selected;
  final AppColors colors;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  const _ProjectRow({required this.project, required this.selected, required this.colors, required this.onTap, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? p.highlight : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          onLongPress: onDelete,
          onSecondaryTap: onDelete,
          child: SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                SizedBox(
                  width: 24,
                  child: Icon(project.kind == MediaKind.video ? Icons.movie_outlined : Icons.graphic_eq, size: 20, color: p.secondary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(project.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
                    const SizedBox(height: 3),
                    Text(timecode(project.duration),
                        style: TextStyle(fontSize: 13, color: p.secondary, fontFeatures: const [FontFeature.tabularFigures()])),
                  ]),
                ),
                if (project.progress >= 1)
                  Icon(Icons.check_circle, color: colors.toggle, size: 22)
                else
                  Text('${(project.progress * 100).floor()}%',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: p.secondary,
                          fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class NewProjectDialog extends StatefulWidget {
  final String? media;
  final String? transcript;
  const NewProjectDialog({super.key, this.media, this.transcript});

  @override
  State<NewProjectDialog> createState() => _NewProjectDialogState();
}

class _NewProjectDialogState extends State<NewProjectDialog> {
  late String? media = widget.media;
  late String? transcript = widget.transcript;
  late final name = TextEditingController(
      text: (widget.media ?? widget.transcript) == null ? '' : p.basenameWithoutExtension(widget.media ?? widget.transcript!));
  bool working = false;
  String? error;

  bool get canCreate => media != null && name.text.trim().isNotEmpty && !working;

  Future<void> pick(bool isMedia) async {
    final r = await FilePicker.pickFiles(type: FileType.any);
    final path = r.isEmpty ? null : r.first.path;
    if (path == null) return;
    setState(() {
      if (isMedia) {
        media = path;
        if (name.text.isEmpty) name.text = p.basenameWithoutExtension(path);
      } else {
        transcript = path;
      }
      error = null;
    });
  }

  Future<void> create() async {
    if (!canCreate) return;
    setState(() => working = true);
    try {
      final pr = await AppScope.of(context).store.create(name: name.text.trim(), mediaSource: media!, transcriptSource: transcript);
      if (mounted) Navigator.pop(context, pr);
    } catch (e) {
      setState(() {
        error = '$e';
        working = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = Palette.of(context);
    final colors = AppColors(AppScope.of(context).settings, pal);
    Widget fileRow(String title, IconData icon, String? path, VoidCallback onTap) => CardRow(
          onTap: onTap,
          child: Row(children: [
            Icon(icon, size: 20, color: pal.secondary),
            const SizedBox(width: 12),
            Text(title),
            const SizedBox(width: 16),
            Expanded(
              child: Text(path == null ? 'Escolher' : p.basename(path),
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: path == null ? pal.tertiary : pal.secondary)),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, size: 20, color: pal.tertiary),
          ]),
        );

    return Dialog(
      backgroundColor: pal.background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PageHeader(
              title: 'Nova transcrição',
              leading: CircleButton(icon: Icons.close, tooltip: 'Fechar', onTap: () => Navigator.pop(context)),
              actions: [
                working
                    ? const SizedBox(width: 44, height: 44, child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2)))
                    : CircleButton(
                        icon: Icons.check,
                        tooltip: 'Criar',
                        fill: canCreate ? colors.button : null,
                        iconColor: colors.onButton,
                        onTap: canCreate ? create : null,
                      ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(children: [
                const SizedBox(height: 12),
                CardBox(children: [
                  CardRow(
                    child: TextField(
                      controller: name,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => create(),
                      style: TextStyle(fontSize: 16, color: pal.text),
                      decoration: InputDecoration.collapsed(hintText: 'Entrevistado', hintStyle: TextStyle(color: pal.tertiary)),
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                CardBox(children: [
                  fileRow('Mídia', Icons.graphic_eq, media, () => pick(true)),
                  fileRow('Transcrição', Icons.notes, transcript, () => pick(false)),
                ]),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 14, left: 18),
                    child: Align(alignment: Alignment.centerLeft, child: Text(error!, style: const TextStyle(color: Colors.red))),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
