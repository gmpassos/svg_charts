/// Vertical columns: single, grouped or stacked, and histograms.
library;

import 'dart:math' as math;

import '../chart.dart';
import '../format.dart';
import '../hints.dart';
import '../scale.dart';
import '../series.dart';
import '../stats.dart';
import '../svg_writer.dart';
import '../theme.dart';

/// How a column or bar chart draws several series.
enum BarMode {
  /// Side by side within each category.
  grouped,

  /// On top of each other: positives up from the baseline, negatives down.
  stacked,
}

/// A vertical column chart: one column per category, or per category and
/// series ([BarMode.grouped] or [BarMode.stacked]).
///
/// Columns start at a zero baseline, so negative values hang below it
/// (drawn in the palette's negative colour for a single series; several
/// series keep their own colours, as colour names the series). With
/// [baseline] [ScaleBaseline.min] the axis fits the data instead, and
/// columns start at the axis' end nearest zero. A `null` value draws no
/// column. Each column has a hint: its category, its
/// series and value, and with [shares] its share of the whole.
///
/// ```dart
/// final svg = ColumnChart.of(
///   [12, 30, 18],
///   labels: ['Jan', 'Feb', 'Mar'],
///   title: 'Orders',
/// ).render();
/// ```
class ColumnChart implements SvgChart {
  /// A chart of [series], one value per category in [labels].
  const ColumnChart(
    this.series, {
    this.labels = const [],
    this.width = 480,
    this.height = 240,
    this.title,
    this.description,
    this.theme = SvgChartTheme.auto,
    this.responsive = false,
    this.mode = BarMode.grouped,
    this.xLabels = XLabels.auto,
    this.legend = LegendPosition.auto,
    this.valueFormat = formatNumber,
    this.tickFormat = formatCompact,
    this.shares = false,
    this.hint,
    this.yMin,
    this.yMax,
    this.baseline = ScaleBaseline.zero,
    this.groupGap = 0.2,
    this.caption,
    this.grid = true,
    this.valueLabels = false,
    this.signColors = SignColors.auto,
    this.integerTicks = false,
  });

  /// A chart of one series of [values]; [name] names it in hints.
  ColumnChart.of(
    List<num?> values, {
    String name = '',
    List<String> labels = const [],
    double width = 480,
    double height = 240,
    String? title,
    String? description,
    SvgChartTheme theme = SvgChartTheme.auto,
    bool responsive = false,
    XLabels xLabels = XLabels.auto,
    NumberFormatter valueFormat = formatNumber,
    NumberFormatter tickFormat = formatCompact,
    bool shares = false,
    HintBuilder? hint,
    num? yMin,
    num? yMax,
    ScaleBaseline baseline = ScaleBaseline.zero,
    double groupGap = 0.2,
    String? caption,
    bool grid = true,
    bool valueLabels = false,
    SignColors signColors = SignColors.auto,
    bool integerTicks = false,
  }) : this(
         [Series(values, name: name)],
         labels: labels,
         width: width,
         height: height,
         title: title,
         description: description,
         theme: theme,
         responsive: responsive,
         xLabels: xLabels,
         valueFormat: valueFormat,
         tickFormat: tickFormat,
         shares: shares,
         hint: hint,
         yMin: yMin,
         yMax: yMax,
         baseline: baseline,
         groupGap: groupGap,
         caption: caption,
         grid: grid,
         valueLabels: valueLabels,
         signColors: signColors,
         integerTicks: integerTicks,
       );

  /// The data: one value per category in each series.
  final List<Series> series;

  /// The categories' names, under the columns and in the hints.
  final List<String> labels;

  /// The chart's width in px (its view box width when [responsive]).
  final double width;

  /// The chart's height in px.
  final double height;

  /// Drawn above the chart, and its accessible name.
  final String? title;

  /// The chart's accessible description (`<desc>`).
  final String? description;

  /// Colours and type.
  final SvgChartTheme theme;

  /// Whether the SVG takes its container's width.
  final bool responsive;

  /// How several series are drawn.
  final BarMode mode;

  /// Which category labels are written.
  final XLabels xLabels;

  /// Where the legend goes (by default: at the top for 2+ series).
  final LegendPosition legend;

  /// Values in hints.
  final NumberFormatter valueFormat;

  /// Values on the axis.
  final NumberFormatter tickFormat;

  /// Whether hints show each value's share of the whole: of its series'
  /// total when grouped, of its category's stack when stacked. Only for
  /// values that add up (counts, sums), never averages; no share is shown
  /// where a negative value makes the whole meaningless.
  final bool shares;

  /// Writes each column's hint instead of the default.
  final HintBuilder? hint;

