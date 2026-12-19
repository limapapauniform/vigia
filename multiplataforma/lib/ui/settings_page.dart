import 'dart:io';

import 'package:flutter/material.dart';

import '../settings.dart';
import '../theme.dart';
import 'widgets.dart';

void openSettings(BuildContext context) => Navigator.of(context).push(fadeRoute(const SettingsPage()));

void openShortcuts(BuildContext context) =>
    Navigator.of(context).push(fadeRoute(const _Page(title: 'Atalhos de teclado', child: ShortcutsList(), closeButton: true)));

/// Página dos ajustes: cabeçalho com voltar/fechar e conteúdo numa coluna centralizada.
class _Page extends StatelessWidget {
  final String title;
  final Widget child;
  final bool closeButton;
  const _Page({required this.title, required this.child, this.closeButton = false});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      backgroundColor: p.background,
      body: SafeArea(
        child: Column(children: [
          PageHeader(
            title: title,
            leading: CircleButton(
              icon: closeButton ? Icons.close : Icons.arrow_back_ios_new,
              tooltip: closeButton ? 'Fechar' : 'Voltar',
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: AppScope.of(context).settings,
              builder: (context, _) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: child)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget link(String title, IconData icon, Widget page) => CardRow(
          onTap: () => Navigator.of(context).push(fadeRoute(_Page(title: title, child: page))),
          child: Row(children: [
            Icon(icon, size: 20, color: p.secondary),
            const SizedBox(width: 14),
            Expanded(child: Text(title)),
            Icon(Icons.chevron_right, size: 20, color: p.tertiary),
          ]),
        );
    return _Page(
      title: 'Ajustes',
      closeButton: true,
      child: Column(children: [
        CardBox(children: [
          link('Aparência', Icons.contrast, const _Appearance()),
          link('Cores', Icons.palette_outlined, const _Colors()),
          link('Leitura', Icons.notes, const _Reading()),
          link('Layout', Icons.vertical_split_outlined, const _Layout()),
          link('Reprodução', Icons.play_circle_outline, const _Playback()),
          link('Exportação', Icons.ios_share, const _Export()),
        ]),
        const SizedBox(height: 24),
        CardBox(children: [link('Atalhos de teclado', Icons.keyboard_outlined, const ShortcutsList())]),
      ]),
    );
  }
}

class _Appearance extends StatelessWidget {
  const _Appearance();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).settings;
    final p = Palette.of(context);
    return Column(children: [
      CardBox(children: [
        CardRow(child: Segmented<int>(
          options: const [(0, 'Automático'), (1, 'Claro'), (2, 'Escuro')],
          value: s.appearance,
          onChanged: (v) => s.update((x) => x.appearance = v),
        )),
        Toggle(title: 'Preto puro no modo escuro', value: s.pureBlack, onChanged: (v) => s.update((x) => x.pureBlack = v)),
      ]),
      const SizedBox(height: 24),
      const SectionLabel('Texto'),
      CardBox(children: [
        CardRow(child: Row(children: [
          const Expanded(child: Text('Fonte')),
          DropdownButton<FontChoice>(
            value: s.font,
            underline: const SizedBox.shrink(),
            dropdownColor: p.card,
            style: TextStyle(color: p.secondary, fontSize: 16),
            items: [for (final f in FontChoice.values) DropdownMenuItem(value: f, child: Text(f.title))],
            onChanged: (v) => s.update((x) => x.font = v ?? x.font),
          ),
        ])),
        _SliderRow(title: 'Tamanho', value: s.textSize, min: 14, max: 32, label: '${s.textSize.round()} pt',
            onChanged: (v) => s.update((x) => x.textSize = v.roundToDouble())),
        _SliderRow(title: 'Espaço entre linhas', value: s.lineSpacing, min: 0, max: 14, label: '${s.lineSpacing.round()}',
            onChanged: (v) => s.update((x) => x.lineSpacing = v.roundToDouble())),
        CardRow(child: Segmented<ColumnWidth>(
          options: [for (final c in ColumnWidth.values) (c, c.title)],
          value: s.column,
          onChanged: (v) => s.update((x) => x.column = v),
        )),
      ]),
      const SizedBox(height: 20),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Text('Aquilo não pareceu fazer sentido para mim, certamente não foi justo.',
            style: TextStyle(fontSize: s.textSize, height: 1 + s.lineSpacing / (s.textSize * 1.2) + 0.2, color: p.text,
                fontFamily: fontFamily(s.font), fontFamilyFallback: fontFallback(s.font))),
      ),
    ]);
  }
}

