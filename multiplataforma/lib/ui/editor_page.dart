import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../editor.dart';
import '../export.dart';
import '../models.dart';
import '../playback.dart';
import '../settings.dart';
import '../theme.dart';
import 'settings_page.dart';
import 'widgets.dart';

class EditorPage extends StatefulWidget {
  final Project project;
  const EditorPage({super.key, required this.project});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  late EditorController editor;
  final items = ItemScrollController();
  final editText = TextEditingController();
  final editFocus = FocusNode();
  final pageFocus = FocusNode();
  String? _boundId;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final scope = AppScope.of(context);
    editor = EditorController(project: widget.project, store: scope.store, settings: scope.settings);
    editor.addListener(_sync);
    editor.scrollRequest.addListener(_scroll);
    editText.addListener(_textChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => editor.revealActive());
  }

  @override
  void dispose() {
    editor.removeListener(_sync);
    editor.close();
    editText.dispose();
    editFocus.dispose();
    pageFocus.dispose();
    super.dispose();
  }

  /// Quando outro trecho passa a ser editado, o campo de texto troca de conteúdo e recebe o foco.
  void _sync() {
    if (editor.editingId != _boundId) {
      _boundId = editor.editingId;
      final i = editor.indexOf(_boundId);
      if (i != null) {
        final s = editor.project.segments[i];
        editText.value = TextEditingValue(
          text: s.text,
          selection: TextSelection.collapsed(offset: editor.cursor.clamp(0, s.text.length)),
        );
        WidgetsBinding.instance.addPostFrameCallback((_) => editFocus.requestFocus());
      }
    }
  }

  void _textChanged() {
    final i = editor.indexOf(_boundId);
    if (i == null) return;
    final s = editor.project.segments[i];
    editor.cursor = editText.selection.baseOffset < 0 ? s.text.length : editText.selection.baseOffset;
    final text = editText.text;
    if (text.contains('\n')) {
      final cleaned = text.replaceAll('\n', ' ').trim();
      editor.textChanged(s, cleaned);
      editor.next();
      return;
    }
    if (text != s.text) editor.textChanged(s, text);
  }

  void _scroll() {
    final r = editor.scrollRequest.value;
    if (r == null || !items.isAttached) return;
    items.scrollTo(index: r.$1, duration: const Duration(milliseconds: 300), curve: Curves.easeOut, alignment: 0.28);
  }

  Future<void> export(ExportFormat f) async {
    final bytes = editor.export(f);
    final name = '${editor.project.name}.${f.ext}';
    final dynamic saved = await FilePicker.saveFile(dialogTitle: 'Exportar', fileName: name, bytes: bytes);
    if (saved == null || Platform.isAndroid || Platform.isIOS) return;
    final path = saved is Uri ? (saved.scheme == 'file' ? saved.toFilePath() : null) : saved.toString();
    if (path != null) await File(path).writeAsBytes(bytes);
  }

  Future<void> openRaw() async {
    final text = await Navigator.of(context).push<String>(fadeRoute(RawTextPage(initial: editor.rawText, title: editor.project.name)));
    if (text != null) editor.applyRawText(text);
  }

  Future<void> openInfo() async {
    await showDialog<void>(context: context, builder: (_) => InfoDialog(project: editor.project));
    editor.changed();
    setState(() {});
  }

  void showExportMenu(BuildContext anchor) async {
    final box = anchor.findRenderObject() as RenderBox;
    final pos = box.localToGlobal(Offset(0, box.size.height + 6));
    final f = await showMenu<ExportFormat>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx - 160, pos.dy, pos.dx + box.size.width, 0),
      items: [for (final f in ExportFormat.values) PopupMenuItem(value: f, child: Text(f.title))],
    );
    if (f != null) export(f);
  }

  Map<ShortcutActivator, VoidCallback> get _shortcuts {
    final map = <ShortcutActivator, VoidCallback>{};
    void both(LogicalKeyboardKey key, VoidCallback f, {bool shift = false}) {
      map[SingleActivator(key, control: true, shift: shift)] = f;
      map[SingleActivator(key, meta: true, shift: shift)] = f;
    }

    both(LogicalKeyboardKey.enter, () => editor.perform(Command.toggle));
    both(LogicalKeyboardKey.arrowUp, () => editor.perform(Command.back));
    both(LogicalKeyboardKey.arrowDown, () => editor.perform(Command.forward));
    map[const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true)] = () => editor.perform(Command.previous);
    map[const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true)] = () => editor.perform(Command.next);
    both(LogicalKeyboardKey.keyJ, editor.goToActive);
    both(LogicalKeyboardKey.keyD, editor.markReviewed);
    both(LogicalKeyboardKey.digit1, () => editor.setSpeaker(0));
    both(LogicalKeyboardKey.digit2, () => editor.setSpeaker(1));
    both(LogicalKeyboardKey.digit3, () => editor.setSpeaker(2));
    both(LogicalKeyboardKey.keyF, editor.openFind);
    both(LogicalKeyboardKey.keyG, editor.findNext);
    both(LogicalKeyboardKey.keyE, () => export(ExportFormat.docx), shift: true);
    both(LogicalKeyboardKey.keyI, openInfo);
    both(LogicalKeyboardKey.keyW, () => Navigator.of(context).maybePop());
    both(LogicalKeyboardKey.comma, () => openSettings(context));
    both(LogicalKeyboardKey.slash, () => openShortcuts(context));
    both(LogicalKeyboardKey.minus, editor.playback.slower);
    both(LogicalKeyboardKey.equal, editor.playback.faster);
    map[const SingleActivator(LogicalKeyboardKey.escape)] = () {
      if (editor.showFind) {
        editor.closeFind();
      } else {
        editFocus.unfocus();
        editor.stopEditing();
        pageFocus.requestFocus();
      }
    };
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final settings = AppScope.of(context).settings;
    return CallbackShortcuts(
      bindings: _shortcuts,
      child: Focus(
        focusNode: pageFocus,
        autofocus: true,
        child: Scaffold(
          backgroundColor: p.background,
          body: SafeArea(
            child: ListenableBuilder(
              listenable: Listenable.merge([editor, settings]),
              builder: (context, _) => LayoutBuilder(builder: (context, c) => _layout(context, c, settings)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, bool compact) {
    final pr = editor.project;
    return PageHeader(
      title: pr.name,
      subtitle: '${(pr.progress * 100).floor()}% revisado',
      leading: CircleButton(icon: Icons.arrow_back_ios_new, tooltip: 'Voltar', onTap: () => Navigator.of(context).maybePop()),
      actions: [
        CircleButton(
          icon: Icons.search,
          tooltip: 'Buscar e substituir',
          onTap: () => editor.showFind ? editor.closeFind() : editor.openFind(),
        ),
        Builder(
          builder: (anchor) => CircleButton(
            icon: Icons.more_horiz,
            tooltip: 'Mais',
            onTap: () async {
              final box = anchor.findRenderObject() as RenderBox;
              final pos = box.localToGlobal(Offset(0, box.size.height + 6));
              final choice = await showMenu<String>(
                context: context,
                position: RelativeRect.fromLTRB(pos.dx - 200, pos.dy, pos.dx + box.size.width, 0),
                items: const [
                  PopupMenuItem(value: 'export', child: ListTile(dense: true, leading: Icon(Icons.ios_share), title: Text('Exportar'))),
                  PopupMenuItem(value: 'raw', child: ListTile(dense: true, leading: Icon(Icons.article_outlined), title: Text('Editar como texto'))),
                  PopupMenuItem(value: 'info', child: ListTile(dense: true, leading: Icon(Icons.info_outline), title: Text('Informações'))),
                  PopupMenuDivider(),
                  PopupMenuItem(value: 'settings', child: ListTile(dense: true, leading: Icon(Icons.settings_outlined), title: Text('Ajustes'))),
                ],
              );
              if (!mounted) return;
              switch (choice) {
                case 'export':
                  showExportMenu(anchor);
                case 'raw':
                  openRaw();
                case 'info':
                  openInfo();
                case 'settings':
                  openSettings(context);
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _layout(BuildContext context, BoxConstraints c, AppSettings s) {
    final compact = c.maxWidth < 700;
    final hasVideo = editor.project.kind == MediaKind.video;
    final barTop = s.barPosition == 1;
    final column = s.column.points;

    Widget video({double radius = 20}) => ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: GestureDetector(
              onTap: editor.playback.toggle,
              child: Container(color: Colors.black, child: Video(controller: editor.playback.video, controls: NoVideoControls)),
            ),
          ),
        );

    Widget bar({required bool small}) => TransportBar(
          playback: editor.playback,
          separatePlay: s.playStyle == 0,
          compact: small,
          onSkip: (fwd) => editor.perform(fwd ? Command.forward : Command.back),
        );

    Widget transcript({double top = 12, double bottom = 110}) => _Transcript(
          editor: editor,
          items: items,
          editText: editText,
          editFocus: editFocus,
          compact: compact,
          topPadding: top + (editor.showFind ? 72 : 0),
          bottomPadding: bottom,
        );

    Widget withFind(Widget child) => Stack(children: [
          child,
          if (editor.showFind)
            Positioned(
              top: 8,
              left: 16,
              right: 16,
              child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: column), child: FindBar(editor: editor))),
            ),
        ]);

    Widget stackedBar(Widget list) => Stack(children: [
          list,
          Positioned(
            left: compact ? 10 : 28,
            right: compact ? 10 : 28,
            top: barTop ? 8 : null,
            bottom: barTop ? null : 12,
            child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: column), child: bar(small: compact))),
          ),
        ]);

    final header = _header(context, compact);

    // Celular: vídeo em cima, texto, barra embaixo.
    if (compact) {
      return Column(children: [
        header,
        if (hasVideo) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 8), child: video(radius: 16)),
        Expanded(child: withFind(stackedBar(transcript(top: barTop ? 80 : 8, bottom: barTop ? 24 : 100)))),
      ]);
    }

    if (hasVideo && s.videoLayout != VideoLayout.top) {
      final videoColumn = SizedBox(
        width: c.maxWidth * 0.44,
        child: Column(children: [
          if (barTop) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 0), child: bar(small: true)),
          Expanded(child: Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: video()))),
          if (!barTop) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: bar(small: true)),
        ]),
      );
      final text = Expanded(child: withFind(transcript(bottom: 32)));
      return Column(children: [
        header,
        Expanded(
          child: Row(children: s.videoLayout == VideoLayout.left ? [videoColumn, text] : [text, videoColumn]),
        ),
      ]);
    }

    return Column(children: [
      header,
      if (hasVideo)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: SizedBox(height: c.maxHeight * 0.38, child: Center(child: video())),
        ),
      Expanded(child: withFind(stackedBar(transcript(top: barTop ? 84 : 12, bottom: barTop ? 32 : 110)))),
    ]);
  }
}