  /// The value axis' low end (by default the lowest value, or zero: see
  /// [baseline]).
  final num? yMin;

  /// The value axis' high end (by default the highest value, or zero: see
  /// [baseline]).
  final num? yMax;

  /// Where the value axis starts when [yMin] / [yMax] don't say:
  /// [ScaleBaseline.zero] (the default) includes zero, so heights are to
  /// scale; [ScaleBaseline.min] fits the axis to the data, a little past
  /// the value nearest zero so its column still shows, to compare values
  /// that differ little next to their size. Stacked columns fit their
  /// stacks' ends; the segments below the axis are cut at it.
  final ScaleBaseline baseline;

  /// The space between categories, as a fraction of each one's slot.
  final double groupGap;

  /// A line under the chart (what the axes show, a source).
  final String? caption;

  /// Whether to draw grid lines at the ticks.
  final bool grid;

  /// Whether to write each value at its column's end: above a positive
  /// column, below a negative one (the side away from zero), so a
  /// downloaded file reads without hovering. Stacked: each category's total,
  /// at its stack's end. A value is left out where its column is too narrow
  /// for its text (the hint still says it); one that would leave the plot
  /// goes inside its column's end instead.
  final bool valueLabels;

  /// When a negative value is drawn in the palette's negative colour (by
  /// default with one series only; see [SignColors]).
  final SignColors signColors;

  /// Whether every tick of the value axis is a whole number (counts: no
  /// `0.5` between 0 and 1).
  final bool integerTicks;