class _SliderRow extends StatelessWidget {
  final String title;
  final double value;
  final double min;
  final double max;
  final String label;
  final ValueChanged<double> onChanged;
  const _SliderRow({required this.title, required this.value, required this.min, required this.max, required this.label, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return CardRow(
      minHeight: 76,
      child: Column(children: [
        Row(children: [
          Expanded(child: Text(title)),
          Text(label, style: TextStyle(color: p.secondary, fontSize: 15)),
        ]),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: p.text,
            inactiveTrackColor: p.separator,
            thumbColor: Colors.white,
            overlayShape: SliderComponentShape.noOverlay,
          ),
          child: Slider(value: value.clamp(min, max), min: min, max: max, onChanged: onChanged),
        ),
      ]),
    );
  }
}

class _Colors extends StatelessWidget {
  const _Colors();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).settings;
    final p = Palette.of(context);
    Widget row(String title, String value, void Function(AppSettings, String) set) => CardRow(
          onTap: () => Navigator.of(context).push(fadeRoute(_Page(title: title, child: _ColorPicker(value: value, onChanged: (v) => s.update((x) => set(x, v)))))),
          child: Row(children: [
            Expanded(child: Text(title)),
            Text(ColorChoice.name(value), style: TextStyle(color: p.secondary)),
            const SizedBox(width: 10),
            Swatch(ColorChoice.resolve(value, p), size: 22),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, size: 20, color: p.tertiary),
          ]),
        );
    return CardBox(children: [
      row('Interruptores', s.colorToggle, (x, v) => x.colorToggle = v),
      row('Botões de confirmar', s.colorButton, (x, v) => x.colorButton = v),
      row('Palavra falada', s.colorWord, (x, v) => x.colorWord = v),
      row('Botão de play', s.colorPlay, (x, v) => x.colorPlay = v),
      row('Barra de tempo', s.colorBar, (x, v) => x.colorBar = v),
    ]);
  }
}

class _ColorPicker extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _ColorPicker({required this.value, required this.onChanged});

  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late String value = widget.value;
  late HSVColor custom = HSVColor.fromColor(value.startsWith('hex:') ? ColorChoice.resolve(value, const Palette(true, false)) : const Color(0xFF5A82B3));

  void set(String v) {
    setState(() => value = v);
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget slider(String title, double v, double max, ValueChanged<double> f) => Row(children: [
          SizedBox(width: 90, child: Text(title, style: TextStyle(color: p.secondary, fontSize: 14))),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(activeTrackColor: p.text, inactiveTrackColor: p.separator, thumbColor: Colors.white),
              child: Slider(value: v, max: max, onChanged: f),
            ),
          ),
        ]);
    return Column(children: [
      CardBox(children: [
        for (final preset in ColorChoice.presets)
          CardRow(
            onTap: () => set(preset.id),
            child: Row(children: [
              Swatch(preset.color ?? p.text),
              const SizedBox(width: 14),
              Expanded(child: Text(preset.name)),
              if (value == preset.id) Icon(Icons.check, size: 18, color: p.text),
            ]),
          ),
      ]),
      const SizedBox(height: 24),
      const SectionLabel('Personalizada'),
      CardBox(children: [
        CardRow(
          onTap: () => set(ColorChoice.hex(custom.toColor())),
          child: Row(children: [
            Swatch(custom.toColor()),
            const SizedBox(width: 14),
            const Expanded(child: Text('Usar esta cor')),
            if (value.startsWith('hex:')) Icon(Icons.check, size: 18, color: p.text),
          ]),
        ),
        CardRow(
          minHeight: 150,
          child: Column(children: [
            slider('Matiz', custom.hue, 360, (v) => setState(() => custom = custom.withHue(v))),
            slider('Saturação', custom.saturation, 1, (v) => setState(() => custom = custom.withSaturation(v))),
            slider('Brilho', custom.value, 1, (v) => setState(() => custom = custom.withValue(v))),
          ]),
        ),
      ]),
    ]);
  }
}