class _Transcript extends StatelessWidget {
  final EditorController editor;
  final ItemScrollController items;
  final TextEditingController editText;
  final FocusNode editFocus;
  final bool compact;
  final double topPadding;
  final double bottomPadding;

  const _Transcript({
    required this.editor,
    required this.items,
    required this.editText,
    required this.editFocus,
    required this.compact,
    required this.topPadding,
    required this.bottomPadding,
  });

  @override
  Widget build(BuildContext context) {
    final s = editor.settings;
    final segments = editor.project.segments;
    return ScrollablePositionedList.builder(
      itemScrollController: items,
      itemCount: segments.length,
      padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
      itemBuilder: (context, i) => Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: s.column.points + (compact ? 24 : 56)),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 28),
            child: SegmentRow(
              key: ValueKey(segments[i].id),
              editor: editor,
              index: i,
              editText: editText,
              editFocus: editFocus,
              compact: compact,
            ),
          ),
        ),
      ),
    );
  }
}

class SegmentRow extends StatelessWidget {
  final EditorController editor;
  final int index;
  final TextEditingController editText;
  final FocusNode editFocus;
  final bool compact;

  const SegmentRow({super.key, required this.editor, required this.index, required this.editText, required this.editFocus, required this.compact});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = editor.settings;
    final colors = AppColors(s, p);
    final seg = editor.project.segments[index];
    final active = editor.activeIndex == index;
    final editing = editor.editingId == seg.id;
    final lit = !s.dimInactive || active || editing;
    final speaker = s.showSpeaker ? editor.project.speakerName(seg.speaker) : null;
    final textStyle = TextStyle(
      fontSize: compact ? s.textSize - 2 : s.textSize,
      height: 1 + s.lineSpacing / (s.textSize * 1.2) + 0.2,
      color: lit ? p.text : p.faded,
      fontFamily: fontFamily(s.font),
      fontFamilyFallback: fontFallback(s.font),
    );

