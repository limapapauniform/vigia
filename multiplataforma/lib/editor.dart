import 'dart:async';

import 'package:flutter/foundation.dart';

import 'export.dart';
import 'models.dart';
import 'playback.dart';
import 'settings.dart';
import 'store.dart';

enum Command { toggle, back, forward, previous, next }

/// Estado do editor: trecho que toca, trecho em edição, busca, edição estrutural e salvamento.
class EditorController extends ChangeNotifier {
  final Project project;
  final Store store;
  final AppSettings settings;
  late final Playback playback;

  int? activeIndex;
  String? editingId;
  int cursor = 0;

  /// Pedido de rolagem para um índice; a tela observa e rola.
  final ValueNotifier<(int, int)?> scrollRequest = ValueNotifier(null);
  int _scrollToken = 0;

  bool showFind = false;
  String query = '';
  String replacement = '';

  List<double> _starts = [];
  Timer? _saveTimer;
  Timer? _typingResume;
  (Command, DateTime)? _lastCommand;

  EditorController({required this.project, required this.store, required this.settings}) {
    playback = Playback(settings);
    playback.onTick = _timeChanged;
    _rebuildIndex();
    playback.open(store.mediaPath(project), start: project.position);
  }

  void _rebuildIndex() {
    _starts = project.segments.map((s) => s.start).toList();
    _timeChanged(playback.time.value);
  }

