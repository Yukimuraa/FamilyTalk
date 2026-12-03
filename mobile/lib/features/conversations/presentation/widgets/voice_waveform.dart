import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Decorative Instagram/Messenger-style audio waveform visualization.
///
/// The bar heights are purely decorative (not derived from audio frequency or
/// amplitude analysis) and visualize either playback progress ([progress]) or
/// an active recording pulse ([recordingAnimation]).
///
/// Rendered via [CustomPaint] so playback `timeupdate` ticks do not allocate
/// per-bar implicit animation tickers on the Flutter Web UI thread.
class VoiceWaveform extends StatelessWidget {
  const VoiceWaveform({
    super.key,
    required this.activeColor,
    required this.inactiveColor,
    this.progress = 0.0,
    this.recordingAnimation,
    this.barCount = 24,
    this.height = 28,
    this.barWidth = 3,
  });

  final Color activeColor;
  final Color inactiveColor;
  final double progress;
  final Animation<double>? recordingAnimation;
  final int barCount;
  final double height;
  final double barWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _VoiceWaveformPainter(
          activeColor: activeColor,
          inactiveColor: inactiveColor,
          progress: progress.clamp(0.0, 1.0),
          recordingAnimation: recordingAnimation,
          barCount: barCount,
          barWidth: barWidth,
        ),
      ),
    );
  }
}

class _VoiceWaveformPainter extends CustomPainter {
  _VoiceWaveformPainter({
    required this.activeColor,
    required this.inactiveColor,
    required this.progress,
    required this.recordingAnimation,
    required this.barCount,
    required this.barWidth,
  }) : super(repaint: recordingAnimation);

  final Color activeColor;
  final Color inactiveColor;
  final double progress;
  final Animation<double>? recordingAnimation;
  final int barCount;
  final double barWidth;

  static const List<double> _decorativePattern = [
    0.26, 0.16, 0.30, 0.14, 0.08, 0.78, 0.08, 0.46,
    0.92, 0.54, 0.62, 0.42, 0.08, 0.34, 0.48, 0.32,
    0.08, 0.62, 0.28, 0.38, 0.14, 0.56, 0.22, 0.10,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (barCount <= 0 || size.width <= 0 || size.height <= 0) return;

    final activePaint = Paint()..color = activeColor;
    final inactivePaint = Paint()..color = inactiveColor;
    final anim = recordingAnimation;
    final double? phase = anim != null ? anim.value * math.pi * 2 : null;

    final double totalBarWidth = barCount * barWidth;
    final double spacing = barCount > 1
        ? math.max(0.0, (size.width - totalBarWidth) / (barCount - 1))
        : 0.0;
    final radius = Radius.circular(barWidth);

    for (var i = 0; i < barCount; i++) {
      final base = _decorativePattern[i % _decorativePattern.length];
      final double factor;
      final bool isActive;

      if (phase != null) {
        final wave = (math.sin(phase + i * 0.55) + 1) * 0.5;
        factor = (0.24 + base * 0.42 + wave * 0.34).clamp(0.22, 1.0);
        isActive = true;
      } else {
        factor = base;
        final barStart = i / barCount;
        isActive = progress > 0 && barStart <= progress;
      }

      final barHeight = math.max(barWidth, size.height * factor);
      final left = i * (barWidth + spacing);
      final top = (size.height - barHeight) / 2;

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, barWidth, barHeight),
          radius,
        ),
        isActive ? activePaint : inactivePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VoiceWaveformPainter oldDelegate) {
    return oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor ||
        oldDelegate.progress != progress ||
        oldDelegate.barCount != barCount ||
        oldDelegate.barWidth != barWidth ||
        oldDelegate.recordingAnimation != recordingAnimation;
  }
}