    final time = s.showTimecodes
        ? InkWell(
            onTap: () => editor.playFrom(seg),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: EdgeInsets.only(top: compact ? 0 : 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(timecode(seg.start),
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: lit ? p.secondary : p.faded,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                if (s.showReviewed && seg.reviewed) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.check, size: 12, color: lit ? p.secondary : p.faded),
                ],
              ]),
            ),
          )
        : null;

    Widget body;
    if (editing) {
      body = TextField(
        controller: editText,
        focusNode: editFocus,
        maxLines: null,
        style: textStyle,
        cursorColor: p.text,
        decoration: const InputDecoration.collapsed(hintText: ''),
      );
    } else if (active && s.wordHighlight) {
      body = GestureDetector(
        onTap: () => editor.edit(seg),
        child: ValueListenableBuilder<double>(
          valueListenable: editor.playback.time,
          builder: (context, t, _) => Text.rich(_spoken(seg, t, textStyle, colors, p)),
        ),
      );
    } else {
      body = GestureDetector(
        onTap: () => editor.edit(seg),
        child: SizedBox(width: double.infinity, child: Text(seg.text.isEmpty ? ' ' : seg.text, style: textStyle)),
      );
    }

    final textColumn = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (compact && (time != null || speaker != null))
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Row(children: [
            if (time != null) time,
            if (time != null && speaker != null) const SizedBox(width: 10),
            if (speaker != null)
              Text(speaker, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: lit ? p.secondary : p.faded)),
          ]),
        )
      else if (speaker != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(speaker, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: lit ? p.secondary : p.faded)),
        ),
      body,
    ]);

    return GestureDetector(
      onLongPressStart: (d) => _menu(context, d.globalPosition, seg, editing),
      onSecondaryTapDown: (d) => _menu(context, d.globalPosition, seg, editing),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        decoration: BoxDecoration(
          color: !s.dimInactive && active ? p.highlight : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: compact || time == null
            ? textColumn
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 100, child: time),
                Expanded(child: textColumn),
              ]),
      ),
    );
  }

  TextSpan _spoken(Segment seg, double t, TextStyle style, AppColors colors, Palette p) {
    final tokens = seg.text.split(' ').where((w) => w.isNotEmpty).toList();
    if (tokens.isEmpty) return TextSpan(text: ' ', style: style);
    var current = -1;
    if (seg.words.isNotEmpty) {
      var k = -1;
      for (var i = 0; i < seg.words.length; i++) {
        if (seg.words[i].start <= t + 0.03) k = i;
      }
      if (k >= 0) {
        current = seg.words.length == tokens.length ? k : (k * tokens.length / seg.words.length).floor().clamp(0, tokens.length - 1).toInt();
      }
    } else if (seg.end > seg.start && t >= seg.start) {
      current = ((t - seg.start) / (seg.end - seg.start) * tokens.length).floor().clamp(0, tokens.length - 1).toInt();
    }
    return TextSpan(style: style, children: [
      for (var i = 0; i < tokens.length; i++) ...[
        if (i > 0) const TextSpan(text: ' '),
        TextSpan(
          text: tokens[i],
          style: i == current
              ? TextStyle(background: Paint()..color = colors.word)
              : (i > current ? TextStyle(color: p.secondary) : null),
        ),
      ],
    ]);
  }

  Future<void> _menu(BuildContext context, Offset at, Segment seg, bool editing) async {
    final pr = editor.project;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx + 1, at.dy + 1),
      items: [
        const PopupMenuItem(value: 'play', child: Text('Tocar daqui')),
        PopupMenuItem(value: 'review', child: Text(seg.reviewed ? 'Desmarcar revisado' : 'Marcar como revisado')),
        for (var i = 0; i < pr.speakers.length; i++)
          PopupMenuItem(value: 'speaker:$i', child: Text('${seg.speaker == i ? '✓ ' : ''}${pr.speakers[i]}')),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'split', enabled: editing, child: const Text('Dividir no cursor')),
        PopupMenuItem(value: 'merge', enabled: index > 0, child: const Text('Juntar com o trecho de cima')),
      ],
    );
    if (choice == null) return;
    if (choice == 'play') editor.playFrom(seg);
    if (choice == 'review') editor.toggleReviewed(seg);
    if (choice.startsWith('speaker:')) editor.setSpeaker(int.parse(choice.split(':')[1]), seg);
    if (choice == 'split') editor.split();
    if (choice == 'merge') editor.mergeWithPrevious(seg);
  }
}

