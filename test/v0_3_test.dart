// 0.3.0: values written at the columns, sign colours, whole ticks for
// counts, the zero axis over the marks, unnamed series named, and the
// fixes (tiny and huge magnitudes, XML-forbidden characters, a sliver's
// side, the pie's "Other" label, the stat tile's change).
import 'package:svg_charts/svg_charts.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';

import 'helpers.dart';

/// The bars' paths of [root], with their classes.
List<({String cls, double top, double bottom})> barsOf(XmlElement root) => [
  for (final b in byClass(root, 'bar'))
    (
      cls: b.getAttribute('class')!,
      top: pathBounds(b.getAttribute('d')!).minY,
      bottom: pathBounds(b.getAttribute('d')!).maxY,
    ),
];

/// The value texts of a column chart ([ColumnChart.valueLabels]).
List<XmlElement> valuesOf(XmlElement root) => [
  for (final g in byClass(root, 'values')) ...g.findElements('text'),
];

/// The y of [root]'s value axis line (its zero, or baseline).
double axisY(XmlElement root) => numAttr(byClass(root, 'axis').single, 'y1');

void main() {
  group('niceTicks at any magnitude', () {
    test('tiny values get their own ticks, never all 0', () {
      final ticks = niceTicks(1e-15, 3e-15);
      expect(ticks.length, lessThanOrEqualTo(7));
      expect(ticks.first, lessThanOrEqualTo(1e-15));
      expect(ticks.last, greaterThanOrEqualTo(3e-15));
      expect(ticks.toSet(), hasLength(ticks.length), reason: 'all distinct');
      // A chart of them: a few grid lines, not a thousand.
      final svg = ColumnChart.of([1e-15, 2e-15, 3e-15]).render();
      expect(svg.length, lessThan(20000));
    });

    test('a span past the largest double, or a tick past it: the ends', () {
      expect(niceTicks(-1e308, 1e308), [-1e308, 1e308]);
      final ticks = niceTicks(1e300, 1.7e308);
      expect(ticks.every((t) => t.isFinite), isTrue);
      expect(ticks.last, greaterThanOrEqualTo(1.7e308));
    });

    test('a 2.5 step keeps its halves (evenly spaced, covering the data)', () {
      // Its ticks went through the whole-number rounding: 7.5 became 8.
      expect(niceTicks(7.6, 12.1, maxTicks: 2), [7.5, 10, 12.5]);
      final t = niceTicks(7.655, 12.06, maxTicks: 2);
      expect(t.first, lessThanOrEqualTo(7.655));
      expect(t.last, greaterThanOrEqualTo(12.06));
      // Whole steps are unchanged.
      expect(niceTicks(0, 100), [0, 20, 40, 60, 80, 100]);
    });

    test('integers: whole ticks for counts', () {
      expect(niceTicks(0, 2), [0, 0.5, 1, 1.5, 2]);
      expect(niceTicks(0, 2, integers: true), [0, 1, 2]);
      // 2.5 is not whole: 5.
      final t = niceTicks(0, 12, maxTicks: 5, integers: true);
      expect(t.every((v) => v == v.roundToDouble()), isTrue);
    });

    test('a histogram counts: whole ticks, and one value is its label', () {
      final root = parseSvg(const Histogram([1, 1, 1, 1]).render());
      final ticks = [
        for (final t in byClass(root, 'tick'))
          if (t.getAttribute('text-anchor') == 'end') t.innerText,
      ];
      expect(ticks, everyElement(isNot(contains('.'))));
      expect(textsOf(root), contains('1'));
      expect(textsOf(root).join(), isNot(contains('1–1')));
    });
  });

  group('XML-forbidden characters', () {
    test('control characters and lone surrogates become U+FFFD', () {
      expect(escapeXml('a\u0007b'), 'a�b');
      expect(escapeXml('tab\tline\ncr\r'), 'tab\tline\ncr\r');
      expect(escapeXml('￾￿'), '��');
      expect(escapeXml('lone \uD83D here'), 'lone � here');
      expect(escapeXml('lone \uDE00 here'), 'lone � here');
      // A pair (an emoji) is kept.
      expect(escapeXml('😀 <ok>'), '😀 &lt;ok&gt;');
    });

    test('attributes keep their line breaks as references', () {
      final w = SvgWriter()..empty('x', {'h': 'a\nb\tc\rd'});
      expect(w.toString(), '<x h="a&#10;b&#9;c&#13;d"/>');
      // A hint, parsed as XML, keeps its lines (raw, a parser would make
      // them spaces).
      final root = parseSvg(
        ColumnChart.of([3], labels: const ['Jan'], name: 'orders').render(),
      );
      expect(hintsOf(root).single, 'Jan\norders: 3');
    });

    test('a chart of such labels is well-formed XML', () {
      final svg = PieChart.of([1, 2], labels: ['a\u0007b', 'c']).render();
      expect(svg, isNot(contains('\u0007')));
      // XmlDocument rejects forbidden characters only in strict parsers;
      // the code point itself is the check.
      expect(() => parseSvg(svg), returnsNormally);
      expect(svg, contains('a�b'));
    });
  });

  group('column value labels', () {
    test('above a positive column, below a negative one', () {
      final root = parseSvg(
        ColumnChart.of(
          [12, -9, 3],
          labels: const ['a', 'b', 'c'],
          valueLabels: true,
        ).render(),
      );
      final bars = barsOf(root);
      final texts = valuesOf(root);
      expect([for (final t in texts) t.innerText], ['12', '-9', '3']);
      // Outside each column, on its far side from zero.
      expect(numAttr(texts[0], 'y'), lessThan(bars[0].top));
      expect(numAttr(texts[1], 'y'), greaterThan(bars[1].bottom));
      expect(numAttr(texts[2], 'y'), lessThan(bars[2].top));
      // The axis leaves them room: none had to go inside.
      expect(
        byClass(root, 'values').single
            .findElements('text')
            .where((t) => (t.getAttribute('class') ?? '').contains('svgc-bg')),
        isEmpty,
      );
    });

    test('off by default; left out where a column is too narrow', () {
      expect(valuesOf(parseSvg(ColumnChart.of([1, 2]).render())), isEmpty);
      final narrow = parseSvg(
        ColumnChart.of(
          [for (var i = 0; i < 60; i++) 123456 + i],
          width: 300,
          valueLabels: true,
        ).render(),
      );
      expect(valuesOf(narrow), isEmpty);
    });

    test('stacked: each category\'s total at its stack\'s end', () {
      final root = parseSvg(
        ColumnChart(
          const [
            Series([5, -2], name: 'a'),
            Series([3, -4], name: 'b'),
          ],
          labels: const ['x', 'y'],
          mode: BarMode.stacked,
          valueLabels: true,
        ).render(),
      );
      expect([for (final t in valuesOf(root)) t.innerText], ['8', '-6']);
    });

    test('an explicit yMax is kept: the tallest value goes inside', () {
      final root = parseSvg(
        ColumnChart.of([10, 5], yMax: 10, valueLabels: true).render(),
      );
      final first = valuesOf(root).first;
      expect(first.getAttribute('class'), contains('svgc-bg'));
    });

    test('an explicit yMin: the lowest negative value goes inside', () {
      final root = parseSvg(
        ColumnChart.of([-10, 5], yMin: -10, valueLabels: true).render(),
      );
      final texts = valuesOf(root);
      expect(texts.first.innerText, '-10');
      expect(texts.first.getAttribute('class'), contains('svgc-bg'));
      // Inside its column, above its end.
      expect(numAttr(texts.first, 'y'), lessThan(barsOf(root).first.bottom));
    });

    test('a value cut away by the axis, or a column too short for it '
        'inside, has no label', () {
      // -5 under yMin 0: no column, no label (it was invisible text).
      expect(
        [
          for (final t in valuesOf(
            parseSvg(
              ColumnChart.of([-5, 100], yMin: 0, valueLabels: true).render(),
            ),
          ))
            t.innerText,
        ],
        ['100'],
      );
      // 10 under yMin 50: none on the axis as if it were drawn.
      expect(
        [
          for (final t in valuesOf(
            parseSvg(
              ColumnChart.of([10, 80], yMin: 50, valueLabels: true).render(),
            ),
          ))
            t.innerText,
        ],
        ['80'],
      );
    });

    test('stacked zeros read "0", as a column of 0 does', () {
      final root = parseSvg(
        ColumnChart(
          const [
            Series([0, 4], name: 'a'),
            Series([0, 2], name: 'b'),
          ],
          mode: BarMode.stacked,
          valueLabels: true,
        ).render(),
      );
      expect([for (final t in valuesOf(root)) t.innerText], ['0', '6']);
    });
  });

  group('sign colours', () {
    List<bool> negatives(SvgChart chart) => [
      for (final b in barsOf(parseSvg(chart.render())))
        b.cls.contains('svgc-neg'),
    ];
    const two = [
      Series([3, -2], name: 'a'),
      Series([-1, 4], name: 'b'),
    ];

    test('auto: one series only', () {
      expect(negatives(ColumnChart.of([3, -2])), [false, true]);
      expect(negatives(ColumnChart(two)), [false, false, false, false]);
    });

    test('always: several series too; never: none', () {
      expect(negatives(ColumnChart(two, signColors: SignColors.always)), [
        false,
        true,
        true,
        false,
      ]);
      expect(negatives(ColumnChart.of([3, -2], signColors: SignColors.never)), [
        false,
        false,
      ]);
      expect(negatives(BarChart(two, signColors: SignColors.always)), [
        false,
        true,
        true,
        false,
      ]);
      expect(negatives(BarChart.of([3, -2], signColors: SignColors.never)), [
        false,
        false,
      ]);
    });
  });

  group('the zero axis over the marks', () {
    test('columns: drawn after them', () {
      final root = parseSvg(ColumnChart.of([5, -5]).render());
      final order = [
        for (final e in root.descendantElements)
          if ((e.getAttribute('class') ?? '').contains('svgc-axis'))
            'axis'
          else if ((e.getAttribute('class') ?? '').contains('svgc-bar'))
            'bar',
      ];
      expect(order.last, 'axis');
      expect(order.where((o) => o == 'axis'), hasLength(1));
    });

    test('bars: drawn after them', () {
      final root = parseSvg(BarChart.of([5, -5]).render());
      final order = [
        for (final e in root.descendantElements)
          if ((e.getAttribute('class') ?? '').contains('svgc-axis'))
            'axis'
          else if ((e.getAttribute('class') ?? '').contains('svgc-bar'))
            'bar',
      ];
      expect(order.last, 'axis');
    });

    test('a tiny positive column\'s sliver is above zero', () {
      final root = parseSvg(ColumnChart.of([-100, 0.2]).render());
      final zero = axisY(root);
      final sliver = barsOf(root)[1];
      expect(sliver.bottom, closeTo(zero, 0.01));
      expect(sliver.top, lessThan(zero));
    });
  });

  group('unnamed series', () {
    test('named in the legend and the hints', () {
      final root = parseSvg(
        const ColumnChart([
          Series([1, 2]),
          Series([2, 1]),
        ]).render(),
      );
      final legend = byClass(root, 'legend').single;
      expect(
        [for (final t in legend.findAllElements('text')) t.innerText],
        ['series 1', 'series 2'],
      );
      final hints = hintsOf(root);
      expect(hints[0], contains('series 1'));
      expect(hints[1], contains('series 2'));
    });

    test('repeated names made unique', () {
      final root = parseSvg(
        const BarChart([
          Series([1], name: 'web'),
          Series([2], name: 'web'),
        ]).render(),
      );
      final legend = byClass(root, 'legend').single;
      expect(
        [for (final t in legend.findAllElements('text')) t.innerText],
        ['web', 'web (2)'],
      );
    });
  });

  test('PieChart.of names the folded slice', () {
    final root = parseSvg(
      PieChart.of([9, 8, 7, 1, 1], maxSlices: 3, otherLabel: 'Outros').render(),
    );
    expect(textsOf(root).join(' '), contains('Outros'));
    expect(textsOf(root).join(' '), isNot(contains('Other')));
  });

  group('the stat tile\'s change', () {
    String deltaOf(StatTile tile) => textsOf(parseSvg(tile.render()))[2];

    test('no change has no arrow, unless told', () {
      expect(
        deltaOf(const StatTile(label: 'x', value: '1', delta: '0%')),
        '0%',
      );
      expect(
        deltaOf(const StatTile(label: 'x', value: '1', delta: '+0.0 today')),
        '+0.0 today',
      );
      expect(
        deltaOf(const StatTile(label: 'x', value: '1', delta: '0%', up: true)),
        '▲ 0%',
      );
      expect(
        deltaOf(const StatTile(label: 'x', value: '1', delta: '-3%')),
        '▼ -3%',
      );
      expect(
        deltaOf(const StatTile(label: 'x', value: '1', delta: '0.5%')),
        '▲ 0.5%',
      );
    });

    test('cut to the room the sparkline leaves', () {
      final long = deltaOf(
        const StatTile(
          label: 'x',
          value: '1',
          delta: '+12% since last week, a long time',
          trendValues: [1, 2, 3],
        ),
      );
      expect(long, endsWith('…'));
      // Without a sparkline, the whole tile's width.
      final wide = deltaOf(
        const StatTile(label: 'x', value: '1', delta: '+12% since last week'),
      );
      expect(wide, '▲ +12% since last week');
    });
  });
}
