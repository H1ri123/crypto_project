import 'dart:math' as math;
import 'dart:ui';

class TreemapItem<T> {
  const TreemapItem({
    required this.data,
    required this.weight,
  });

  final T data;
  final double weight;
}

class TreemapRect<T> {
  const TreemapRect({
    required this.data,
    required this.rect,
  });

  final T data;
  final Rect rect;
}

List<TreemapRect<T>> computeSquarifiedTreemap<T>({
  required List<TreemapItem<T>> items,
  required Rect bounds,
}) {
  if (items.isEmpty || bounds.width <= 0 || bounds.height <= 0) {
    return const [];
  }

  final positiveWeights = items
      .where((item) => item.weight.isFinite && item.weight > 0)
      .map((item) => item.weight)
      .toList(growable: false);
  final fallbackWeight = positiveWeights.isEmpty
      ? 1.0
      : positiveWeights.reduce(math.min) * 0.5;

  final normalized = items
      .map(
        (item) => (
          data: item.data,
          rawWeight: (item.weight.isFinite && item.weight > 0)
              ? item.weight
              : fallbackWeight,
        ),
      )
      .toList()
    ..sort((a, b) => b.rawWeight.compareTo(a.rawWeight));

  final totalWeight = normalized.fold<double>(
    0,
    (sum, item) => sum + item.rawWeight,
  );
  final totalArea = bounds.width * bounds.height;
  final scale = totalArea / totalWeight;

  final remaining = normalized
      .map((item) => (data: item.data, area: item.rawWeight * scale))
      .toList();

  final results = <TreemapRect<T>>[];
  var rect = bounds;
  var index = 0;

  while (index < remaining.length && rect.width > 0 && rect.height > 0) {
    final shorterSide = math.min(rect.width, rect.height);
    final row = <({T data, double area})>[remaining[index++]];
    var rowArea = row.first.area;
    var bestWorst = _worstAspectRatio(row, rowArea, shorterSide);

    while (index < remaining.length) {
      final candidate = remaining[index];
      final nextArea = rowArea + candidate.area;
      final nextRow = [...row, candidate];
      final nextWorst = _worstAspectRatio(nextRow, nextArea, shorterSide);
      if (nextWorst <= bestWorst) {
        row.add(candidate);
        rowArea = nextArea;
        bestWorst = nextWorst;
        index++;
      } else {
        break;
      }
    }

    final isHorizontalContainer = rect.width >= rect.height;
    if (isHorizontalContainer) {
      final stripWidth = rowArea / rect.height;
      var cursorY = rect.top;
      for (final item in row) {
        final itemHeight = item.area / stripWidth;
        results.add(
          TreemapRect<T>(
            data: item.data,
            rect: Rect.fromLTWH(rect.left, cursorY, stripWidth, itemHeight),
          ),
        );
        cursorY += itemHeight;
      }
      rect = Rect.fromLTRB(
        rect.left + stripWidth,
        rect.top,
        rect.right,
        rect.bottom,
      );
    } else {
      final stripHeight = rowArea / rect.width;
      var cursorX = rect.left;
      for (final item in row) {
        final itemWidth = item.area / stripHeight;
        results.add(
          TreemapRect<T>(
            data: item.data,
            rect: Rect.fromLTWH(cursorX, rect.top, itemWidth, stripHeight),
          ),
        );
        cursorX += itemWidth;
      }
      rect = Rect.fromLTRB(
        rect.left,
        rect.top + stripHeight,
        rect.right,
        rect.bottom,
      );
    }
  }

  return results;
}

double _worstAspectRatio<T>(
  List<({T data, double area})> row,
  double rowArea,
  double side,
) {
  if (row.isEmpty || rowArea <= 0 || side <= 0) {
    return double.infinity;
  }

  var maxArea = row.first.area;
  var minArea = row.first.area;
  for (final item in row) {
    if (item.area > maxArea) maxArea = item.area;
    if (item.area < minArea) minArea = item.area;
  }

  final sideSquared = side * side;
  final areaSquared = rowArea * rowArea;
  return math.max(
    (sideSquared * maxArea) / areaSquared,
    areaSquared / (sideSquared * minArea),
  );
}
