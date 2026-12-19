import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcritor/export.dart';
import 'package:transcritor/models.dart';
import 'package:transcritor/parser.dart';

List<Segment> read(String name) {
  final f = File('test/fixtures/$name');
  return TranscriptParser.parse(f.readAsStringSync(), name.split('.').last);
}

void main() {
  test('lê todos os formatos', () {
    final expected = {
      'exemplo.srt': 2, 'exemplo.vtt': 2, 'exemplo.txt': 3, 'exemplo_openai.json': 2,
      'exemplo_whispercpp.json': 2, 'exemplo.tsv': 2, 'exemplo.lrc': 2, 'exemplo_chunks.json': 2,
      'exemplo_elevenlabs.json': 2, 'exemplo_assemblyai.json': 2, 'exemplo_deepgram.json': 2, 'exemplo_puro.txt': 2,
    };
    expected.forEach((file, count) => expect(read(file).length, count, reason: file));
    expect(read('exemplo_faster_whisper.json').length, 28);
    expect(read('exemplo.vtt').first.text, 'Como você se sente?');
    expect(read('exemplo_elevenlabs.json').first.text, 'Oi, tudo bem?');
    expect(read('exemplo_assemblyai.json')[1].start, closeTo(2.6, 0.001));
    expect(read('exemplo.tsv')[1].start, closeTo(2.5, 0.001));
    expect(read('exemplo_openai.json')[1].speaker, 1);
  });

  test('texto cru vai e volta sem perder a sincronia', () {
    final p = Project(name: 'Teste', mediaFile: 'midia.mp3', kind: MediaKind.audio, duration: 60, segments: [
      Segment(start: 0, end: 3.3, text: 'Bom dia.', speaker: 0),
      Segment(start: 3.3, end: 8, text: 'Claro, meu nome é Ana', speaker: 1),
      Segment(start: 8, end: 12, text: 'Obrigado.', speaker: 0),
    ]);
    final raw = RawText.make(p).replaceAll('Obrigado.', 'Muito obrigado.') + '\n\n[00:00:20] Entrevistado: Novo.';
    RawText.apply(raw, p);
    expect(p.segments.length, 4);
    expect(p.segments[1].start, 3.3);
    expect(p.segments[2].text, 'Muito obrigado.');
    expect(p.segments[3].speaker, 1);
  });

  test('exporta todos os formatos e o projeto é compatível com o iPad', () {
    final p = Project(name: 'Teste & cia', mediaFile: 'midia.mp3', kind: MediaKind.audio, duration: 60, segments: [
      Segment(start: 0, end: 3, text: 'Pergunta?', speaker: 0),
      Segment(start: 3, end: 8, text: 'Resposta <ok>.', speaker: 1),
    ]);
    for (final f in ExportFormat.values) {
      expect(Exporter.data(p, f, const ExportOptions()).length, greaterThan(40), reason: f.title);
    }
    final zip = ZipDecoder().decodeBytes(Exporter.docx(p, const ExportOptions()));
    final doc = utf8.decode(zip.findFile('word/document.xml')!.content as List<int>);
    expect(doc.contains('Resposta &lt;ok&gt;.'), isTrue);
    final again = Project.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(again.segments[1].speaker, 1);
    final ios = jsonDecode(File('test/fixtures/projeto_ios.json').readAsStringSync()) as Map<String, dynamic>;
    expect(Project.fromJson(ios).segments.isNotEmpty, isTrue);
  });
}