  @override
  String render() {
    final n = [
      labels.length,
      for (final s in series) s.values.length,
    ].fold(0, math.max);
    // Unique, and numbered when unnamed among several: the legend's and
    // the hints' names ([seriesNames]).
    final names = seriesNames([for (final s in series) s.name]);
    final w = SvgWriter();
    openChart(
      w,
      theme,
      width: width,
      height: height,
      title: title,
      description: description,
      responsive: responsive,
      kind: 'column-chart',
    );
    final stacked = mode == BarMode.stacked && series.length > 1;
    num? at(Series s, int i) {
      final v = i < s.values.length ? s.values[i] : null;
      return isDrawable(v) ? v : null;
    }

    // Stacked: each category's positive and negative sums bound the axis.
    // A sum only where the category has a value that way: an all-positive
    // category's empty negative sum (0) would otherwise pin the axis to
    // zero, and ScaleBaseline.min could never fit the stacks. (With
    // ScaleBaseline.zero the domain includes zero anyway.)
    final domainValues = stacked
        ? [
            for (var i = 0; i < n; i++) ...[
              if (series.any((s) => (at(s, i) ?? 0) > 0))
                series.fold<num>(0, (a, s) => a + math.max(0, at(s, i) ?? 0)),
              if (series.any((s) => (at(s, i) ?? 0) < 0))
                series.fold<num>(0, (a, s) => a + math.min(0, at(s, i) ?? 0)),
            ],
          ]
        : [
            for (final s in series)
              for (var i = 0; i < n; i++) at(s, i),
          ];
    var domain = valueDomain(
      domainValues,
      baseline: baseline,
      bars: true,
      min: yMin,
      max: yMax,
    );
    if (valueLabels) {
      // Room past the longest columns for their values: the axis runs 12%
      // of its span further on each side the data reaches (not past an
      // explicit yMin / yMax), so the values go outside the columns; the
      // nice ticks round it up.
      final pad = (domain.max - domain.min) * 0.12;
      domain = (
        min: yMin == null && domain.min < 0 ? domain.min - pad : domain.min,
        max: yMax == null && domain.max > 0 ? domain.max + pad : domain.max,
      );
    }
    final frame = writeFrame(
      w,
      theme,
      width: width,
      height: height,
      domain: domain,
      title: title,
      legend: names,
      legendPosition: legend,
      categoryLabels: xLabels != XLabels.none && n > 0,
      tickFormat: tickFormat,
      grid: grid,
      caption: caption,
      axisNearestZero: true,
      integerTicks: integerTicks,
      // Drawn over the columns ([writeBaseline]), not under them.
      baselineAfterMarks: true,
    );
    final area = frame.area;
    final y = frame.scale;
    // The baseline: zero, or the axis' end nearest it (a fitted axis).
    final base = y(math.max(frame.ticks.first, math.min(0, frame.ticks.last)));
    // A value past an explicit yMin / yMax is cut at the axis' end, never
    // drawn over the title, legend or labels (its hint keeps the value).
    double yIn(num v) => y(v).clamp(area.top, area.bottom);
    final slot = n == 0 ? 0.0 : area.width / n;
    final groupW = slot * (1 - groupGap.clamp(0, 0.9));
    final k = stacked ? 1 : math.max(1, series.length);
    final barW = math.max(1.0, (groupW - 2 * (k - 1)) / k);
    String label(int i) => i < labels.length ? labels[i] : '${i + 1}';
    // Through at(): NaN and infinity are gaps here, as everywhere (raw, one
    // NaN would make no whole, and no share would show).
    final totals = [
      for (final s in series)
        shares ? totalOf([for (var i = 0; i < n; i++) at(s, i)]) : null,
    ];
    // The values to write ([valueLabels]), after the marks (over them):
    // each column's (a stack's: its category's total) centre, its drawn
    // ends, its value and the room its text has.
    final valueTexts = <({double cx, double top, double bottom, num v})>[];

    w.open('g', {'class': theme.cls('marks')});
    for (var i = 0; i < n; i++) {
      final groupX = area.left + i * slot + (slot - groupW) / 2;
      // Stacked: the running sums above and below the baseline.
      num up = 0, down = 0;
      final stackTotal = stacked && shares
          ? totalOf([for (final s in series) at(s, i)])
          : null;
      // The outermost segment each way gets the rounded end.
      var lastUp = -1, lastDown = -1;
      if (stacked) {
        for (var s = 0; s < series.length; s++) {
          final v = at(series[s], i);
          if (v == null || v == 0) continue;
          if (v > 0) lastUp = s;
          if (v < 0) lastDown = s;
        }
      }
      for (var s = 0; s < series.length; s++) {
        final v = at(series[s], i);
        if (v == null) continue;
        final x = stacked ? groupX : groupX + s * (barW + 2);
        final double y0, y1;
        // Whether a stacked segment starts past the axis' end (a fitted
        // axis cuts the stack): it then starts at the axis line itself, with
        // no neighbour there to leave a gap from.
        var stackStartCut = false;
        if (stacked) {
          final from = v >= 0 ? up : down;
          final to = from + v;
          if (v >= 0) {
            up = to;
          } else {
            down = to;
          }
          y0 = yIn(from);
          y1 = yIn(to);
          stackStartCut = y(from) != y0;
        } else {
          y0 = base;
          y1 = yIn(v);
        }
        final mark = ChartMark(
          index: i,
          label: label(i),
          value: v,
          series: names[s],
          seriesIndex: s,
        );
        final lines =
            hint?.call(mark) ??
            markHint(
              mark.label,
              v,
              measure: names[s],
              total: stacked ? stackTotal : totals[s],
              format: valueFormat,
            );
        openMark(w, theme, lines, index: i, series: s);
        // The hit target: the column's whole height, so a short column is
        // as easy to point at as a tall one.
        w.empty('rect', {
          'class': theme.cls('hit'),
          'x': x,
          'y': area.top,
          'width': barW,
          'height': area.height,
          'fill': 'transparent',
        });
        var top = math.min(y0, y1), bottom = math.max(y0, y1);
        // Stacked segments: a 2 px surface gap between neighbours.
        if (stacked) {
          if (v > 0 && s != lastUp) top += 1;
          if (v > 0 && up - v != 0 && !stackStartCut) bottom -= 1;
          if (v < 0 && s != lastDown) bottom -= 1;
          if (v < 0 && down - v != 0 && !stackStartCut) top += 1;
        }
        final h = bottom - top;
        if (h > 0) {
          // A non-zero value is at least a sliver: 1 px, from its start
          // (the baseline's side), so a tiny positive column never pokes
          // below zero nor a negative one above it.
          if (h < 1 && v > 0) top = bottom - 1;
          final rounded = !stacked || s == (v >= 0 ? lastUp : lastDown);
          final negative = negativeColored(signColors, series.length, v);
          w.empty('path', {
            'class':
                '${theme.cls('bar')} '
                '${negative ? theme.cls('neg') : seriesClass(theme, s)}',
            'd': roundedBarPath(
              x,
              top,
              barW,
              math.max(h, 1),
              rounded ? math.min(4, barW / 2) : 0,
              v >= 0 ? 'top' : 'bottom',
            ),
            'fill': negative
                ? theme.palette.negative
                : theme.palette.seriesColor(s),
          });
        }
        // A value cut away by an explicit yMin / yMax (no column drawn at
        // all) has no label: it would sit on the axis as if it had one.
        if (valueLabels && !stacked && (h > 0 || v == 0)) {
          valueTexts.add((
            cx: x + barW / 2,
            top: top,
            bottom: math.max(bottom, top + 1),
            v: v,
          ));
        }
        w.close('g');
      }
      // A stack's label: its category's total, at the end of the stack on
      // the total's side; any category with a value has one (all zeros
      // read "0", as a single column of 0 does), none without values.
      if (valueLabels && stacked && series.any((s) => at(s, i) != null)) {
        final total = up + down;
        valueTexts.add((
          cx: groupX + groupW / 2,
          top: yIn(total >= 0 ? up : 0),
          bottom: yIn(total >= 0 ? 0 : down),
          v: total,
        ));
      }
    }
    w.close('g');
    // Zero (or the axis' end nearest it) over the columns that start there
    // (the frame leaves it to the chart: under them, it showed only between
    // them). An empty chart has it too.
    writeBaseline(w, theme, area, base);
    _writeValueTexts(
      w,
      valueTexts,
      area,
      // Grouped: a column's own width; else its category's slot.
      room: stacked || series.length == 1 ? slot - 2 : barW + 2,
    );
    if (xLabels != XLabels.none && n > 0) {
      writeXLabels(
        w,
        theme,
        [for (var i = 0; i < n; i++) label(i)],
        [for (var i = 0; i < n; i++) area.left + (i + 0.5) * slot],
        area,
        xLabels,
      );
    }
    w.close('svg');
    return w.toString();
  }

