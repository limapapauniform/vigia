import 'package:flutter/material.dart';

import '../settings.dart';
import '../store.dart';
import '../theme.dart';

/// Acesso aos serviços do app em qualquer tela.
class AppScope extends InheritedWidget {
  final Store store;
  final AppSettings settings;
  const AppScope({super.key, required this.store, required this.settings, required super.child});

  static AppScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope old) => false;
}

class CardBox extends StatelessWidget {
  final List<Widget> children;
  const CardBox({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(const CardDivider());
      items.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.separator, width: 0.6),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(type: MaterialType.transparency, child: Column(children: items)),
    );
  }
}

class CardDivider extends StatelessWidget {
  const CardDivider({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 18),
        child: Container(height: 0.6, color: Palette.of(context).separator),
      );
}

class CardRow extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double minHeight;
  const CardRow({super.key, required this.child, this.onTap, this.minHeight = 52});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: DefaultTextStyle.merge(style: TextStyle(fontSize: 16, color: p.text), child: child),
        ),
      ),
    );
    return onTap == null ? content : InkWell(onTap: onTap, child: content);
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 18, bottom: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(text,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Palette.of(context).secondary)),
        ),
      );
}

/// Botão redondo de vidro, como os da barra de ferramentas do iOS 26.
class CircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;
  final Color? fill;
  final Color? iconColor;
  const CircleButton({super.key, required this.icon, this.onTap, this.tooltip, this.size = 44, this.fill, this.iconColor});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final button = SizedBox(
      width: size,
      height: size,
      child: Glass(
        radius: size / 2,
        tint: fill,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Center(
              child: Icon(icon, size: size * 0.45, color: onTap == null ? p.tertiary : (iconColor ?? p.text)),
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class Toggle extends StatelessWidget {
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  const Toggle({super.key, required this.title, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).settings;
    final colors = AppColors(s, Palette.of(context));
    return CardRow(
      onTap: () => onChanged(!value),
      child: Row(children: [
        Expanded(child: Text(title)),
        Switch.adaptive(
          value: value,
          onChanged: onChanged,
          activeTrackColor: colors.toggle,
          activeThumbColor: Colors.white,
        ),
      ]),
    );
  }
}

/// Seletor em segmentos, como o do iOS.
class Segmented<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  const Segmented({super.key, required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      height: 34,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: p.highlight, borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          for (final (v, label) in options)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: v == value ? p.card : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: v == value ? [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 4)] : null,
                  ),
                  child: Text(label,
                      style: TextStyle(fontSize: 13, fontWeight: v == value ? FontWeight.w600 : FontWeight.w400, color: p.text)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Cabeçalho de página: X ou voltar à esquerda, título no meio, ação à direita.
class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  const PageHeader({super.key, required this.title, this.subtitle, this.leading, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      height: 60,
      child: Stack(alignment: Alignment.center, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 120),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
            if (subtitle != null)
              Text(subtitle!, style: TextStyle(fontSize: 12, color: p.secondary)),
          ]),
        ),
        Positioned(left: 12, child: leading ?? const SizedBox.shrink()),
        Positioned(right: 12, child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < actions.length; i++) ...[if (i > 0) const SizedBox(width: 8), actions[i]],
        ])),
      ]),
    );
  }
}

class Swatch extends StatelessWidget {
  final Color color;
  final double size;
  const Swatch(this.color, {super.key, this.size = 24});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Palette.of(context).separator),
        ),
      );
}

Route<T> fadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      pageBuilder: (_, __, ___) => page,
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      transitionsBuilder: (_, a, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: SlideTransition(
          position: Tween(begin: const Offset(0.03, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)),
          child: child,
        ),
      ),
    );
