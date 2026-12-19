import 'dart:ui';

import 'package:flutter/material.dart';

import 'settings.dart';

/// Paleta quente do Claude, a mesma do app de iPad.
class Palette {
  final bool dark;
  final bool pureBlack;
  const Palette(this.dark, this.pureBlack);

  static Palette of(BuildContext context) => PaletteScope.of(context);

  Color get background => dark ? (pureBlack ? const Color(0xFF000000) : const Color(0xFF262624)) : const Color(0xFFFAF9F5);
  Color get card => dark ? (pureBlack ? const Color(0xFF141413) : const Color(0xFF30302E)) : const Color(0xFFFFFFFF);
  Color get text => dark ? const Color(0xFFF5F4EF) : const Color(0xFF1F1E1D);
  Color get secondary => dark ? const Color(0xFFA6A39B) : const Color(0xFF6E6C66);
  Color get tertiary => dark ? const Color(0xFF6A6862) : const Color(0xFFA9A69E);
  Color get faded => dark ? const Color(0xFF5C5A55) : const Color(0xFFB9B6AE);
  Color get separator => dark ? const Color(0xFF3D3C38) : const Color(0xFFE6E3DA);
  Color get highlight => dark ? const Color(0xFF3A3936) : const Color(0xFFEEECE5);
}

class ColorPreset {
  final String id;
  final String name;
  final Color? color; // nulo = neutro, que depende do tema
  const ColorPreset(this.id, this.name, this.color);
}

/// Cada elemento tem sua cor: neutro, verde e azul do sistema, as cores de Sanzo Wada
/// ("A Dictionary of Color Combinations") ou uma cor livre.
class ColorChoice {
  static const wada = [
    ('Olympic Blue', 0xFF5A82B3), ('Antwarp Blue', 0xFF007190), ('Benzol Green', 0xFF00978D),
    ('Green', 0xFF489B6E), ('Oil Green', 0xFF819238), ('Khaki', 0xFFBC892B), ('Raw Sienna', 0xFFBB7125),
    ('Etruscan Red', 0xFFC55347), ('Old Rose', 0xFFD46D7A), ('Eupatorium Purple', 0xFFBF5892),
  ];

  static final presets = <ColorPreset>[
    const ColorPreset('neutro', 'Neutro', null),
    const ColorPreset('sistema', 'Verde do sistema', Color(0xFF34C759)),
    const ColorPreset('azul', 'Azul do sistema', Color(0xFF0A84FF)),
    for (var i = 0; i < wada.length; i++) ColorPreset('wada:$i', wada[i].$1, Color(wada[i].$2)),
  ];

  static Color resolve(String raw, Palette p) {
    if (raw.startsWith('hex:')) {
      final v = int.tryParse(raw.substring(4), radix: 16);
      if (v != null) return Color(0xFF000000 | v);
    }
    for (final preset in presets) {
      if (preset.id == raw) return preset.color ?? p.text;
    }
    return p.text;
  }

  static String name(String raw) {
    if (raw.startsWith('hex:')) return 'Personalizada';
    for (final preset in presets) {
      if (preset.id == raw) return preset.name;
    }
    return 'Neutro';
  }

  static String hex(Color c) {
    final v = c.toARGB32() & 0xFFFFFF;
    return 'hex:${v.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  /// Branco ou preto, o que ler melhor sobre a cor.
  static Color on(Color c) => c.computeLuminance() > 0.45 ? Colors.black : Colors.white;
}

/// Cores já resolvidas de cada elemento.
class AppColors {
  final Color toggle;
  final Color button;
  final Color onButton;
  final Color word;
  final Color play;
  final bool playNeutral;
  final Color bar;

  AppColors(AppSettings s, Palette p)
      : toggle = s.colorToggle == 'neutro' ? p.secondary : ColorChoice.resolve(s.colorToggle, p),
        button = ColorChoice.resolve(s.colorButton, p),
        onButton = s.colorButton == 'neutro' ? p.background : ColorChoice.on(ColorChoice.resolve(s.colorButton, p)),
        word = s.colorWord == 'neutro' ? p.highlight : ColorChoice.resolve(s.colorWord, p).withValues(alpha: 0.38),
        play = ColorChoice.resolve(s.colorPlay, p),
        playNeutral = s.colorPlay == 'neutro',
        bar = ColorChoice.resolve(s.colorBar, p);
}

class PaletteScope extends InheritedWidget {
  final Palette palette;
  const PaletteScope({super.key, required this.palette, required super.child});

  static Palette of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PaletteScope>()?.palette ?? const Palette(true, false);

  @override
  bool updateShouldNotify(PaletteScope old) => old.palette.dark != palette.dark || old.palette.pureBlack != palette.pureBlack;
}

/// Vidro: desfoca o que está atrás, com um véu da cor do fundo e uma borda fina.
class Glass extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  const Glass({super.key, required this.child, this.radius = 28, this.padding = EdgeInsets.zero, this.tint});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: tint ?? p.background.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: p.separator, width: 0.8),
          ),
          child: child,
        ),
      ),
    );
  }
}

List<String> fontFallback(FontChoice f) {
  switch (f) {
    case FontChoice.serif:
      return const ['Georgia', 'Noto Serif', 'serif'];
    case FontChoice.mono:
      return const ['Consolas', 'Cascadia Mono', 'Roboto Mono', 'monospace'];
    case FontChoice.rounded:
      return const ['Segoe UI Variable Display', 'Nunito', 'Google Sans', 'Roboto'];
    case FontChoice.system:
      return const [];
  }
}

String? fontFamily(FontChoice f) {
  final list = fontFallback(f);
  return list.isEmpty ? null : list.first;
}
