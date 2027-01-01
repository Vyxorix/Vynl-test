import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:vynl/features/effects/domain/audio_effects_models.dart';

/// Parsed AutoEq profile mapped onto Vynl's ISO 10-band EQ + pre-amp dB.
@immutable
class ParsedAutoEqProfile {
  const ParsedAutoEqProfile({
    required this.name,
    required this.preampDb,
    required this.bandGainsDb,
  });

  final String name;
  final double preampDb;
  final List<double> bandGainsDb;
}

/// Pure-Dart parser accepting AutoEq `GraphicEQ:` files and EqualizerAPO
/// `Preamp:` / `Filter N: ON PK Fc ... Gain ... Q ...` `.txt` profiles.
ParsedAutoEqProfile? parseAutoEqText(
  String raw, {
  String fallbackName = 'AutoEq',
}) {
  final lines = raw.split(RegExp(r'\r?\n'));
  double preampDb = 0.0;
  final preampRe = RegExp(
    r'^\s*Preamp:\s*(-?\d+(?:\.\d+)?)\s*dB',
    caseSensitive: false,
  );
  final graphicRe = RegExp(r'^\s*GraphicEQ:\s*(.+)$', caseSensitive: false);
  final filterRe = RegExp(
    r'Filter\s+\d+:\s+ON\s+(?:PK|LSC|HSC|LS|HS)\s+'
    r'Fc\s+(\d+(?:\.\d+)?)\s*Hz\s+'
    r'Gain\s+(-?\d+(?:\.\d+)?)\s*dB',
    caseSensitive: false,
  );

  final points = <(double, double)>[];
  for (final line in lines) {
    final pm = preampRe.firstMatch(line);
    if (pm != null) {
      preampDb = double.tryParse(pm.group(1)!)?.clamp(-12.0, 12.0) ?? 0.0;
      continue;
    }
    final gm = graphicRe.firstMatch(line);
    if (gm != null) {
      for (final pair in gm.group(1)!.split(';')) {
        final parts = pair.trim().split(RegExp(r'\s+'));
        if (parts.length >= 2) {
          final freq = double.tryParse(parts[0]);
          final gain = double.tryParse(parts[1]);
          if (freq != null && gain != null && freq > 0) {
            points.add((freq, gain.clamp(-12.0, 12.0)));
          }
        }
      }
      continue;
    }
    final fm = filterRe.firstMatch(line);
    if (fm != null) {
      final freq = double.tryParse(fm.group(1)!);
      final gain = double.tryParse(fm.group(2)!);
      if (freq != null && gain != null && freq > 0) {
        points.add((freq, gain.clamp(-12.0, 12.0)));
      }
    }
  }

  if (points.isEmpty) {
    return null;
  }

  // Sample nearest log-spaced frequency points onto Vynl's ISO 10-band centers.
  final gains = <double>[];
  for (final targetHz in kIso10BandFrequenciesHz) {
    final targetLog = math.log(targetHz);
    var bestGain = 0.0;
    var bestDist = double.infinity;
    for (final (freq, gain) in points) {
      final dist = (math.log(freq) - targetLog).abs();
      if (dist < bestDist) {
        bestDist = dist;
        bestGain = gain;
      }
    }
    gains.add(bestGain.clamp(-12.0, 12.0));
  }

  return ParsedAutoEqProfile(
    name: fallbackName.trim().isEmpty ? 'AutoEq' : fallbackName.trim(),
    preampDb: preampDb,
    bandGainsDb: List<double>.unmodifiable(gains),
  );
}
