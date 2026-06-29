import 'dart:convert';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';

class BarCueDetector {
  BarCueDetector();

  double _scoreThreshold = 0.46;
  double _roiTop = 0.24;
  double _roiBottom = 0.68;
  double _roiLeft = 0.08;
  double _roiRight = 0.92;

  Future<void> init() async {
    final raw = await rootBundle.loadString(
      'assets/ml/model/deadlift_phase_meta.json',
    );
    final jsonMap = json.decode(raw) as Map<String, dynamic>;
    final barCue = jsonMap['bar_cue'];
    if (barCue is Map<String, dynamic>) {
      _scoreThreshold = _doubleValue(barCue, 'score_threshold', _scoreThreshold);

      final roi = barCue['roi'];
      if (roi is Map<String, dynamic>) {
        _roiTop = _doubleValue(roi, 'top', _roiTop);
        _roiBottom = _doubleValue(roi, 'bottom', _roiBottom);
        _roiLeft = _doubleValue(roi, 'left', _roiLeft);
        _roiRight = _doubleValue(roi, 'right', _roiRight);
      }
    }
  }

  bool hasBarbell(CameraImage image) {
    final plane = image.planes.firstOrNull;
    if (plane == null) {
      return false;
    }

    final brightnessGrid = _brightnessGrid(image, plane);
    if (brightnessGrid == null) {
      return false;
    }

    final horizontalScore = _bestAxisScore(
      brightnessGrid,
      horizontal: true,
    );
    final verticalScore = _bestAxisScore(
      brightnessGrid,
      horizontal: false,
    );

    return math.max(horizontalScore, verticalScore) >= _scoreThreshold;
  }

  List<List<double>>? _brightnessGrid(CameraImage image, Plane plane) {
    final width = image.width;
    final height = image.height;
    if (width <= 0 || height <= 0) {
      return null;
    }

    final sampleRows = math.min(height, 48);
    final sampleCols = math.min(width, 64);
    if (sampleRows == 0 || sampleCols == 0) {
      return null;
    }

    final grid = List.generate(
      sampleRows,
      (_) => List<double>.filled(sampleCols, 0.0, growable: false),
      growable: false,
    );

    final rowStart =
        math.max(0, math.min(height - 1, (height * _roiTop).round())).toInt();
    final rowEnd = math.max(
      rowStart + 1,
      math.min(height, (height * _roiBottom).round()),
    ).toInt();
    final colStart =
        math.max(0, math.min(width - 1, (width * _roiLeft).round())).toInt();
    final colEnd = math.max(
      colStart + 1,
      math.min(width, (width * _roiRight).round()),
    ).toInt();
    final rowSpan = rowEnd - rowStart;
    final colSpan = colEnd - colStart;
    final rowStep = rowSpan / sampleRows;
    final colStep = colSpan / sampleCols;
    final bytes = plane.bytes;
    final bytesPerRow = plane.bytesPerRow;
    final bytesPerPixel = plane.bytesPerPixel ?? 1;

    for (var row = 0; row < sampleRows; row += 1) {
      final sourceY =
          math.min(height - 1, rowStart + (row * rowStep).round()).toInt();
      for (var col = 0; col < sampleCols; col += 1) {
        final sourceX =
            math.min(width - 1, colStart + (col * colStep).round()).toInt();
        final index = sourceY * bytesPerRow + sourceX * bytesPerPixel;
        grid[row][col] = _brightnessAt(bytes, index, bytesPerPixel);
      }
    }

    return grid;
  }