// MARK: Barra de tempo

class TransportBar extends StatefulWidget {
  final Playback playback;
  final bool separatePlay;
  final bool compact;
  final ValueChanged<bool> onSkip;
  const TransportBar({super.key, required this.playback, required this.separatePlay, required this.compact, required this.onSkip});

  @override
  State<TransportBar> createState() => _TransportBarState();
}

class _TransportBarState extends State<TransportBar> {
  double? scrub;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context).settings;
    final colors = AppColors(s, p);
    final pb = widget.playback;
    final skip = s.skipInterval;
    IconData skipIcon(bool fwd) {
      switch (skip) {
        case 5:
          return fwd ? Icons.forward_5 : Icons.replay_5;
        case 10:
          return fwd ? Icons.forward_10 : Icons.replay_10;
        case 30:
          return fwd ? Icons.forward_30 : Icons.replay_30;
        default:
          return fwd ? Icons.forward : Icons.replay;
      }
    }

    Widget iconButton(IconData icon, VoidCallback onTap, String tip, {double size = 22, Color? color}) => IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(icon, size: size, color: color ?? p.text),
          visualDensity: VisualDensity.compact,
        );

    return ListenableBuilder(
      listenable: pb,
      builder: (context, _) {
        final playIcon = pb.playing ? Icons.pause_rounded : Icons.play_arrow_rounded;
        final capsule = Glass(
          radius: 28,
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.only(left: 6, right: 10),
              child: Row(children: [
                iconButton(skipIcon(false), () => widget.onSkip(false), 'Voltar $skip s'),
                if (!widget.separatePlay)
                  iconButton(playIcon, pb.toggle, pb.playing ? 'Pausar' : 'Tocar', size: 28, color: colors.playNeutral ? p.text : colors.play),
                iconButton(skipIcon(true), () => widget.onSkip(true), 'Avançar $skip s'),
                const SizedBox(width: 6),
                Expanded(
                  child: ValueListenableBuilder<double>(
                    valueListenable: pb.time,
                    builder: (context, t, _) {
                      final max = pb.duration > 1 ? pb.duration : 1.0;
                      final value = (scrub ?? t).clamp(0.0, max);
                      final style = TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.secondary,
                          fontFeatures: const [FontFeature.tabularFigures()]);
                      return Row(children: [
                        Text(timecode(value), style: style),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 4,
                              activeTrackColor: colors.bar,
                              inactiveTrackColor: p.separator,
                              thumbColor: Colors.white,
                              overlayShape: SliderComponentShape.noOverlay,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9, elevation: 2),
                            ),
                            child: Slider(
                              value: value,
                              max: max,
                              onChanged: (v) => setState(() => scrub = v),
                              onChangeEnd: (v) {
                                pb.seek(v);
                                setState(() => scrub = null);
                              },
                            ),
                          ),
                        ),
                        if (!widget.compact) Text(timecode(pb.duration), style: style),
                      ]);
                    },
                  ),
                ),
                PopupMenuButton<double>(
                  tooltip: 'Velocidade',
                  initialValue: pb.rate,
                  onSelected: pb.setRate,
                  itemBuilder: (_) => [for (final r in Playback.rates.reversed) PopupMenuItem(value: r, child: Text(rateLabel(r)))],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                    child: Text(rateLabel(pb.rate), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
                  ),
                ),
              ]),
            ),
          ),
        );
        if (!widget.separatePlay) return capsule;
        return Row(children: [
          CircleButton(
            icon: playIcon,
            size: 56,
            tooltip: pb.playing ? 'Pausar' : 'Tocar',
            fill: colors.playNeutral ? null : colors.play,
            iconColor: colors.playNeutral ? p.text : ColorChoice.on(colors.play),
            onTap: pb.toggle,
          ),
          const SizedBox(width: 12),
          Expanded(child: capsule),
        ]);
      },
    );
  }
}

