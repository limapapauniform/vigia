import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'export.dart';

enum FontChoice {
  system('Sistema'),
  serif('Serifada'),
  rounded('Arredondada'),
  mono('Monoespaçada');

  final String title;
  const FontChoice(this.title);
}

enum ColumnWidth {
  narrow('Estreita', 700),
  medium('Média', 860),
  wide('Larga', 1060);

  final String title;
  final double points;
  const ColumnWidth(this.title, this.points);
}

enum VideoLayout {
  left('Vídeo à esquerda'),
  right('Vídeo à direita'),
  top('Vídeo em cima');

  final String title;
  const VideoLayout(this.title);
}

/// Todos os ajustes do app, com as mesmas chaves e valores padrão da versão de iPad.
class AppSettings extends ChangeNotifier {
  late SharedPreferences _prefs;

  int appearance = 0; // 0 automático, 1 claro, 2 escuro
  bool pureBlack = false;
  FontChoice font = FontChoice.system;
  double textSize = 19;
  double lineSpacing = 4;
  ColumnWidth column = ColumnWidth.medium;

  String colorToggle = 'sistema';
  String colorButton = 'neutro';
  String colorWord = 'neutro';
  String colorPlay = 'neutro';
  String colorBar = 'neutro';

  bool dimInactive = true;
  bool wordHighlight = true;
  bool showSpeaker = true;
  bool showTimecodes = true;
  bool showReviewed = true;
  bool followAudio = true;

  int skipInterval = 5;
  double resumeRewind = 1;
  bool pauseWhileTyping = false;

  int barPosition = 0; // 0 embaixo, 1 em cima
  int playStyle = 0; // 0 separado, 1 junto
  VideoLayout videoLayout = VideoLayout.left;

  bool exportTimecodes = true;
  bool exportSpeakers = true;
  bool exportMerge = true;

  ExportOptions get exportOptions =>
      ExportOptions(timecodes: exportTimecodes, speakers: exportSpeakers, mergeSpeakerTurns: exportMerge);

  ThemeMode get themeMode => appearance == 1 ? ThemeMode.light : (appearance == 2 ? ThemeMode.dark : ThemeMode.system);

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final p = _prefs;
    appearance = p.getInt('aparencia') ?? appearance;
    pureBlack = p.getBool('fundoPreto') ?? pureBlack;
    font = FontChoice.values[(p.getInt('fonte') ?? 0).clamp(0, FontChoice.values.length - 1)];
    textSize = p.getDouble('tamanhoTexto') ?? textSize;
    lineSpacing = p.getDouble('espacamento') ?? lineSpacing;
    column = ColumnWidth.values[(p.getInt('largura') ?? 1).clamp(0, 2)];
    colorToggle = p.getString('corInterruptores') ?? colorToggle;
    colorButton = p.getString('corBotoes') ?? colorButton;
    colorWord = p.getString('corPalavra') ?? colorWord;
    colorPlay = p.getString('corPlay') ?? colorPlay;
    colorBar = p.getString('corBarra') ?? colorBar;
    dimInactive = p.getBool('destacarTrecho') ?? dimInactive;
    wordHighlight = p.getBool('destacarPalavra') ?? wordHighlight;
    showSpeaker = p.getBool('mostrarFalante') ?? showSpeaker;
    showTimecodes = p.getBool('mostrarTempos') ?? showTimecodes;
    showReviewed = p.getBool('mostrarRevisado') ?? showReviewed;
    followAudio = p.getBool('seguirAudio') ?? followAudio;
    skipInterval = p.getInt('intervaloSalto') ?? skipInterval;
    resumeRewind = p.getDouble('voltarAoRetomar') ?? resumeRewind;
    pauseWhileTyping = p.getBool('pausarAoDigitar') ?? pauseWhileTyping;
    barPosition = p.getInt('posicaoBarra') ?? barPosition;
    playStyle = p.getInt('estiloPlay') ?? playStyle;
    videoLayout = VideoLayout.values[(p.getInt('layoutVideo') ?? 0).clamp(0, 2)];
    exportTimecodes = p.getBool('exportarTempos') ?? exportTimecodes;
    exportSpeakers = p.getBool('exportarFalantes') ?? exportSpeakers;
    exportMerge = p.getBool('juntarFalas') ?? exportMerge;
  }

  /// Muda um ajuste, salva e avisa a interface.
  void update(void Function(AppSettings s) change) {
    change(this);
    _save();
    notifyListeners();
  }

  void _save() {
    final p = _prefs;
    p.setInt('aparencia', appearance);
    p.setBool('fundoPreto', pureBlack);
    p.setInt('fonte', font.index);
    p.setDouble('tamanhoTexto', textSize);
    p.setDouble('espacamento', lineSpacing);
    p.setInt('largura', column.index);
    p.setString('corInterruptores', colorToggle);
    p.setString('corBotoes', colorButton);
    p.setString('corPalavra', colorWord);
    p.setString('corPlay', colorPlay);
    p.setString('corBarra', colorBar);
    p.setBool('destacarTrecho', dimInactive);
    p.setBool('destacarPalavra', wordHighlight);
    p.setBool('mostrarFalante', showSpeaker);
    p.setBool('mostrarTempos', showTimecodes);
    p.setBool('mostrarRevisado', showReviewed);
    p.setBool('seguirAudio', followAudio);
    p.setInt('intervaloSalto', skipInterval);
    p.setDouble('voltarAoRetomar', resumeRewind);
    p.setBool('pausarAoDigitar', pauseWhileTyping);
    p.setInt('posicaoBarra', barPosition);
    p.setInt('estiloPlay', playStyle);
    p.setInt('layoutVideo', videoLayout.index);
    p.setBool('exportarTempos', exportTimecodes);
    p.setBool('exportarFalantes', exportSpeakers);
    p.setBool('juntarFalas', exportMerge);
  }
}