  /// Writes [texts] ([valueLabels]): each value centred on its column, past
  /// its end away from zero (above a positive column, below a negative
  /// one), or inside that end when outside would leave the plot (the
  /// tallest column of an axis ending at its value), in the surface colour
  /// over the column. Left out when wider than [room] (a column too
  /// narrow).
  void _writeValueTexts(
    SvgWriter w,
    List<({double cx, double top, double bottom, num v})> texts,
    PlotArea area, {
    required double room,
  }) {
    if (texts.isEmpty) return;
    final small = theme.smallFontSize;
    w.open('g', {'class': theme.cls('values')});
    for (final t in texts) {
      final text = valueFormat(t.v);
      if (estimateTextWidth(text, small) > room) continue;
      final positive = t.v >= 0;
      // Outside: above (the baseline 4 px over the column) or below.
      var y = positive ? t.top - 4 : t.bottom + small + 2;
      var inside = false;
      if (positive && y - small < area.top) {
        y = t.top + small + 2;
        inside = true;
      } else if (!positive && y > area.bottom) {
        y = t.bottom - 4;
        inside = true;
      }
      // Inside a column too short to hold it, the text would spill over
      // what's around it: left out (the hint still says it).
      if (inside && t.bottom - t.top < small + 4) continue;
      w.element('text', text, {
        'class':
            '${theme.cls(inside ? 'bg' : 'label')} '
            '${theme.cls('small')}',
        'x': t.cx,
        'y': y,
        'text-anchor': 'middle',
        'fill': inside ? theme.palette.surface : theme.palette.textSecondary,
      });
    }
    w.close('g');
  }

  @override
  String toString() => render();
}

/// A histogram: [values] counted into equal-width bins, drawn as touching
/// columns, each hint giving its range, count and share of all values.
class Histogram implements SvgChart {
  /// A histogram of [values] in [bins] bins (non-finite values skipped).
  const Histogram(
    this.values, {
    this.bins = 10,
    this.width = 480,
    this.height = 240,
    this.title,
    this.description,
    this.theme = SvgChartTheme.auto,
    this.responsive = false,
    this.binFormat = formatCompact,
    this.measure = 'count',
    this.caption,
  });

  /// The values counted.
  final List<num?> values;

  /// How many bins.
  final int bins;

  /// The chart's width in px.
  final double width;

  /// The chart's height in px.
  final double height;

  /// Drawn above the chart, and its accessible name.
  final String? title;

  /// The chart's accessible description.
  final String? description;

  /// Colours and type.
  final SvgChartTheme theme;

  /// Whether the SVG takes its container's width.
  final bool responsive;

  /// The bins' bounds in labels and hints.
  final NumberFormatter binFormat;

  /// The name of what a bin counts, in hints.
  final String measure;

  /// A line under the chart.
  final String? caption;

  @override
  String render() {
    final b = histogramBins(values, bins);
    return ColumnChart(
      [
        Series([for (final bin in b) bin.count], name: measure),
      ],
      labels: [
        for (final bin in b)
          // A bin of no width (every value the same) is that value, not
          // "1–1".
          bin.start == bin.end
              ? binFormat(bin.start)
              : '${binFormat(bin.start)}–${binFormat(bin.end)}',
      ],
      width: width,
      height: height,
      title: title,
      description: description,
      theme: theme,
      responsive: responsive,
      groupGap: 0.04,
      shares: true,
      caption: caption,
      // Counts: whole ticks, never 0.5.
      integerTicks: true,
    ).render();
  }

  @override
  String toString() => render();
}