// MARK: Busca

class FindBar extends StatefulWidget {
  final EditorController editor;
  const FindBar({super.key, required this.editor});

  @override
  State<FindBar> createState() => _FindBarState();
}

class _FindBarState extends State<FindBar> {
  late final query = TextEditingController(text: widget.editor.query);
  late final replacement = TextEditingController(text: widget.editor.replacement);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final e = widget.editor;
    final style = TextStyle(fontSize: 16, color: p.text);
    InputDecoration deco(String hint) => InputDecoration.collapsed(hintText: hint, hintStyle: TextStyle(color: p.tertiary));
    return Glass(
      radius: 28,
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.only(left: 18, right: 6),
          child: Row(children: [
            Icon(Icons.search, size: 20, color: p.secondary),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: query,
                autofocus: true,
                style: style,
                decoration: deco('Buscar'),
                onChanged: (v) => setState(() => e.query = v),
                onSubmitted: (_) => e.findNext(),
              ),
            ),
            if (e.query.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text('${e.matchCount}', style: TextStyle(fontSize: 13, color: p.secondary)),
              ),
            Container(width: 1, height: 22, color: p.separator, margin: const EdgeInsets.symmetric(horizontal: 8)),
            Expanded(
              child: TextField(
                controller: replacement,
                style: style,
                decoration: deco('Substituir por'),
                onChanged: (v) => e.replacement = v,
                onSubmitted: (_) => setState(() => e.replaceAll()),
              ),
            ),
            IconButton(onPressed: e.closeFind, icon: Icon(Icons.close, size: 18, color: p.text), tooltip: 'Fechar'),
          ]),
        ),
      ),
    );
  }
}