  void _timeChanged(double t) {
    if (_starts.isEmpty) return;
    var lo = 0, hi = _starts.length - 1, found = 0;
    while (lo <= hi) {
      final mid = (lo + hi) ~/ 2;
      if (_starts[mid] <= t + 0.02) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    if (found == activeIndex) return;
    activeIndex = found;
    if (editingId == null && playback.playing && settings.followAudio) _requestScroll(found);
    notifyListeners();
  }

  void _requestScroll(int index) {
    _scrollToken++;
    scrollRequest.value = (index, _scrollToken);
  }

  int? indexOf(String? id) {
    if (id == null) return null;
    final i = project.segments.indexWhere((s) => s.id == id);
    return i < 0 ? null : i;
  }

  int? get currentIndex => indexOf(editingId) ?? activeIndex;

  // MARK: Comandos

  /// O mesmo atalho pode chegar por dois caminhos; só a primeira vez conta.
  void perform(Command c) {
    final last = _lastCommand;
    if (last != null && last.$1 == c && DateTime.now().difference(last.$2).inMilliseconds < 80) return;
    _lastCommand = (c, DateTime.now());
    final skip = settings.skipInterval.toDouble();
    switch (c) {
      case Command.toggle:
        playback.toggle();
      case Command.back:
        playback.skip(-skip);
      case Command.forward:
        playback.skip(skip);
      case Command.previous:
        previous();
      case Command.next:
        next();
    }
  }

  void userTyped() {
    if (!settings.pauseWhileTyping) return;
    if (playback.playing || _typingResume != null) {
      if (playback.playing) playback.pause();
      _typingResume?.cancel();
      _typingResume = Timer(const Duration(milliseconds: 1200), () {
        playback.play();
        _typingResume = null;
      });
    }
  }

  // MARK: Navegação

  void focusIndex(int i) {
    if (i < 0 || i >= project.segments.length) return;
    editingId = project.segments[i].id;
    cursor = project.segments[i].text.length;
    _requestScroll(i);
    notifyListeners();
  }

  void edit(Segment s) {
    editingId = s.id;
    cursor = s.text.length;
    notifyListeners();
  }

  void stopEditing() {
    if (editingId == null) return;
    editingId = null;
    notifyListeners();
  }

  void next() => focusIndex((currentIndex ?? -1) + 1);
  void previous() => focusIndex(((currentIndex ?? 1) - 1).clamp(0, project.segments.length - 1));
  void goToActive() => focusIndex(activeIndex ?? 0);
  void revealActive() {
    if (activeIndex != null) _requestScroll(activeIndex!);
  }

  void playFrom(Segment s) {
    playback.seek(s.start);
    playback.play();
  }

  // MARK: Edição

  void textChanged(Segment s, String text) {
    s.text = text;
    userTyped();
    changed();
  }

  void markReviewed() {
    final i = currentIndex;
    if (i == null) return;
    final s = project.segments[i];
    s.reviewed = !s.reviewed;
    changed();
    if (s.reviewed) {
      focusIndex(i + 1);
    } else {
      notifyListeners();
    }
  }

  void toggleReviewed(Segment s) {
    s.reviewed = !s.reviewed;
    changed();
    notifyListeners();
  }

  void setSpeaker(int n, [Segment? segment]) {
    final s = segment ?? (currentIndex == null ? null : project.segments[currentIndex!]);
    if (s == null || n >= project.speakers.length) return;
    s.speaker = s.speaker == n ? null : n;
    changed();
    notifyListeners();
  }

  void split() {
    final i = indexOf(editingId);
    if (i == null) return;
    final s = project.segments[i];
    final length = s.text.length;
    if (cursor <= 0 || cursor >= length) return;
    final head = s.text.substring(0, cursor).trim();
    final tail = s.text.substring(cursor).trim();
    if (head.isEmpty || tail.isEmpty) return;
    final wordIndex = head.split(RegExp(r'\s+')).length;
    var t = s.start + (s.end - s.start) * cursor / length;
    if (wordIndex > 0 && wordIndex < s.words.length) t = s.words[wordIndex].start;
    t = t.clamp(s.start + 0.01, s.end - 0.01 > s.start + 0.01 ? s.end - 0.01 : s.start + 0.01).toDouble();
    final tailSegment = Segment(start: t, end: s.end, text: tail, speaker: s.speaker,
        words: s.words.where((w) => w.start >= t).toList());
    s.text = head;
    s.end = t;
    s.words = s.words.where((w) => w.start < t).toList();
    s.reviewed = false;
    project.segments.insert(i + 1, tailSegment);
    _rebuildIndex();
    changed();
    focusIndex(i + 1);
  }

  void mergeWithPrevious(Segment s) {
    final i = indexOf(s.id);
    if (i == null || i == 0) return;
    final prev = project.segments[i - 1];
    prev.text = [prev.text, s.text].where((t) => t.isNotEmpty).join(' ');
    if (s.end > prev.end) prev.end = s.end;
    prev.words = [...prev.words, ...s.words];
    prev.reviewed = prev.reviewed && s.reviewed;
    project.segments.removeAt(i);
    _rebuildIndex();
    changed();
    focusIndex(i - 1);
  }

  // MARK: Busca

  RegExp? get _pattern => query.isEmpty ? null : RegExp(RegExp.escape(query), caseSensitive: false);

  int get matchCount {
    final re = _pattern;
    if (re == null) return 0;
    return project.segments.fold(0, (a, s) => a + re.allMatches(s.text).length);
  }

  void openFind() {
    showFind = true;
    notifyListeners();
  }

  void closeFind() {
    showFind = false;
    notifyListeners();
  }

  void findNext() {
    final re = _pattern;
    if (re == null) return;
    final n = project.segments.length;
    final start = (currentIndex ?? -1) + 1;
    for (var k = 0; k < n; k++) {
      final i = (start + k) % n;
      if (re.hasMatch(project.segments[i].text)) {
        focusIndex(i);
        return;
      }
    }
  }

  int replaceAll() {
    final re = _pattern;
    if (re == null) return 0;
    var total = 0;
    for (final s in project.segments) {
      final n = re.allMatches(s.text).length;
      if (n > 0) {
        s.text = s.text.replaceAll(re, replacement);
        total += n;
      }
    }
    if (total > 0) {
      changed();
      notifyListeners();
    }
    return total;
  }

  // MARK: Arquivo

  Uint8List export(ExportFormat f) {
    saveNow();
    return Exporter.data(project, f, settings.exportOptions);
  }

  String get rawText => RawText.make(project);

  void applyRawText(String text) {
    RawText.apply(text, project);
    editingId = null;
    _rebuildIndex();
    changed();
    notifyListeners();
  }

  void changed() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), saveNow);
  }

  void saveNow() {
    _saveTimer?.cancel();
    project.position = playback.time.value;
    store.save(project);
  }

  void close() {
    saveNow();
    _typingResume?.cancel();
    playback.dispose();
    scrollRequest.dispose();
  }
}
