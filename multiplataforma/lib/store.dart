import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'parser.dart';

/// Guarda cada transcrição numa pasta própria: projeto.json + a mídia.
/// O formato é o mesmo do app de iPad e Mac.
class Store extends ChangeNotifier {
  late Directory root;
  List<Project> projects = [];

  static const videoExtensions = {'mp4', 'mov', 'm4v', 'mkv', 'webm', 'avi', 'wmv', 'mpg', 'mpeg', '3gp'};
  static const mediaExtensions = {
    ...videoExtensions,
    'mp3', 'm4a', 'aac', 'wav', 'aiff', 'aif', 'flac', 'ogg', 'oga', 'opus', 'wma', 'amr', 'caf', 'weba',
  };
  static const transcriptExtensions = {'json', 'srt', 'vtt', 'txt', 'tsv', 'lrc'};

  Future<void> init() async {
    final docs = await getApplicationDocumentsDirectory();
    root = Directory(p.join(docs.path, 'Transcrições'));
    await root.create(recursive: true);
    await load();
  }

  Directory folder(Project pr) => Directory(p.join(root.path, pr.id));
  String mediaPath(Project pr) => p.join(folder(pr).path, pr.mediaFile);

  Project? project(String id) {
    for (final pr in projects) {
      if (pr.id == id) return pr;
    }
    return null;
  }

  Future<void> load() async {
    final list = <Project>[];
    if (await root.exists()) {
      await for (final entry in root.list()) {
        if (entry is! Directory) continue;
        final f = File(p.join(entry.path, 'projeto.json'));
        if (!await f.exists()) continue;
        try {
          list.add(Project.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>));
        } catch (_) {}
      }
    }
    list.sort((a, b) => b.modified.compareTo(a.modified));
    projects = list;
    notifyListeners();
  }

  Future<void> save(Project pr) async {
    pr.modified = DateTime.now();
    final f = File(p.join(folder(pr).path, 'projeto.json'));
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(pr.toJson()));
    await tmp.rename(f.path);
  }

  void touch() {
    projects.sort((a, b) => b.modified.compareTo(a.modified));
    notifyListeners();
  }

  static bool isMedia(String path) => mediaExtensions.contains(p.extension(path).replaceFirst('.', '').toLowerCase());

  Future<Project> create({required String name, required String mediaSource, String? transcriptSource}) async {
    final pr = Project(name: name, mediaFile: '', kind: MediaKind.audio, duration: 0, segments: []);
    final dir = folder(pr);
    await dir.create(recursive: true);
    try {
      final ext = p.extension(mediaSource).replaceFirst('.', '').toLowerCase();
      pr.mediaFile = 'midia.${ext.isEmpty ? 'mp3' : ext}';
      await File(mediaSource).copy(mediaPath(pr));

      var segments = <Segment>[];
      if (transcriptSource != null) {
        final bytes = await File(transcriptSource).readAsBytes();
        String text;
        try {
          text = utf8.decode(bytes);
        } catch (_) {
          text = latin1.decode(bytes);
        }
        segments = TranscriptParser.parse(text, p.extension(transcriptSource).replaceFirst('.', '').toLowerCase());
      }

      final probe = await _probe(mediaPath(pr));
      pr.duration = probe.$1;
      pr.kind = probe.$2 || videoExtensions.contains(ext) ? MediaKind.video : MediaKind.audio;

      TranscriptParser.distribute(segments, pr.duration);
      if (segments.isEmpty) {
        segments = [Segment(start: 0, end: pr.duration > 1 ? pr.duration : 1, text: '')];
      } else if (pr.duration > segments.last.start && segments.last.end < segments.last.start + 1) {
        segments.last.end = pr.duration;
      }
      final maxSpeaker = segments.map((s) => s.speaker ?? -1).fold<int>(-1, (a, b) => a > b ? a : b);
      while (pr.speakers.length <= maxSpeaker) {
        pr.speakers.add('Falante ${pr.speakers.length + 1}');
      }
      pr.segments = segments;
      await save(pr);
      projects.insert(0, pr);
      notifyListeners();
      return pr;
    } catch (e) {
      await dir.delete(recursive: true).catchError((_) => dir);
      rethrow;
    }
  }

  /// Duração e se tem imagem, lidos pelo próprio tocador.
  Future<(double, bool)> _probe(String path) async {
    final player = Player();
    try {
      await player.open(Media(path), play: false);
      final d = await player.stream.duration
          .firstWhere((d) => d > Duration.zero)
          .timeout(const Duration(seconds: 8), onTimeout: () => Duration.zero);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final hasVideo = player.state.tracks.video.any((t) => t.id != 'auto' && t.id != 'no');
      return (d.inMilliseconds / 1000, hasVideo);
    } finally {
      await player.dispose();
    }
  }

  /// Transcrição de teste: áudio e JSON do Whisper que vêm dentro do app.
  Future<Project> createSample() async {
    final tmp = await getTemporaryDirectory();
    final audio = File(p.join(tmp.path, 'exemplo.mp3'));
    final json = File(p.join(tmp.path, 'exemplo_transcricao.json'));
    await audio.writeAsBytes((await rootBundle.load('assets/exemplo.mp3')).buffer.asUint8List());
    await json.writeAsString(await rootBundle.loadString('assets/exemplo_transcricao.json'));
    final pr = await create(name: 'Transcrição de teste', mediaSource: audio.path, transcriptSource: json.path);
    for (var i = 0; i < pr.segments.length; i++) {
      final s = pr.segments[i];
      if (s.text.isNotEmpty) s.text = s.text[0].toUpperCase() + s.text.substring(1);
      if (i < 8) s.speaker = i % 2;
    }
    await save(pr);
    return pr;
  }

  Future<void> delete(Project pr) async {
    final dir = folder(pr);
    if (await dir.exists()) await dir.delete(recursive: true);
    projects.removeWhere((x) => x.id == pr.id);
    notifyListeners();
  }
}
