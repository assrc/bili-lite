import 'package:flutter/material.dart';

/// Page snapping tuned for the short distance between the video detail tabs.
///
/// The stock [PageScrollPhysics] requires a slow drag to cross half of the
/// viewport. This switches after a deliberate 12% drag while preserving the
/// usual fling behavior.
class ComfortableTabPagePhysics extends PageScrollPhysics {
  const ComfortableTabPagePhysics({
    required this.currentPage,
    this.switchThreshold = 0.12,
    super.parent,
  });

  final int Function() currentPage;
  final double switchThreshold;

  @override
  ComfortableTabPagePhysics applyTo(ScrollPhysics? ancestor) =>
      ComfortableTabPagePhysics(
        currentPage: currentPage,
        switchThreshold: switchThreshold,
        parent: buildParent(ancestor),
      );

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }

    final tolerance = toleranceFor(position);
    final page = position is PageMetrics
        ? position.page ?? currentPage().toDouble()
        : position.pixels / position.viewportDimension;
    final anchor = currentPage().toDouble();
    var targetPage = anchor;
    if (velocity < -tolerance.velocity) {
      targetPage = anchor - 1;
    } else if (velocity > tolerance.velocity) {
      targetPage = anchor + 1;
    } else if ((page - anchor).abs() >= switchThreshold) {
      targetPage = anchor + (page > anchor ? 1 : -1);
    }

    final minPage = position.minScrollExtent / position.viewportDimension;
    final maxPage = position.maxScrollExtent / position.viewportDimension;
    targetPage = targetPage.clamp(minPage, maxPage);
    final targetPixels = targetPage * position.viewportDimension;
    if ((targetPixels - position.pixels).abs() < tolerance.distance) {
      return null;
    }
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      targetPixels,
      velocity,
      tolerance: tolerance,
    );
  }
}