  double _bestAxisScore(
    List<List<double>> grid, {
    required bool horizontal,
  }) {
    final lineCount = horizontal ? grid.length : grid.first.length;
    final sampleCount = horizontal ? grid.first.length : grid.length;
    if (lineCount < 3 || sampleCount < 3) {
      return 0.0;
    }

    final lineMeans = List<double>.filled(lineCount, 0.0, growable: false);
    final lineContrasts = List<double>.filled(lineCount, 0.0, growable: false);
    final lineDarkRatios = List<double>.filled(lineCount, 0.0, growable: false);
    final lineRunRatios = List<double>.filled(lineCount, 0.0, growable: false);

    final allValues = <double>[];
    for (final row in grid) {
      allValues.addAll(row);
    }
    final globalMean =
        allValues.reduce((a, b) => a + b) / allValues.length.toDouble();
    final globalVariance = allValues
        .map((value) => math.pow(value - globalMean, 2).toDouble())
        .reduce((a, b) => a + b) /
        allValues.length.toDouble();
    final globalStd = math.sqrt(globalVariance).clamp(1.0, 255.0);
    final darkThreshold = math.max(72.0, globalMean * 0.80);

    for (var line = 0; line < lineCount; line += 1) {
      final values = <double>[];
      for (var sample = 0; sample < sampleCount; sample += 1) {
        values.add(horizontal ? grid[line][sample] : grid[sample][line]);
      }

      final mean = values.reduce((a, b) => a + b) / values.length.toDouble();
      var darkCount = 0;
      var run = 0;
      var longestRun = 0;
      for (final value in values) {
        if (value <= darkThreshold) {
          darkCount += 1;
          run += 1;
        } else {
          if (run > longestRun) {
            longestRun = run;
          }
          run = 0;
        }
      }
      if (run > longestRun) {
        longestRun = run;
      }

      final neighborStart = math.max(0, line - 2);
      final neighborEnd = math.min(lineCount - 1, line + 2);
      var neighborTotal = 0.0;
      var neighborCount = 0;
      for (var neighbor = neighborStart; neighbor <= neighborEnd; neighbor += 1) {
        if (neighbor == line) {
          continue;
        }
        neighborTotal += horizontal
            ? grid[neighbor].reduce((a, b) => a + b) / grid[neighbor].length
            : grid.map((row) => row[neighbor]).reduce((a, b) => a + b) /
                grid.length.toDouble();
        neighborCount += 1;
      }

      final neighborMean =
          neighborCount == 0 ? mean : neighborTotal / neighborCount.toDouble();
      final contrast = (mean - neighborMean).abs() / globalStd;

      lineMeans[line] = mean;
      lineContrasts[line] = contrast;
      lineDarkRatios[line] = darkCount / sampleCount.toDouble();
      lineRunRatios[line] = longestRun / sampleCount.toDouble();
    }

    var bestScore = 0.0;
    for (var line = 1; line < lineCount - 1; line += 1) {
      final meanDeviation = (lineMeans[line] -
              ((lineMeans[line - 1] + lineMeans[line + 1]) / 2.0))
          .abs() /
          globalStd;
      final contrastScore = math.min(1.0, (lineContrasts[line] + meanDeviation) / 3.0);
      final score = (contrastScore * 0.55) +
          (lineDarkRatios[line] * 0.25) +
          (lineRunRatios[line] * 0.20);
      if (score > bestScore) {
        bestScore = score;
      }
    }

    return bestScore;
  }

  double _brightnessAt(List<int> bytes, int index, int bytesPerPixel) {
    if (bytesPerPixel >= 4 && index + 2 < bytes.length) {
      final blue = bytes[index].toDouble();
      final green = bytes[index + 1].toDouble();
      final red = bytes[index + 2].toDouble();
      return (0.114 * blue) + (0.587 * green) + (0.299 * red);
    }

    if (index < bytes.length) {
      return bytes[index].toDouble();
    }

    return 0.0;
  }

  double _doubleValue(
    Map<String, dynamic> map,
    String key,
    double fallback,
  ) {
    final value = map[key];
    if (value is num) {
      return value.toDouble();
    }
    return fallback;
  }
}

extension on List<Plane> {
  Plane? get firstOrNull => isEmpty ? null : first;
}
