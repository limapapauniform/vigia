import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'models.dart';
import 'parser.dart';

class ExportOptions {
  final bool timecodes;
  final bool speakers;
  final bool mergeSpeakerTurns;
  const ExportOptions({this.timecodes = true, this.speakers = true, this.mergeSpeakerTurns = true});
}

enum ExportFormat {
  docx('Word', 'docx'),
  txt('Texto', 'txt'),
  srt('Legendas SRT', 'srt'),
  vtt('Legendas WebVTT', 'vtt'),
  json('JSON (Whisper)', 'json');

  final String title;
  final String ext;
  const ExportFormat(this.title, this.ext);
}

class Turn {
  final double start;
  final double end;
  final String? speaker;
  final String text;
  Turn(this.start, this.end, this.speaker, this.text);
}

class Exporter {
  static Uint8List data(Project p, ExportFormat f, ExportOptions o) {
    switch (f) {
      case ExportFormat.docx:
        return docx(p, o);
      case ExportFormat.txt:
        return Uint8List.fromList(utf8.encode(text(p, o)));
      case ExportFormat.srt:
        return Uint8List.fromList(utf8.encode(srt(p)));
      case ExportFormat.vtt:
        return Uint8List.fromList(utf8.encode(vtt(p)));
      case ExportFormat.json:
        return Uint8List.fromList(utf8.encode(json(p)));
    }
  }

  /// Uma fala: trechos seguidos do mesmo falante, ou um trecho só quando não há falantes.
  static List<Turn> turns(Project p, ExportOptions o) {
    final segments = p.segments.where((s) => s.text.trim().isNotEmpty).toList();
    if (!o.mergeSpeakerTurns || !segments.any((s) => s.speaker != null)) {
      return segments.map((s) => Turn(s.start, s.end, o.speakers ? p.speakerName(s.speaker) : null, s.text)).toList();
    }
    final out = <Turn>[];
    var group = <Segment>[];
    int? groupSpeaker;
    void flush() {
      if (group.isEmpty) return;
      out.add(Turn(group.first.start, group.last.end, o.speakers ? p.speakerName(groupSpeaker) : null,
          group.map((s) => s.text).join(' ')));
      group = [];
    }

    for (final s in segments) {
      if (group.isNotEmpty && s.speaker != null && s.speaker != groupSpeaker) flush();
      if (group.isEmpty) groupSpeaker = s.speaker;
      group.add(s);
    }
    flush();
    return out;
  }

  static String text(Project p, ExportOptions o) {
    final lines = [p.name, ''];
    for (final t in turns(p, o)) {
      var prefix = o.timecodes ? '[${timecode(t.start)}] ' : '';
      if (t.speaker != null) prefix += '${t.speaker}: ';
      lines.add('$prefix${t.text}');
      lines.add('');
    }
    return lines.join('\n');
  }

