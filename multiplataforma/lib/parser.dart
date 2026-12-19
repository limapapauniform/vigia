import 'dart:convert';

import 'models.dart';

class TranscriptException implements Exception {
  final String message;
  TranscriptException(this.message);
  @override
  String toString() => message;
}

/// Lê transcrições em quase todo formato comum (o mesmo leitor do app de iPad):
/// JSON do Whisper (openai-whisper, mlx, faster-whisper, WhisperX, whisper.cpp, insanely-fast-whisper),
/// ElevenLabs, AssemblyAI, Deepgram, SRT, WebVTT, TSV, LRC, TXT com tempos e texto puro.
class TranscriptParser {
  static List<Segment> parse(String text, String ext) {
    final trimmed = text.trim();
    List<Segment> result;
    final looksJson = trimmed.startsWith('{') || (trimmed.startsWith('[') && trimmed.substring(1).trimLeft().startsWith('{'));
    if (ext == 'json' || looksJson) {
      result = parseJson(trimmed);
    } else if (ext == 'tsv' || trimmed.toLowerCase().startsWith('start\tend')) {
      result = parseTsv(text);
    } else if (ext == 'srt' || ext == 'vtt' || trimmed.contains('-->')) {
      result = parseCues(text);
    } else {
      result = parseText(text);
    }
    result = result.where((s) => s.text.isNotEmpty).toList()..sort((a, b) => a.start.compareTo(b.start));
    for (var i = 0; i < result.length; i++) {
      if (result[i].end <= result[i].start) {
        result[i].end = i + 1 < result.length
            ? (result[i + 1].start > result[i].start ? result[i + 1].start : result[i].start)
            : result[i].start;
      }
    }
    if (result.isEmpty) throw TranscriptException('A transcrição está vazia.');
    return result;
  }

  // MARK: JSON

  static List<Segment> parseJson(String text) {
    dynamic root;
    try {
      root = jsonDecode(text);
    } catch (_) {
      throw TranscriptException('Não foi possível ler a transcrição.');
    }
    final labels = <String>[];
    int? speakerIndex(dynamic v) {
      if (v == null) return null;
      final label = '$v';
      final i = labels.indexOf(label);
      if (i >= 0) return i;
      labels.add(label);
      return labels.length - 1;
    }

    if (root is Map) {
      final dict = Map<String, dynamic>.from(root);
      final utterances = dict['utterances'];
      if (utterances is List && utterances.isNotEmpty) {
        final ms = dict.containsKey('audio_duration') ||
            dict.containsKey('acoustic_model') ||
            dict.containsKey('language_model') ||
            utterances.any((u) => u is Map && u['start'] is num && (u['start'] as num) > 3600 * 6);
        final scale = ms ? 0.001 : 1.0;
        return utterances.whereType<Map>().map((u) {
          final words = ((u['words'] as List?) ?? []).whereType<Map>().where((w) => w['start'] != null).map((w) {
            return Word(toDouble(w['start']) * scale, toDouble(w['end']) * scale,
                '${w['text'] ?? w['punctuated_word'] ?? w['word'] ?? ''}'.trim());
          }).toList();
          return Segment(
            start: toDouble(u['start']) * scale,
            end: toDouble(u['end'] ?? u['start']) * scale,
            text: clean('${u['text'] ?? u['transcript'] ?? ''}'),
            speaker: speakerIndex(u['speaker']),
            words: words,
          );
        }).toList();
      }
      final results = dict['results'];
      if (results is Map) {
        final utt = results['utterances'];
        if (utt is List && utt.isNotEmpty) {
          return utt.whereType<Map>().map((u) => Segment(
                start: toDouble(u['start']),
                end: toDouble(u['end'] ?? u['start']),
                text: clean('${u['transcript'] ?? ''}'),
                speaker: speakerIndex(u['speaker']),
              )).toList();
        }
        final channels = results['channels'];
        if (channels is List && channels.isNotEmpty) {
          final alts = (channels.first as Map)['alternatives'];
          if (alts is List && alts.isNotEmpty) {
            final words = (alts.first as Map)['words'];
            if (words is List) {
              return groupWords(words.whereType<Map>().where((w) => w['start'] != null).map((w) => RawWord(
                    toDouble(w['start']),
                    toDouble(w['end']),
                    '${w['punctuated_word'] ?? w['word'] ?? ''}',
                    speakerIndex(w['speaker']),
                  )).toList());
            }
          }
        }
      }
      for (final key in ['segments', 'transcription', 'chunks']) {
        final list = dict[key];
        if (list is List) return _segments(list, speakerIndex);
      }
      final speakers = dict['speakers'];
      if (speakers is List && speakers.isNotEmpty && speakers.first is Map && (speakers.first as Map).containsKey('timestamp')) {
        return _segments(speakers, speakerIndex);
      }
      final words = dict['words'];
      if (words is List) {
        final scale = dict.containsKey('audio_duration') ? 0.001 : 1.0;
        return groupWords(words.whereType<Map>().where((w) {
          final type = w['type'];
          return (type == null || type == 'word') && w['start'] != null;
        }).map((w) => RawWord(
              toDouble(w['start']) * scale,
              toDouble(w['end']) * scale,
              '${w['text'] ?? w['word'] ?? w['punctuated_word'] ?? ''}',
              speakerIndex(w['speaker_id'] ?? w['speaker']),
            )).toList());
      }
    } else if (root is List) {
      return _segments(root, speakerIndex);
    }
    throw TranscriptException('Não foi possível ler a transcrição.');
  }