class _Reading extends StatelessWidget {
  const _Reading();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).settings;
    return Column(children: [
      CardBox(children: [
        Toggle(title: 'Destacar só o trecho falado', value: s.dimInactive, onChanged: (v) => s.update((x) => x.dimInactive = v)),
        Toggle(title: 'Destacar a palavra falada', value: s.wordHighlight, onChanged: (v) => s.update((x) => x.wordHighlight = v)),
        Toggle(title: 'Acompanhar o áudio rolando o texto', value: s.followAudio, onChanged: (v) => s.update((x) => x.followAudio = v)),
      ]),
      const SizedBox(height: 24),
      CardBox(children: [
        Toggle(title: 'Mostrar quem fala', value: s.showSpeaker, onChanged: (v) => s.update((x) => x.showSpeaker = v)),
        Toggle(title: 'Mostrar os tempos', value: s.showTimecodes, onChanged: (v) => s.update((x) => x.showTimecodes = v)),
        Toggle(title: 'Mostrar a marca de revisado', value: s.showReviewed, onChanged: (v) => s.update((x) => x.showReviewed = v)),
      ]),
    ]);
  }
}

class _Layout extends StatelessWidget {
  const _Layout();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).settings;
    final p = Palette.of(context);
    Widget diagram(VideoLayout l) {
      final selected = s.videoLayout == l;
      final video = Container(
          width: l == VideoLayout.top ? 40 : 36,
          height: 22,
          decoration: BoxDecoration(color: selected ? p.text : p.tertiary, borderRadius: BorderRadius.circular(3)));
      final lines = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < 4; i++)
          Container(margin: const EdgeInsets.only(bottom: 4), width: i.isOdd ? 34 : 44, height: 3,
              decoration: BoxDecoration(color: p.tertiary, borderRadius: BorderRadius.circular(2))),
      ]);
      final content = switch (l) {
        VideoLayout.left => Row(mainAxisAlignment: MainAxisAlignment.center, children: [video, const SizedBox(width: 6), lines]),
        VideoLayout.right => Row(mainAxisAlignment: MainAxisAlignment.center, children: [lines, const SizedBox(width: 6), video]),
        VideoLayout.top => Column(mainAxisAlignment: MainAxisAlignment.center, children: [video, const SizedBox(height: 5), lines]),
      };
      return Expanded(
        child: GestureDetector(
          onTap: () => s.update((x) => x.videoLayout = l),
          child: Column(children: [
            Container(
              height: 70,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: p.highlight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: selected ? p.text : Colors.transparent, width: 2),
              ),
              child: Center(child: content),
            ),
            const SizedBox(height: 10),
            Text(l.title, style: TextStyle(fontSize: 13, fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? p.text : p.secondary)),
          ]),
        ),
      );
    }

    return Column(children: [
      const SectionLabel('Vídeo'),
      CardBox(children: [
        Padding(padding: const EdgeInsets.all(14), child: Row(children: [for (final l in VideoLayout.values) diagram(l)])),
      ]),
      const SizedBox(height: 24),
      const SectionLabel('Barra de tempo'),
      CardBox(children: [
        CardRow(child: Segmented<int>(options: const [(0, 'Embaixo'), (1, 'Em cima')], value: s.barPosition,
            onChanged: (v) => s.update((x) => x.barPosition = v))),
      ]),
      const SizedBox(height: 24),
      const SectionLabel('Botão de play'),
      CardBox(children: [
        CardRow(child: Segmented<int>(options: const [(0, 'Separado'), (1, 'Junto da barra')], value: s.playStyle,
            onChanged: (v) => s.update((x) => x.playStyle = v))),
      ]),
    ]);
  }
}