  static String _cue(double t, String sep) {
    final ms = (t < 0 ? 0 : t * 1000).round();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(ms ~/ 3600000)}:${two((ms ~/ 60000) % 60)}:${two((ms ~/ 1000) % 60)}$sep${(ms % 1000).toString().padLeft(3, '0')}';
  }

  static String srt(Project p) {
    final b = StringBuffer();
    var i = 0;
    for (final s in p.segments.where((s) => s.text.isNotEmpty)) {
      i++;
      final speaker = p.speakerName(s.speaker);
      final end = s.end > s.start + 0.5 ? s.end : s.start + 0.5;
      b.write('$i\n${_cue(s.start, ',')} --> ${_cue(end, ',')}\n${speaker != null ? '$speaker: ' : ''}${s.text}\n\n');
    }
    return b.toString();
  }

  static String vtt(Project p) {
    final b = StringBuffer('WEBVTT\n\n');
    for (final s in p.segments.where((s) => s.text.isNotEmpty)) {
      final speaker = p.speakerName(s.speaker);
      final end = s.end > s.start + 0.5 ? s.end : s.start + 0.5;
      b.write('${_cue(s.start, '.')} --> ${_cue(end, '.')}\n${speaker != null ? '<v $speaker>' : ''}${s.text}\n\n');
    }
    return b.toString();
  }

  static String json(Project p) {
    final segments = <Map<String, dynamic>>[];
    for (var i = 0; i < p.segments.length; i++) {
      final s = p.segments[i];
      segments.add({
        'id': i,
        'start': s.start,
        'end': s.end,
        'text': s.text,
        if (p.speakerName(s.speaker) != null) 'speaker': p.speakerName(s.speaker),
        if (s.words.isNotEmpty) 'words': s.words.map((w) => {'start': w.start, 'end': w.end, 'word': w.text}).toList(),
      });
    }
    return const JsonEncoder.withIndent('  ').convert({
      'text': p.segments.map((s) => s.text).join(' '),
      'language': 'pt',
      'segments': segments,
    });
  }

  // MARK: Word

  static String _esc(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      if (r == 0x26) {
        b.write('&amp;');
      } else if (r == 0x3C) {
        b.write('&lt;');
      } else if (r == 0x3E) {
        b.write('&gt;');
      } else if (r == 0x22) {
        b.write('&quot;');
      } else if (r < 0x20 && r != 0x09) {
        continue;
      } else {
        b.writeCharCode(r);
      }
    }
    return b.toString();
  }

  static String _para(List<(String, bool)> runs) {
    final b = StringBuffer('<w:p>');
    for (final (text, bold) in runs) {
      b.write('<w:r>');
      if (bold) b.write('<w:rPr><w:b/></w:rPr>');
      b.write('<w:t xml:space="preserve">${_esc(text)}</w:t></w:r>');
    }
    b.write('</w:p>');
    return b.toString();
  }

  /// Times New Roman 12, espaçamento 1,15, margens normais e time-code no início de cada fala.
  static Uint8List docx(Project p, ExportOptions o) {
    final paragraphs = <String>[_para([(p.name, true)]), _para([])];
    for (final t in turns(p, o)) {
      var label = o.timecodes ? '[${timecode(t.start)}]' : '';
      if (t.speaker != null) label += '${label.isEmpty ? '' : ' '}${t.speaker}:';
      paragraphs.add(label.isEmpty ? _para([(t.text, false)]) : _para([(label, true), (' ${t.text}', false)]));
    }
    const ns = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
    final document = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<w:document xmlns:w="$ns"><w:body>${paragraphs.join()}'
        '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1418" w:right="1701" w:bottom="1418" w:left="1701" w:header="709" w:footer="709" w:gutter="0"/></w:sectPr>'
        '</w:body></w:document>';
    const styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<w:styles xmlns:w="$ns"><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:eastAsia="Times New Roman" w:cs="Times New Roman"/><w:sz w:val="24"/><w:szCs w:val="24"/><w:lang w:val="pt-BR"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="160" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults><w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style></w:styles>';
    const contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>';
    const rootRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>';
    const docRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>';

    final archive = Archive();
    void add(String name, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add('[Content_Types].xml', contentTypes);
    add('_rels/.rels', rootRels);
    add('word/_rels/document.xml.rels', docRels);
    add('word/styles.xml', styles);
    add('word/document.xml', document);
    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }
}

/// A transcrição como texto simples, uma fala por linha: "[00:01:02] Entrevistado: texto".
class RawText {
  static String make(Project p) => p.segments.map((s) {
        final name = p.speakerName(s.speaker);
        return '[${timecode(s.start)}] ${name != null ? '$name: ' : ''}${s.text}';
      }).join('\n\n');

  static final _line = RegExp(r'^\[(\d{1,2}:\d{2}(?::\d{2})?(?:[.,]\d+)?)\]\s?(.*)$');

  static void apply(String text, Project p) {
    final pool = <int, List<Segment>>{};
    for (final s in p.segments) {
      pool.putIfAbsent(s.start.floor(), () => []).add(s);
    }
    final result = <Segment>[];
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final m = _line.firstMatch(line);
      final t = m == null ? null : TranscriptParser.clock(m.group(1));
      if (m == null || t == null) {
        if (result.isNotEmpty) result.last.text = TranscriptParser.clean('${result.last.text} $line');
        continue;
      }
      var body = m.group(2) ?? '';
      int? speaker;
      final colon = body.indexOf(':');
      if (colon > 0) {
        final name = body.substring(0, colon).trim().toLowerCase();
        final i = p.speakers.indexWhere((s) => s.toLowerCase() == name);
        if (i >= 0) {
          speaker = i;
          body = body.substring(colon + 1);
        }
      }
      final bucket = pool[t.floor()];
      final segment = (bucket != null && bucket.isNotEmpty) ? bucket.removeAt(0) : Segment(start: t, end: t, text: '');
      segment.text = TranscriptParser.clean(body);
      segment.speaker = speaker;
      result.add(segment);
    }
    result.sort((a, b) => a.start.compareTo(b.start));
    for (var i = 0; i < result.length; i++) {
      final next = i + 1 < result.length ? result[i + 1].start : (p.duration > result[i].end ? p.duration : result[i].end);
      if (result[i].end <= result[i].start || result[i].end > next) {
        result[i].end = next > result[i].start ? next : result[i].start;
      }
    }
    p.segments = result.isEmpty ? [Segment(start: 0, end: p.duration > 1 ? p.duration : 1, text: '')] : result;
  }
}