// MARK: Texto cru

class RawTextPage extends StatefulWidget {
  final String initial;
  final String title;
  const RawTextPage({super.key, required this.initial, required this.title});

  @override
  State<RawTextPage> createState() => _RawTextPageState();
}

class _RawTextPageState extends State<RawTextPage> {
  late final text = TextEditingController(text: widget.initial);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context).settings;
    final colors = AppColors(s, p);
    void save() => Navigator.pop(context, text.text);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): save,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): save,
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.pop(context),
      },
      child: Scaffold(
        backgroundColor: p.background,
        body: SafeArea(
          child: Column(children: [
            PageHeader(
              title: widget.title,
              subtitle: 'Texto',
              leading: CircleButton(icon: Icons.close, tooltip: 'Descartar', onTap: () => Navigator.pop(context)),
              actions: [
                CircleButton(icon: Icons.check, tooltip: 'Salvar', fill: colors.button, iconColor: colors.onButton, onTap: save),
              ],
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: TextField(
                      controller: text,
                      autofocus: true,
                      expands: true,
                      maxLines: null,
                      style: TextStyle(fontSize: s.textSize - 2, height: 1.45, color: p.text,
                          fontFamily: fontFamily(s.font), fontFamilyFallback: fontFallback(s.font)),
                      decoration: const InputDecoration.collapsed(hintText: ''),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// MARK: Informações

class InfoDialog extends StatefulWidget {
  final Project project;
  const InfoDialog({super.key, required this.project});

  @override
  State<InfoDialog> createState() => _InfoDialogState();
}

class _InfoDialogState extends State<InfoDialog> {
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final pr = widget.project;
    InputDecoration deco(String hint) => InputDecoration.collapsed(hintText: hint, hintStyle: TextStyle(color: p.tertiary));
    return Dialog(
      backgroundColor: p.background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PageHeader(
              title: 'Informações',
              leading: CircleButton(icon: Icons.close, tooltip: 'Fechar', onTap: () => Navigator.pop(context)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(children: [
                const SizedBox(height: 12),
                const SectionLabel('Entrevistado'),
                CardBox(children: [
                  CardRow(
                    child: TextFormField(
                      initialValue: pr.name,
                      style: TextStyle(fontSize: 16, color: p.text),
                      decoration: deco('Nome'),
                      onChanged: (v) => pr.name = v,
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                const SectionLabel('Falantes'),
                CardBox(children: [
                  for (var i = 0; i < pr.speakers.length; i++)
                    CardRow(
                      child: Row(children: [
                        SizedBox(width: 44, child: Text('Ctrl ${i + 1}', style: TextStyle(fontSize: 12, color: p.tertiary))),
                        Expanded(
                          child: TextFormField(
                            initialValue: pr.speakers[i],
                            style: TextStyle(fontSize: 16, color: p.text),
                            decoration: deco('Falante ${i + 1}'),
                            onChanged: (v) => pr.speakers[i] = v,
                          ),
                        ),
                      ]),
                    ),
                  CardRow(
                    onTap: () => setState(() => pr.speakers.add('Falante ${pr.speakers.length + 1}')),
                    child: Row(children: [
                      SizedBox(width: 44, child: Icon(Icons.add, size: 18, color: p.secondary)),
                      Text('Adicionar falante', style: TextStyle(color: p.secondary)),
                    ]),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
