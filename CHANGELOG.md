## 0.3.0

**Values on columns, sign colours, whole ticks.** The defaults are unchanged
except where noted below.

- `ColumnChart` (and `.of`):
  - **`valueLabels:`** writes each value at its column's end, away from zero:
    above a positive column, below a negative one. A stack shows its
    category's total. The axis runs 12% further on each side the data
    reaches, so the values sit outside the columns; with an explicit `yMin` /
    `yMax` a value that can't fit goes inside its column's end. A value is
    left out where its column is too narrow for its text.
  - **`signColors:`** (`SignColors.auto`, `always`, `never`) decides when a
    negative value takes the palette's negative colour: with one series only
    (as before), with several series too, or never. `BarChart` takes it as
    well.
  - **`integerTicks:`** keeps the value axis to whole numbers (no 0.5 between
    0 and 1). `Histogram` turns it on, since it draws counts.
- **The zero axis is drawn over the columns and bars.** Before, they covered
  it, and with values of both signs it showed only between them.
- **Unnamed series are named.** With several series, an unnamed one is
  `series 2` in the legend and the hints (`ColumnChart` and `BarChart` had
  blank legend entries and hints that didn't say the series; `LineChart`'s
  legend was blank). A repeated name gets ` (2)`.
- `PieChart.of` takes `otherLabel:`, as the main constructor does.
- `niceTicks` takes `integers:`.

Fixes:

- **Tiny and huge values:**
  - `niceTicks` rounded ticks to at most 12 decimals, so values like `1e-15`
    gave a thousand ticks all labelled `0` (a 184 KB SVG). They now round at
    their own precision.
  - A span past the largest double (`-1e308` to `1e308`), or a last tick past
    it, now falls back to the range's own ends instead of a thousand ticks or
    an `Infinity` tick.
- **Characters XML forbids:** a control character (U+0007…), U+FFFE/FFFF or a
  lone surrogate in a label made a standalone `.svg` invalid, and an image
  viewer rejected it. `escapeXml` now writes U+FFFD in their place.
- **The 1 px minimum of a tiny positive column** extended below zero
  (`[-100, 0.2]`). It now grows up from the baseline.
- **`StatTile`:** the change ran over the sparkline and past the tile, so it is
  now cut to the room left. A change of zero (`0%`) had an up arrow and now
  has none, unless `up:` says otherwise.
- **`Histogram`:** a bin of one value (every value equal) is labelled with it,
  not `1–1`.
- **A 2.5 tick step kept its halves:** such a step went through the
  whole-number rounding, so 7.5 became 8. The ticks were unevenly spaced
  (`8, 10, 13`), and the axis could start above the data. Short plots (under
  ~96 px) use two intervals, where 2.5 is common.
- **Line breaks in attributes:** a hint's lines (`data-hint`) are written with
  `&#10;`, since an XML parser (a standalone `.svg`, `DOMParser` with
  `image/svg+xml`) turns a raw line break in an attribute into a space.

## 0.2.0

**Where a value axis starts.** A new `ScaleBaseline` enum chooses whether a
value axis includes zero (`ScaleBaseline.zero`) or fits the data, starting at
its lowest value rounded down to a tick (`ScaleBaseline.min`). An explicit
`yMin` / `yMax` still wins. The defaults are unchanged.

- `ColumnChart` (and `ColumnChart.of`): `baseline:`, default `zero`. With
  `min`, columns start at the fitted axis' end nearest zero (the top when every
  value is negative), and that end is pulled a little past the data so the
  column nearest zero keeps a height. Stacked columns fit their stacks' ends.
- `LineChart` / `AreaChart` (and `.of`): `baseline:`, default `min` for a line
  and `zero` for an area. A fitted area fills down to the axis' end nearest
  zero.
- `ScatterChart`: `xBaseline:` and `yBaseline:`, both default `min`.
- When zero isn't a tick, the axis line of columns and areas is drawn where
  they start: at the top for a domain wholly below zero (before, it was always
  at the bottom, away from columns hanging from an explicit negative `yMax`).

## 0.1.0

The first release: charts rendered as SVG markup, grown from the charts of
OmnyRepo Explorer's statistics and reports.

**Charts.** Every chart is an immutable value whose `render()` returns one
`<svg>` string, with no DOM and no `dart:io`, so it renders in a browser, on a
server or in an isolate. The output is byte-identical on the VM and on the web
(checked in Chrome).

- `ColumnChart`: single, grouped or stacked, with negatives below the
  baseline. `Histogram` builds on it.
- `BarChart`: horizontal and labelled directly; ranked (`sorted`), grouped or
  stacked; `mutedLabels` dims a row.
- `LineChart` and `AreaChart`: multi-series; gaps break the line; `smooth:`
  draws a monotone curve; a hover band per x.
- `Sparkline` and `StatTile` (a value, its ▲/▼ change and a trend).
- `ScatterChart`; `PieChart` and `donut:`, with an "Other" slice past
  `maxSlices`.
- `Meter`, `Gauge`, and `Heatmap` (a stepped sequential ramp, with empty cells
  for missing values).

**Hints.** Every mark carries its hint as a native `<title>`, a `data-hint` and
an accessible name: what it is, its series and value, and with `shares:` its
share of the whole. Shares are never shown where a negative value makes the
whole meaningless. A `hint:` callback writes your own. A line chart's band
hint lists every series at that x.

**Themes.** `SvgChartTheme` (`auto`, `light`, `dark`) uses a validated
palette: eight categorical hues stepped for each surface, a sequential ramp and
recessive chrome. An embedded style sheet reads CSS custom properties
(`--svgc-series-1`, `--svgc-text`, …), with the theme's colours as fallbacks.
Dark mode follows `prefers-color-scheme` or `data-theme`. With
`embedStyle: false` only classes are written, styled by `svgChartsCss`.

**Browser** (`package:svg_charts/svg_charts_web.dart`):

- `installSVGChartHints`: one styled tooltip that follows the mouse, shows on a
  tap, hides on scroll, and replaces the native one;
- `insertSVGChart`: puts a chart in an element, with `onMark` for clicks.

**Building blocks:** `niceTicks`, `LinearScale`, `markHint`, `pointHint`,
`shareOf`, `totalOf`, `formatNumber`, `formatCompact`, `formatRate`,
`histogramBins`, `SvgWriter`, `escapeXml`, `svgNum`.
