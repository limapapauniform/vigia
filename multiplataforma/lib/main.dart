import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'settings.dart';
import 'store.dart';
import 'theme.dart';
import 'ui/library.dart';
import 'ui/widgets.dart';

/// Opções usadas só nas capturas de tela automáticas.
List<String> launchArgs = const [];

Future<void> main(List<String> args) async {
  launchArgs = args;
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final settings = AppSettings();
  await settings.load();
  final store = Store();
  await store.init();
  runApp(TranscritorApp(settings: settings, store: store));
}

class TranscritorApp extends StatelessWidget {
  final AppSettings settings;
  final Store store;
  const TranscritorApp({super.key, required this.settings, required this.store});

  ThemeData _theme(Brightness b) {
    final p = Palette(b == Brightness.dark, false);
    return ThemeData(
      brightness: b,
      useMaterial3: true,
      scaffoldBackgroundColor: p.background,
      splashFactory: InkSparkle.splashFactory,
      colorScheme: ColorScheme.fromSeed(seedColor: p.text, brightness: b).copyWith(
        primary: p.text,
        onPrimary: p.background,
        surface: p.card,
        onSurface: p.text,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.text,
        selectionColor: p.text.withValues(alpha: 0.22),
        selectionHandleColor: p.text,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.separator)),
        textStyle: TextStyle(color: p.text, fontSize: 15),
      ),
      dialogTheme: DialogThemeData(backgroundColor: p.background),
      tooltipTheme: TooltipThemeData(waitDuration: const Duration(milliseconds: 600)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      store: store,
      settings: settings,
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => MaterialApp(
          title: 'Transcritor',
          debugShowCheckedModeBanner: false,
          themeMode: settings.themeMode,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          builder: (context, child) {
            final dark = Theme.of(context).brightness == Brightness.dark;
            return PaletteScope(palette: Palette(dark, settings.pureBlack), child: child!);
          },
          home: const LibraryPage(),
        ),
      ),
    );
  }
}
