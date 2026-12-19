import 'package:uuid/uuid.dart';

const _uuid = Uuid();

String newId() => _uuid.v4().toUpperCase();

double toDouble(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

class Word {
  double start;
  double end;
  String text;

  Word(this.start, this.end, this.text);

  Map<String, dynamic> toJson() => {'start': start, 'end': end, 'text': text};

  factory Word.fromJson(Map<String, dynamic> j) =>
      Word(toDouble(j['start']), toDouble(j['end']), (j['text'] ?? '') as String);
}

class Segment {
  final String id;
  double start;
  double end;
  String text;
  int? speaker;
  bool reviewed;
  List<Word> words;

  Segment({
    String? id,
    required this.start,
    required this.end,
    required this.text,
    this.speaker,
    this.reviewed = false,
    List<Word>? words,
  })  : id = id ?? newId(),
        words = words ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'start': start,
        'end': end,
        'text': text,
        if (speaker != null) 'speaker': speaker,
        'reviewed': reviewed,
        'words': words.map((w) => w.toJson()).toList(),
      };

  factory Segment.fromJson(Map<String, dynamic> j) => Segment(
        id: j['id'] as String?,
        start: toDouble(j['start']),
        end: toDouble(j['end']),
        text: (j['text'] ?? '') as String,
        speaker: (j['speaker'] as num?)?.toInt(),
        reviewed: (j['reviewed'] ?? false) as bool,
        words: ((j['words'] as List?) ?? [])
            .whereType<Map>()
            .map((w) => Word.fromJson(Map<String, dynamic>.from(w)))
            .toList(),
      );
}

enum MediaKind { audio, video }

/// Mesmo formato de arquivo do app de iPad e Mac: dá para levar um projeto de um aparelho para outro.
class Project {
  final String id;
  String name;
  String mediaFile;
  MediaKind kind;
  double duration;
  DateTime created;
  DateTime modified;
  List<String> speakers;
  List<Segment> segments;
  double position;

  static const defaultSpeakers = ['Entrevistador', 'Entrevistado'];

  Project({
    String? id,
    required this.name,
    required this.mediaFile,
    required this.kind,
    required this.duration,
    List<String>? speakers,
    required this.segments,
    this.position = 0,
    DateTime? created,
    DateTime? modified,
  })  : id = id ?? newId(),
        speakers = speakers ?? List.of(defaultSpeakers),
        created = created ?? DateTime.now(),
        modified = modified ?? DateTime.now();

  int get reviewedCount => segments.where((s) => s.reviewed).length;

  double get progress => segments.isEmpty ? 0 : reviewedCount / segments.length;

  String? speakerName(int? i) {
    if (i == null || i < 0 || i >= speakers.length) return null;
    final name = speakers[i].trim();
    return name.isEmpty ? null : name;
  }

  // As datas seguem o padrão do Swift: segundos desde 1º de janeiro de 2001.
  static const _appleEpoch = 978307200.0;
  static double _toApple(DateTime d) => d.millisecondsSinceEpoch / 1000 - _appleEpoch;
  static DateTime _fromApple(dynamic v) =>
      DateTime.fromMillisecondsSinceEpoch(((toDouble(v) + _appleEpoch) * 1000).round());

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'mediaFile': mediaFile,
        'kind': kind.name,
        'duration': duration,
        'created': _toApple(created),
        'modified': _toApple(modified),
        'speakers': speakers,
        'segments': segments.map((s) => s.toJson()).toList(),
        'position': position,
      };

  factory Project.fromJson(Map<String, dynamic> j) => Project(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        mediaFile: (j['mediaFile'] ?? '') as String,
        kind: j['kind'] == 'video' ? MediaKind.video : MediaKind.audio,
        duration: toDouble(j['duration']),
        speakers: ((j['speakers'] as List?) ?? defaultSpeakers).map((e) => '$e').toList(),
        segments: ((j['segments'] as List?) ?? [])
            .whereType<Map>()
            .map((s) => Segment.fromJson(Map<String, dynamic>.from(s)))
            .toList(),
        position: toDouble(j['position']),
        created: j['created'] == null ? null : _fromApple(j['created']),
        modified: j['modified'] == null ? null : _fromApple(j['modified']),
      );
}

String timecode(double t) {
  final int s = t.isFinite && t > 0 ? t.floor() : 0;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(s ~/ 3600)}:${two((s % 3600) ~/ 60)}:${two(s % 60)}';
}