  static List<Segment> _segments(List items, int? Function(dynamic) speakerIndex) {
    final out = <Segment>[];
    for (final raw in items.whereType<Map>()) {
      final item = Map<String, dynamic>.from(raw);
      double? start = item['start'] == null ? null : toDouble(item['start']);
      double? end = item['end'] == null ? null : toDouble(item['end']);
      if (start == null && item['offsets'] is Map) {
        start = toDouble(item['offsets']['from']) / 1000;
        end = toDouble(item['offsets']['to']) / 1000;
      }
      if (start == null && item['timestamps'] is Map) {
        start = clock('${item['timestamps']['from']}');
        end = clock('${item['timestamps']['to']}');
      }
      if (start == null && item['timestamp'] is List && (item['timestamp'] as List).isNotEmpty) {
        final pair = item['timestamp'] as List;
        start = pair[0] == null ? null : toDouble(pair[0]);
        end = pair.length > 1 && pair[1] != null ? toDouble(pair[1]) : null;
      }
      if (start == null) continue;
      final words = <Word>[];
      final list = item['words'];
      if (list is List) {
        for (final w in list) {
          if (w is Map && w['start'] != null && w['end'] != null) {
            words.add(Word(toDouble(w['start']), toDouble(w['end']), '${w['word'] ?? w['text'] ?? ''}'.trim()));
          } else if (w is List && w.length >= 3) {
            words.add(Word(toDouble(w[0]), toDouble(w[1]), '${w[2]}'.trim()));
          }
        }
      }
      out.add(Segment(
        start: start,
        end: end ?? start,
        text: clean('${item['text'] ?? item['transcript'] ?? ''}'),
        speaker: speakerIndex(item['speaker']),
        words: words,
      ));
    }
    return out;
  }

  /// Junta palavras soltas em trechos: muda quando muda o falante, numa pausa longa
  /// ou no fim de uma frase depois de alguns segundos.
  static List<Segment> groupWords(List<RawWord> words) {
    final out = <Segment>[];
    var current = <RawWord>[];
    void flush() {
      if (current.isEmpty) return;
      out.add(Segment(
        start: current.first.start,
        end: current.last.end,
        text: clean(current.map((w) => w.text.trim()).where((t) => t.isNotEmpty).join(' ')),
        speaker: current.first.speaker,
        words: current.map((w) => Word(w.start, w.end, w.text.trim())).toList(),
      ));
      current = [];
    }

    for (final w in words) {
      if (current.isNotEmpty) {
        final last = current.last;
        final first = current.first;
        final t = last.text.trim();
        final sentenceEnd = t.isNotEmpty && '.?!…'.contains(t[t.length - 1]);
        if (w.speaker != first.speaker ||
            w.start - last.end > 1.2 ||
            (sentenceEnd && last.end - first.start > 4) ||
            last.end - first.start > 20) {
          flush();
        }
      }
      current.add(w);
    }
    flush();
    return out;
  }

