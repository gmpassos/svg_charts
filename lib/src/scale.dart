/// Scales and ticks: mapping data values to pixels, and choosing round tick
/// values.
library;

import 'dart:math' as math;

/// Where a value axis starts: at zero, or at the data's lowest value.
///
/// An explicit axis end (`yMin` / `yMax`) always wins over either.
enum ScaleBaseline {
  /// The axis includes zero: it starts at zero for positive values (ends
  /// at zero for negative ones), so lengths and areas are to scale.
  zero,

  /// The axis fits the data: it starts at the lowest value, rounded down
  /// to a tick, and ends at the highest, rounded up, zero included only
  /// when the data crosses it. Differences show better; lengths are no
  /// longer proportional to values.
  min,
}

/// Whether [v] is a value a chart can draw: not null, not NaN, not
/// infinite. Everything else is a gap.
bool isDrawable(num? v) => v != null && v.isFinite;

/// The smallest and largest drawable values in [values], or `null` when
/// there are none.
({num min, num max})? dataExtent(Iterable<num?> values) {
  num? min, max;
  for (final v in values) {
    if (!isDrawable(v)) continue;
    if (min == null || v! < min) min = v;
    if (max == null || v! > max) max = v;
  }
  return min == null ? null : (min: min, max: max!);
}

/// A round step for ticks over [span] with at most [maxTicks] intervals:
/// 1, 2, 2.5 or 5 times a power of ten.
num niceStep(num span, int maxTicks) {
  if (!span.isFinite || span <= 0) return 1;
  final raw = span / math.max(1, maxTicks);
  // A double power: int arithmetic would wrap past 2^63 on the VM
  // (10 × 10^18), giving a negative step (the web would not).
  final magnitude = math.pow(10.0, (math.log(raw) / math.ln10).floor());
  // raw / magnitude is in [1, 10), so one of these always fits.
  final m = const [
    1,
    2,
    2.5,
    5,
  ].firstWhere((m) => m * magnitude >= raw, orElse: () => 10);
  return m * magnitude;
}

/// Round tick values covering [min]–[max], at most [maxTicks] intervals.
///
/// The first tick is at or below [min] and the last at or above [max], so
/// the axis always contains the data. A flat range (`min == max`) is widened
/// around its value: a single value still gets an axis. With [integers]
/// (counts), every tick is a whole number: the step is never below 1, nor
/// 2.5.
///
/// Any magnitude a `double` holds gets ticks: values as tiny as `1e-15`
/// are rounded at their own precision (never all to `0`), and a range so
/// wide that its span, or its last tick, isn't finite falls back to its
/// own ends.
List<num> niceTicks(
  num min,
  num max, {
  int maxTicks = 5,
  bool integers = false,
}) {
  if (!min.isFinite || !max.isFinite) return const [0, 1];
  if (min > max) (min, max) = (max, min);
  if (min == max) {
    final pad = min == 0 ? 1 : min.abs() / 2;
    // Not below zero for a non-negative value: a flat 5 reads 2.5–7.5, a
    // flat 0 reads 0–1.
    final nonNegative = min >= 0;
    min -= pad;
    max += pad;
    if (nonNegative && min < 0) min = 0;
  }
  final span = max - min;
  // `-1e308` to `1e308`: a span past the largest double. No round step
  // exists; the range's own ends are its axis.
  if (!span.isFinite) return [min, max];
  var step = niceStep(span, maxTicks);
  if (integers && step != step.roundToDouble()) {
    // 0.5 → 1, 2.5 → 5: the next step that is whole.
    step = step < 1 ? 1 : step * 2;
  }
  final start = (min / step).floor() * step;
  final ticks = <num>[];
  // An index, not repeated addition: 0.1 + 0.2 drifts, 3 * 0.1 is exact
  // enough once rounded to the step's precision. A nice step needs at most
  // maxTicks + 2 ticks; past a generous bound, or past the largest double,
  // something can't be held (the precision, the magnitude), and the range's
  // ends are its axis.
  final bound = maxTicks * 4 + 8;
  for (var i = 0; ; i++) {
    final t = _roundToStep(start + i * step, step);
    if (!t.isFinite || i > bound) return [min, max];
    ticks.add(t);
    if (t >= max) break;
  }
  return ticks;
}

/// [v] rounded to [step]'s decimal precision (no `0.30000000000000004`).
num _roundToStep(num v, num step) {
  // A whole step needs no rounding; and past 1e15 rounding through an int
  // would saturate on the VM at 9.2e18 (the ticks would never reach the
  // top), while the web would stay exact. Only a whole step: 2.5 isn't
  // (7.5 rounded to 8 spaced the ticks unevenly, and could start the axis
  // above the data); it takes the decimals below.
  if (step >= 1 && step == step.roundToDouble()) {
    return v.abs() < 1e15 ? v.round() : v.roundToDouble();
  }
  // As many decimals as the step has, however small (`5e-16` needs 17): a
  // cap at 12 rounded tiny ticks all to 0, which never reached the top.
  final decimals = math.max(0, -(math.log(step) / math.ln10).floor() + 1);
  final factor = math.pow(10.0, decimals);
  final scaled = v * factor;
  // Past what a double holds as a whole number, rounding can't help.
  if (!factor.isFinite || !scaled.isFinite || scaled.abs() > 9e15) return v;
  final r = scaled.round() / factor;
  return r == r.roundToDouble() && r.abs() < 1e15 ? r.round() : r;
}

/// A linear map from a domain ([domainMin]–[domainMax]) to a pixel range
/// ([rangeStart]–[rangeEnd]); the range may run backwards (y grows down).
class LinearScale {
  /// A scale from the domain to the range.
  const LinearScale(
    this.domainMin,
    this.domainMax,
    this.rangeStart,
    this.rangeEnd,
  );

  /// The domain's low end.
  final num domainMin;

  /// The domain's high end.
  final num domainMax;

  /// The pixel [domainMin] maps to.
  final double rangeStart;

  /// The pixel [domainMax] maps to.
  final double rangeEnd;

  /// The pixel for [v]. A flat domain maps everything to the range's middle.
  double call(num v) {
    final span = domainMax - domainMin;
    if (span == 0) return (rangeStart + rangeEnd) / 2;
    return rangeStart + (v - domainMin) / span * (rangeEnd - rangeStart);
  }
}
