import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'settings.dart';

/// Toca o áudio ou vídeo. O tempo atual fica num ValueNotifier para que só quem precisa redesenhe.
class Playback extends ChangeNotifier {
  final AppSettings settings;
  final Player player = Player();
  VideoController? _video;
  final ValueNotifier<double> time = ValueNotifier(0);
  double duration = 0;
  bool playing = false;
  double rate = 1;
  bool _resumeRewind = false;
  void Function(double t)? onTick;
  final _subs = <StreamSubscription>[];

  static const rates = [0.5, 0.6, 0.7, 0.8, 0.9, 1.0, 1.1, 1.2, 1.3, 1.5, 1.75, 2.0];

  Playback(this.settings) {
    _subs.add(player.stream.position.listen((p) {
      final t = p.inMilliseconds / 1000;
      time.value = t;
      onTick?.call(t);
    }));
    _subs.add(player.stream.duration.listen((d) {
      duration = d.inMilliseconds / 1000;
      notifyListeners();
    }));
    _subs.add(player.stream.playing.listen((v) {
      playing = v;
      notifyListeners();
    }));
  }

  VideoController get video => _video ??= VideoController(player);

  Future<void> open(String path, {double start = 0}) async {
    await player.open(Media(path), play: false);
    if (start > 0) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await seek(start);
    }
  }

  void toggle() => playing ? pause() : play();

  void play() {
    if (duration > 0 && time.value >= duration - 0.1) {
      seek(0);
    } else if (_resumeRewind && settings.resumeRewind > 0) {
      seek(time.value - settings.resumeRewind);
    }
    _resumeRewind = false;
    player.setRate(rate);
    player.play();
  }

  void pause() {
    player.pause();
    _resumeRewind = true;
  }

  Future<void> seek(double t) async {
    final target = t.clamp(0, duration > 0 ? duration : (t < 0 ? 0 : t)).toDouble();
    _resumeRewind = false;
    time.value = target;
    onTick?.call(target);
    await player.seek(Duration(milliseconds: (target * 1000).round()));
  }

  void skip(double delta) => seek(time.value + delta);

  void setRate(double r) {
    rate = r;
    player.setRate(r);
    notifyListeners();
  }

  void slower() {
    final lower = rates.where((r) => r < rate - 0.001);
    if (lower.isNotEmpty) setRate(lower.last);
  }

  void faster() {
    final higher = rates.where((r) => r > rate + 0.001);
    if (higher.isNotEmpty) setRate(higher.first);
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    player.dispose();
    time.dispose();
    super.dispose();
  }
}

String rateLabel(double r) {
  var s = r.toStringAsFixed(2);
  while (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  return '${s.replaceAll('.', ',')}×';
}