  // MARK: SRT / VTT

  static List<Segment> parseCues(String text) {
    final lines = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    final out = <Segment>[];
    Segment? current;
    var body = <String>[];
    void flush() {
      if (current != null) {
        current!.text = clean(stripTags(body.join(' ')));
        out.add(current!);
      }
      current = null;
      body = [];
    }

    for (final raw in lines) {
      final line = raw.trim();
      if (line.contains('-->')) {
        flush();
        final parts = line.split('-->');
        if (parts.length != 2) continue;
        final s = clock(parts[0]);
        final e = clock(parts[1].trim().split(' ').first);
        if (s == null || e == null) continue;
        current = Segment(start: s, end: e, text: '');
      } else if (line.isEmpty) {
        flush();
      } else if (current != null) {
        body.add(line);
      }
    }
    flush();
    return out;
  }

  // MARK: TSV

  static List<Segment> parseTsv(String text) {
    final out = <Segment>[];
    for (final line in text.split(RegExp(r'\r?\n'))) {
      final cols = line.split('\t');
      if (cols.length < 3) continue;
      double? sec(String s) => s.contains(':') ? clock(s) : (double.tryParse(s.trim()) == null ? null : double.parse(s.trim()) / 1000);
      final s = sec(cols[0]);
      final e = sec(cols[1]);
      if (s == null || e == null) continue;
      out.add(Segment(start: s, end: e, text: clean(cols.sublist(2).join(' '))));
    }
    return out;
  }

  // MARK: TXT, LRC e texto puro

  static final _timed = RegExp(r'^\[?(\d{1,2}:\d{2}(?::\d{2})?(?:[.,]\d+)?)\]?\s*[-–—]?\s*(.*)$');
  static final _lrcTag = RegExp(r'^\[[A-Za-z]+:[^\]]*\]$');

  static List<Segment> parseText(String text) {
    final out = <Segment>[];
    var sawTime = false;
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (_lrcTag.hasMatch(line)) continue;
      if (line.isEmpty) {
        if (!sawTime && out.isNotEmpty && out.last.text.isNotEmpty) out.add(Segment(start: 0, end: 0, text: ''));
        continue;
      }
      final m = _timed.firstMatch(line);
      final t = m == null ? null : clock(m.group(1)!);
      if (m != null && t != null) {
        sawTime = true;
        out.add(Segment(start: t, end: t, text: clean(m.group(2) ?? '')));
      } else if (out.isNotEmpty) {
        out.last.text = clean('${out.last.text} $line');
      } else {
        out.add(Segment(start: 0, end: 0, text: clean(line)));
      }
    }
    return out;
  }

  /// Texto sem nenhum tempo: espalha os parágrafos ao longo da duração da mídia.
  static void distribute(List<Segment> segments, double duration) {
    if (duration <= 0 || segments.isEmpty || segments.any((s) => s.start != 0)) return;
    final total = segments.fold<int>(0, (a, s) => a + (s.text.isEmpty ? 1 : s.text.length));
    var t = 0.0;
    for (final s in segments) {
      final length = duration * (s.text.isEmpty ? 1 : s.text.length) / total;
      s.start = t;
      s.end = t + length;
      t += length;
    }
  }

  // MARK: Ajudantes

  static double? clock(String? s) {
    if (s == null) return null;
    final parts = s.trim().replaceAll(',', '.').split(':');
    if (parts.isEmpty || parts.length > 3) return null;
    var total = 0.0;
    for (final p in parts) {
      final v = double.tryParse(p);
      if (v == null) return null;
      total = total * 60 + v;
    }
    return total;
  }

  static String clean(String s) => s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');

  static String stripTags(String s) => s.replaceAll(RegExp(r'<[^>]+>'), '');
}

class RawWord {
  final double start;
  final double end;
  final String text;
  final int? speaker;
  RawWord(this.start, this.end, this.text, this.speaker);
}