class _Playback extends StatelessWidget {
  const _Playback();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).settings;
    return Column(children: [
      const SectionLabel('Voltar e avançar'),
      CardBox(children: [
        CardRow(child: Segmented<int>(options: const [(3, '3 s'), (5, '5 s'), (10, '10 s'), (15, '15 s')], value: s.skipInterval,
            onChanged: (v) => s.update((x) => x.skipInterval = v))),
      ]),
      const SizedBox(height: 24),
      const SectionLabel('Ao continuar depois de pausar, voltar'),
      CardBox(children: [
        CardRow(child: Segmented<double>(options: const [(0.0, 'Nada'), (1.0, '1 s'), (2.0, '2 s'), (3.0, '3 s')], value: s.resumeRewind,
            onChanged: (v) => s.update((x) => x.resumeRewind = v))),
      ]),
      const SizedBox(height: 24),
      CardBox(children: [
        Toggle(title: 'Pausar enquanto digito', value: s.pauseWhileTyping, onChanged: (v) => s.update((x) => x.pauseWhileTyping = v)),
      ]),
    ]);
  }
}

class _Export extends StatelessWidget {
  const _Export();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).settings;
    return CardBox(children: [
      Toggle(title: 'Tempo no início de cada fala', value: s.exportTimecodes, onChanged: (v) => s.update((x) => x.exportTimecodes = v)),
      Toggle(title: 'Nome de quem fala', value: s.exportSpeakers, onChanged: (v) => s.update((x) => x.exportSpeakers = v)),
      Toggle(title: 'Juntar trechos seguidos da mesma pessoa', value: s.exportMerge, onChanged: (v) => s.update((x) => x.exportMerge = v)),
    ]);
  }
}

class ShortcutsList extends StatelessWidget {
  const ShortcutsList({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final mod = Platform.isMacOS ? '⌘' : 'Ctrl';
    final alt = Platform.isMacOS ? '⌥' : 'Alt';
    final groups = <(String, List<(String, String)>)>[
      ('Áudio', [
        ('$mod + Enter', 'Tocar ou pausar'),
        ('$mod + ↑', 'Voltar alguns segundos'),
        ('$mod + ↓', 'Avançar alguns segundos'),
        ('$mod + −   $mod + =', 'Diminuir ou aumentar a velocidade'),
      ]),
      ('Texto', [
        ('Enter', 'Ir para o próximo trecho'),
        ('$alt + ↑   $alt + ↓', 'Ir para o trecho de cima ou de baixo'),
        ('$mod + J', 'Ir para o trecho que está tocando agora'),
        ('$mod + D', 'Marcar o trecho como revisado'),
        ('$mod + 1, 2, 3', 'Dizer quem está falando no trecho'),
        ('$mod + F', 'Buscar e trocar uma palavra no texto todo'),
        ('$mod + G', 'Ir para a próxima vez que ela aparece'),
        ('Esc', 'Sair do trecho que está editando'),
      ]),
      ('Arquivo', [
        ('$mod + N', 'Nova transcrição'),
        ('$mod + Shift + E', 'Exportar para Word'),
        ('$mod + I', 'Nome do entrevistado e dos falantes'),
        ('$mod + ,', 'Ajustes'),
        ('$mod + /', 'Esta lista de atalhos'),
        ('$mod + W', 'Voltar para a lista de transcrições'),
      ]),
      ('Na lista de transcrições', [
        ('↑   ↓', 'Escolher uma transcrição'),
        ('Enter', 'Abrir a escolhida'),
        ('$mod + Delete', 'Apagar a escolhida'),
      ]),
    ];
    return Column(children: [
      for (final (title, items) in groups) ...[
        SectionLabel(title),
        CardBox(children: [
          for (final (keys, action) in items)
            CardRow(
              minHeight: 46,
              child: Row(children: [
                Expanded(child: Text(action, style: const TextStyle(fontSize: 15))),
                Text(keys, style: TextStyle(fontSize: 14, color: p.secondary, fontFamily: 'monospace', fontWeight: FontWeight.w500)),
              ]),
            ),
        ]),
        const SizedBox(height: 24),
      ],
    ]);
  }
}
