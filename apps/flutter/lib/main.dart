// The gui-bench dashboard in Flutter: the `app` scenario (sidebar, top bar, overview with metric
// cards, chart, filters and orders, the messages feed, an empty page) and the `list` scenario (the
// orders in a virtual list). Geometry, colors and data come from `spec.dart`, which follows
// `apps/shared/dashboard.rs`.
//
// The app is written the way Flutter's documentation teaches: Material widgets (`TextField`,
// `Checkbox`, `Switch`, `MenuAnchor`, `ListView.builder`), state lifted into the widget that owns
// it with `setState`, hover as local state of the hovered widget, and keyed rows. No
// `RepaintBoundary`, no caching beyond what the widgets do themselves.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'spec.dart';

void main(List<String> args) {
  final Scenario scenario;
  try {
    scenario = parseScenario(args);
  } on FormatException catch (error) {
    stderr.writeln('flutter-bench: ${error.message}');
    stderr.writeln('usage: flutter-bench $usage');
    exit(2);
  }
  runApp(BenchApp(scenario: scenario));
}

const TextStyle _base = TextStyle(fontSize: fontSize, color: text, height: 1.0);
const FontWeight semibold = FontWeight.w600;

/// The root: a Material app with the spec's colors and no debug banner.
class BenchApp extends StatelessWidget {
  const BenchApp({super.key, required this.scenario});

  final Scenario scenario;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: scenario is ListScenario ? 'gui-bench list' : 'gui-bench app',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: primary, primary: primary, surface: cardBg),
        scaffoldBackgroundColor: pageBg,
        textTheme: const TextTheme(bodyMedium: _base),
      ),
      home: switch (scenario) {
        AppScenario(:final count) => Dashboard(count: count),
        ListScenario(:final count) => OrderList(count: count),
      },
    );
  }
}

// ---- Shared pieces -----------------------------------------------------------------------------

/// A white card with the spec's radius and shadow.
BoxDecoration cardDecoration() => BoxDecoration(
      color: cardBg,
      borderRadius: BorderRadius.circular(cardRadius),
      boxShadow: const [shadowCard],
    );

/// A circle with two initials.
class Initials extends StatelessWidget {
  const Initials(this.initials,
      {super.key, required this.color, required this.size, this.font = 11});

  final String initials;
  final Color color;
  final double size;
  final double font;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(initials,
          style: TextStyle(fontSize: font, fontWeight: semibold, color: Colors.white, height: 1)),
    );
  }
}

/// A rounded pill with a label.
class Pill extends StatelessWidget {
  const Pill(this.label,
      {super.key,
      required this.background,
      required this.color,
      required this.height,
      required this.padding});

  final String label;
  final Color background;
  final Color color;
  final double height;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: padding),
      alignment: Alignment.center,
      decoration:
          BoxDecoration(color: background, borderRadius: BorderRadius.circular(height / 2)),
      child: Text(label,
          style: TextStyle(fontSize: 12, fontWeight: semibold, color: color, height: 1)),
    );
  }
}

/// The spec's switch: Flutter's Material switch, drawn at 40x22 with the spec's colors.
class SpecSwitch extends StatelessWidget {
  const SpecSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: switchWidth,
      height: switchHeight,
      child: FittedBox(
        fit: BoxFit.fill,
        child: Switch(
          value: value,
          onChanged: onChanged,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          activeTrackColor: primary,
          inactiveTrackColor: switchOff,
          thumbColor: const WidgetStatePropertyAll(Colors.white),
          trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
    );
  }
}

/// A button: primary (filled) or secondary (outlined), 36 px tall.
class SpecButton extends StatelessWidget {
  const SpecButton(this.label,
      {super.key, required this.width, required this.filled, required this.onPressed});

  final String label;
  final double width;
  final bool filled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
    const label14 = TextStyle(fontSize: fontSize, fontWeight: semibold, height: 1);
    final style = ButtonStyle(
      fixedSize: WidgetStatePropertyAll(Size(width, controlHeight)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      shape: WidgetStatePropertyAll(shape),
      textStyle: const WidgetStatePropertyAll(label14),
      elevation: const WidgetStatePropertyAll(0),
    );
    if (!filled) {
      return OutlinedButton(
        onPressed: onPressed,
        style: style.copyWith(
          backgroundColor: const WidgetStatePropertyAll(secondaryBg),
          foregroundColor: const WidgetStatePropertyAll(text),
          side: const WidgetStatePropertyAll(BorderSide(color: secondaryBorder)),
        ),
        child: Text(label),
      );
    }
    return DecoratedBox(
      decoration:
          BoxDecoration(borderRadius: BorderRadius.circular(8), boxShadow: const [shadowSmall]),
      child: FilledButton(
        onPressed: onPressed,
        style: style.copyWith(
          backgroundColor: const WidgetStatePropertyAll(primary),
          foregroundColor: const WidgetStatePropertyAll(primaryText),
        ),
        child: Text(label),
      ),
    );
  }
}

// ---- The app scenario --------------------------------------------------------------------------

/// The filter state that the filter card resets.
class Filters {
  const Filters({
    this.query = '',
    this.shown = const [true, true, true, true],
    this.compare = false,
    this.series = 0,
  });

  final String query;

  /// `shown[k]` for `Status.values[k]`.
  final List<bool> shown;
  final bool compare;
  final int series;

  Filters copyWith({String? query, List<bool>? shown, bool? compare, int? series}) => Filters(
        query: query ?? this.query,
        shown: shown ?? this.shown,
        compare: compare ?? this.compare,
        series: series ?? this.series,
      );
}

/// The dashboard. It owns the active page, the filters, the sorting and the live tick, and hands
/// each part what it reads and the callbacks that change it.
class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.count});

  final int count;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  late final List<Order> orders = List.generate(widget.count, Order.new);
  late final List<Message> messages = List.generate(widget.count, Message.new);
  final TextEditingController search = TextEditingController();

  int active = 0;
  Filters filters = const Filters();
  bool sorted = false;
  bool live = false;

  /// The live tick. Only the metric cards listen to it, so a tick rebuilds them alone, as
  /// Flutter's guidance on keeping `setState` low in the tree asks.
  final ValueNotifier<int> tick = ValueNotifier(0);
  Timer? timer;

  @override
  void dispose() {
    timer?.cancel();
    tick.dispose();
    search.dispose();
    super.dispose();
  }

  void setLive(bool on) {
    timer?.cancel();
    timer = null;
    tick.value = 0;
    if (on) {
      timer = Timer.periodic(liveInterval, (_) => tick.value++);
    }
    setState(() => live = on);
  }

  void reset() {
    search.clear();
    setState(() => filters = const Filters());
  }

  @override
  Widget build(BuildContext context) {
    final page = pageOf(active);
    return Scaffold(
      backgroundColor: pageBg,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Sidebar(active: active, onSelect: (item) => setState(() => active = item)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Topbar(
                  title: navItems[active],
                  search: search,
                  onQuery: (query) => setState(() => filters = filters.copyWith(query: query)),
                  live: live,
                  onLive: setLive,
                ),
                Expanded(
                  child: switch (page) {
                    ContentPage.overview => Overview(
                        orders: orders,
                        filters: filters,
                        sorted: sorted,
                        tick: tick,
                        onFilters: (next) => setState(() => filters = next),
                        onReset: reset,
                        onSort: () => setState(() => sorted = !sorted),
                      ),
                    ContentPage.messages => Messages(messages: messages),
                    ContentPage.empty => const EmptyPage(),
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---- Sidebar -----------------------------------------------------------------------------------

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, required this.active, required this.onSelect});

  final int active;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: sidebarWidth,
      color: sidebarBg,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            left: 20,
            top: 18,
            child: Container(
              width: logoSize,
              height: logoSize,
              decoration:
                  BoxDecoration(color: logo, borderRadius: BorderRadius.circular(logoRadius)),
            ),
          ),
          const Positioned(
            left: 60,
            top: 22,
            height: 20,
            child: Center(
              child: Text(appName,
                  style: TextStyle(
                      fontSize: titleFont,
                      fontWeight: semibold,
                      color: Colors.white,
                      height: 1)),
            ),
          ),
          for (var i = 0; i < navItems.length; i++)
            Positioned(
              left: navX,
              top: navTop + i * navStride,
              width: navWidth,
              height: navHeight,
              child: NavItem(
                key: ValueKey(i),
                label: navItems[i],
                active: i == active,
                badge: i == badgeItem ? badgeCount : null,
                onTap: () => onSelect(i),
              ),
            ),
          const Positioned(
            left: 0,
            top: userRuleY,
            width: sidebarWidth,
            height: 1,
            child: ColoredBox(color: sidebarRule),
          ),
          const Positioned(
            left: 20,
            top: 740,
            child: Initials(userInitials, color: userColor, size: userAvatar, font: 13),
          ),
          const Positioned(
            left: 64,
            top: 740,
            height: userAvatar,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Text(userName, style: TextStyle(fontSize: 14, color: Colors.white, height: 1)),
                Text(userRole, style: TextStyle(fontSize: 12, color: sidebarMuted, height: 1)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A nav item; the pointer over an inactive one gives it the hover color at once.
class NavItem extends StatefulWidget {
  const NavItem(
      {super.key, required this.label, required this.active, this.badge, required this.onTap});

  final String label;
  final bool active;
  final int? badge;
  final VoidCallback onTap;

  @override
  State<NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<NavItem> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final background = widget.active
        ? navActive
        : hovered
            ? navHover
            : sidebarBg;
    final badge = widget.badge;
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          decoration:
              BoxDecoration(color: background, borderRadius: BorderRadius.circular(navRadius)),
          padding: const EdgeInsets.only(left: 16, right: 12),
          child: Row(
            children: [
              Container(
                width: navIcon,
                height: navIcon,
                decoration: BoxDecoration(
                  color: widget.active ? navIconActive : navIconColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(widget.label,
                    style: TextStyle(
                        fontSize: fontSize,
                        color: widget.active ? Colors.white : sidebarText,
                        fontWeight: widget.active ? semibold : FontWeight.normal,
                        height: 1)),
              ),
              if (badge != null)
                Pill('$badge', background: badgeBg, color: Colors.white, height: 20, padding: 7),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Top bar -----------------------------------------------------------------------------------

class Topbar extends StatelessWidget {
  const Topbar({
    super.key,
    required this.title,
    required this.search,
    required this.onQuery,
    required this.live,
    required this.onLive,
  });

  final String title;
  final TextEditingController search;
  final ValueChanged<String> onQuery;
  final bool live;
  final ValueChanged<bool> onLive;

  static const double _left = sidebarWidth;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: inputBorder),
    );
    return Container(
      height: topbarHeight,
      decoration: const BoxDecoration(
        color: topbarBg,
        border: Border(bottom: BorderSide(color: rule)),
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            left: topbarTitleX - _left,
            top: 0,
            bottom: 0,
            child: Center(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: titleFont + 4, fontWeight: semibold, color: text, height: 1)),
            ),
          ),
          Positioned(
            left: searchX - _left,
            top: 14,
            width: searchWidth,
            height: controlHeight,
            child: TextField(
              controller: search,
              onChanged: onQuery,
              expands: true,
              maxLines: null,
              style: _base,
              textAlignVertical: TextAlignVertical.center,
              decoration: InputDecoration(
                hintText: searchPlaceholder,
                hintStyle: const TextStyle(fontSize: fontSize, color: muted, height: 1),
                filled: true,
                fillColor: inputBg,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                border: border,
                enabledBorder: border,
              ),
            ),
          ),
          Positioned(
            left: liveX - _left,
            top: liveY,
            child: Semantics(label: liveLabel, child: SpecSwitch(value: live, onChanged: onLive)),
          ),
          if (live)
            Positioned(
              left: spinnerX - _left,
              top: (topbarHeight - spinnerSize) / 2,
              child: const Spinner(),
            ),
          const Positioned(left: exportX - _left, top: 14, child: ExportMenu()),
          const Positioned(
            left: topbarAvatarX - _left,
            top: 14,
            child: Initials(userInitials, color: userColor, size: 36, font: 13),
          ),
        ],
      ),
    );
  }
}

/// The live spinner: a rounded square that turns once a second.
class Spinner extends StatefulWidget {
  const Spinner({super.key});

  @override
  State<Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<Spinner> with SingleTickerProviderStateMixin {
  late final AnimationController turns =
      AnimationController(vsync: this, duration: spinnerPeriod)..repeat();

  @override
  void dispose() {
    turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: turns,
      child: Container(
        width: spinnerSize,
        height: spinnerSize,
        decoration:
            BoxDecoration(color: primary, borderRadius: BorderRadius.circular(spinnerRadius)),
      ),
    );
  }
}

/// The export button and the menu it opens under itself.
class ExportMenu extends StatelessWidget {
  const ExportMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final itemStyle = ButtonStyle(
      fixedSize: const WidgetStatePropertyAll(
          Size(menuWidth - 2 * menuPadding - 2, menuItemHeight)),
      minimumSize: const WidgetStatePropertyAll(Size(0, menuItemHeight)),
      padding: const WidgetStatePropertyAll(EdgeInsets.only(left: 12)),
      shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
      backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.hovered) ? menuHover : cardBg),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      foregroundColor: const WidgetStatePropertyAll(text),
      textStyle: const WidgetStatePropertyAll(_base),
    );
    return MenuAnchor(
      alignmentOffset: const Offset(0, menuY - 50),
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(cardBg),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(menuPadding)),
        fixedSize: const WidgetStatePropertyAll(
            Size(menuWidth, 2 * menuPadding + 2 + 3 * menuItemHeight)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: rule),
        )),
        shadowColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      menuChildren: [
        for (final label in menuItems)
          MenuItemButton(style: itemStyle, onPressed: () {}, child: Text(label)),
      ],
      builder: (context, controller, _) => SpecButton(
        exportLabel,
        width: exportWidth,
        filled: true,
        onPressed: () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

// ---- Overview ----------------------------------------------------------------------------------

class Overview extends StatelessWidget {
  const Overview({
    super.key,
    required this.orders,
    required this.filters,
    required this.sorted,
    required this.tick,
    required this.onFilters,
    required this.onReset,
    required this.onSort,
  });

  final List<Order> orders;
  final Filters filters;
  final bool sorted;
  final ValueListenable<int> tick;
  final ValueChanged<Filters> onFilters;
  final VoidCallback onReset;
  final VoidCallback onSort;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(contentPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: kpiHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var k = 0; k < kpiCount; k++) ...[
                  if (k > 0) const SizedBox(width: gap),
                  Expanded(
                    child: ValueListenableBuilder<int>(
                      valueListenable: tick,
                      builder: (context, tick, _) => KpiCard(k: k, value: kpiValue(k, tick)),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: gap),
          SizedBox(
            height: row2Height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ChartCard(
                    series: filters.series,
                    compare: filters.compare,
                    onSeries: (series) => onFilters(filters.copyWith(series: series)),
                  ),
                ),
                const SizedBox(width: gap),
                SizedBox(
                  width: filtersWidth,
                  child: FilterCard(filters: filters, onFilters: onFilters, onReset: onReset),
                ),
              ],
            ),
          ),
          const SizedBox(height: gap),
          OrdersCard(orders: orders, filters: filters, sorted: sorted, onSort: onSort),
        ],
      ),
    );
  }
}

class KpiCard extends StatelessWidget {
  const KpiCard({super.key, required this.k, required this.value});

  final int k;
  final String value;

  @override
  Widget build(BuildContext context) {
    final kpi = kpis[k];
    return Container(
      decoration: cardDecoration(),
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          children: [
            Positioned(
              left: cardPadding,
              top: 18,
              child: Text(kpi.label,
                  style: const TextStyle(fontSize: 13, color: muted, height: 1)),
            ),
            Positioned(
              left: cardPadding,
              top: 40,
              child: Text(value,
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w700, color: text, height: 1)),
            ),
            Positioned(
              left: cardPadding,
              top: 78,
              child: Pill(kpi.delta,
                  background: kpi.up ? upBg : downBg,
                  color: kpi.up ? upText : downText,
                  height: 22,
                  padding: 8),
            ),
            for (var j = 0; j < sparkBars; j++)
              Positioned(
                left: constraints.maxWidth -
                    cardPadding -
                    (sparkBars - 1 - j) * sparkStep -
                    sparkBarWidth,
                top: 92 - kpi.spark[j],
                width: sparkBarWidth,
                height: kpi.spark[j],
                child: DecoratedBox(
                  decoration:
                      BoxDecoration(color: spark, borderRadius: BorderRadius.circular(2)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ChartCard extends StatelessWidget {
  const ChartCard(
      {super.key, required this.series, required this.compare, required this.onSeries});

  final int series;
  final bool compare;
  final ValueChanged<int> onSeries;

  static Widget _bar(double left, double width, double height, Color color) => Positioned(
        left: left,
        top: plotBottom - height,
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: cardDecoration(),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          const Positioned(
            left: cardPadding,
            top: cardPadding,
            child: Text(chartTitle,
                style: TextStyle(
                    fontSize: titleFont, fontWeight: semibold, color: text, height: 1)),
          ),
          Positioned(
            right: cardPadding,
            top: 16,
            child: SegmentedTrack(selected: series, onSelect: onSeries),
          ),
          for (final y in gridLines)
            Positioned(
              left: plotX,
              top: y,
              width: chartSlot * chartBars,
              height: 1,
              child: const ColoredBox(color: grid),
            ),
          for (var i = 0; i < chartBars; i++)
            if (compare) ...[
              _bar(plotX + i * chartSlot + 3, 8, previousHeight(series, i), barPrevious),
              _bar(plotX + i * chartSlot + 13, 8, barHeight(series, i), bar),
            ] else
              _bar(plotX + i * chartSlot + 4, 17, barHeight(series, i), bar),
        ],
      ),
    );
  }
}

/// The segmented control of the chart: three segments in a gray track.
class SegmentedTrack extends StatelessWidget {
  const SegmentedTrack({super.key, required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: segmentTrack, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var s = 0; s < segments.length; s++)
            GestureDetector(
              onTap: () => onSelect(s),
              child: Container(
                width: segmentWidth,
                height: segmentHeight,
                alignment: Alignment.center,
                decoration: s == selected
                    ? BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: const [shadowSmall],
                      )
                    : null,
                child: Text(segments[s],
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: semibold,
                        color: s == selected ? text : muted,
                        height: 1)),
              ),
            ),
        ],
      ),
    );
  }
}

class FilterCard extends StatelessWidget {
  const FilterCard(
      {super.key, required this.filters, required this.onFilters, required this.onReset});

  final Filters filters;
  final ValueChanged<Filters> onFilters;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: cardDecoration(),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          const Positioned(
            left: cardPadding,
            top: cardPadding,
            child: Text(filtersTitle,
                style: TextStyle(
                    fontSize: titleFont, fontWeight: semibold, color: text, height: 1)),
          ),
          for (var k = 0; k < Status.values.length; k++)
            Positioned(
              left: checkX - 7,
              top: checkTop + k * checkStride,
              height: checkStride,
              child: Row(
                children: [
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: Checkbox(
                      value: filters.shown[k],
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      activeColor: primary,
                      onChanged: (value) {
                        final shown = [...filters.shown];
                        shown[k] = value ?? false;
                        onFilters(filters.copyWith(shown: shown));
                      },
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text(Status.values[k].label, style: _base),
                ],
              ),
            ),
          const Positioned(
            left: cardPadding,
            top: compareY,
            height: 28,
            child: Center(child: Text(compareLabel, style: _base)),
          ),
          Positioned(
            left: switchX,
            top: switchY,
            child: SpecSwitch(
              value: filters.compare,
              onChanged: (compare) => onFilters(filters.copyWith(compare: compare)),
            ),
          ),
          Positioned(
            left: resetX,
            top: buttonsY,
            child:
                SpecButton(resetLabel, width: buttonWidth, filled: false, onPressed: onReset),
          ),
          Positioned(
            left: applyX,
            top: buttonsY,
            child: SpecButton(applyLabel, width: buttonWidth, filled: true, onPressed: () {}),
          ),
        ],
      ),
    );
  }
}

/// The orders card: the header and one real row per order that passes the filters.
class OrdersCard extends StatelessWidget {
  const OrdersCard({
    super.key,
    required this.orders,
    required this.filters,
    required this.sorted,
    required this.onSort,
  });

  final List<Order> orders;
  final Filters filters;
  final bool sorted;
  final VoidCallback onSort;

  @override
  Widget build(BuildContext context) {
    final query = filters.query.toLowerCase();
    final shown = [
      for (final order in orders)
        if (filters.shown[order.status.index] &&
            (query.isEmpty || order.customerLower.contains(query)))
          order,
    ];
    if (sorted) shown.sort(byAmount);
    return Container(
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OrdersHeader(sorted: sorted, onSort: onSort, rounded: true),
          for (final order in shown) OrderRow(key: ValueKey(order.number), order: order),
        ],
      ),
    );
  }
}

/// The column titles; the amount title sorts. In the list it spans the window with no radius,
/// its amount column ending 24 px from the right edge.
class OrdersHeader extends StatelessWidget {
  const OrdersHeader(
      {super.key, required this.sorted, required this.onSort, required this.rounded});

  final bool sorted;
  final VoidCallback onSort;
  final bool rounded;

  static const _title = TextStyle(fontSize: 12, fontWeight: semibold, color: muted, height: 1);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: tableHeaderHeight,
      decoration: BoxDecoration(
        color: tableHeaderBg,
        borderRadius:
            rounded ? const BorderRadius.vertical(top: Radius.circular(cardRadius)) : null,
        border: const Border(bottom: BorderSide(color: rule)),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final amountEnd = rounded ? colAmountEnd : constraints.maxWidth - 24;
        return Stack(
          children: [
            for (final (x, title) in [
              (colOrder, columns[0]),
              (colCustomer, columns[1]),
              (colStatus, columns[2]),
              (colProgress, columns[3]),
            ])
              Positioned(
                  left: x, top: 0, bottom: 0, child: Center(child: Text(title, style: _title))),
            Positioned(
              left: amountEnd - sortWidth,
              width: sortWidth,
              top: 0,
              bottom: 0,
              child: GestureDetector(
                onTap: onSort,
                behavior: HitTestBehavior.opaque,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(columns[sortColumn],
                      style: _title.copyWith(color: sorted ? primary : muted)),
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}

/// One order row; the pointer over it gives it the hover color at once.
class OrderRow extends StatefulWidget {
  const OrderRow({super.key, required this.order, this.amountEnd = colAmountEnd});

  final Order order;
  final double amountEnd;

  @override
  State<OrderRow> createState() => _OrderRowState();
}

class _OrderRowState extends State<OrderRow> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: Container(
        height: orderRowHeight,
        decoration: BoxDecoration(
          color: hovered ? rowHover : cardBg,
          border: const Border(bottom: BorderSide(color: rowRule)),
        ),
        child: Stack(
          children: [
            Positioned(
              left: colOrder,
              top: 0,
              bottom: 0,
              child: Center(
                child: Text(order.numberText,
                    style: const TextStyle(fontSize: fontSize, color: muted, height: 1)),
              ),
            ),
            Positioned(
              left: colCustomer,
              top: 0,
              bottom: 0,
              child: Row(
                children: [
                  Initials(order.initials, color: order.avatar, size: avatar),
                  const SizedBox(width: 12),
                  Text(order.customer, style: _base),
                ],
              ),
            ),
            Positioned(
              left: colStatus,
              top: 0,
              bottom: 0,
              child: Center(
                child: Pill(order.status.label,
                    background: order.status.background,
                    color: order.status.color,
                    height: 22,
                    padding: 10),
              ),
            ),
            Positioned(
              left: colProgress,
              top: (orderRowHeight - progressHeight) / 2,
              width: progressWidth,
              height: progressHeight,
              child: Container(
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(3)),
                child: FractionallySizedBox(
                  widthFactor: order.progress / 100,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration:
                        BoxDecoration(color: primary, borderRadius: BorderRadius.circular(3)),
                  ),
                ),
              ),
            ),
            Positioned(
              left: widget.amountEnd - sortWidth,
              width: sortWidth,
              top: 0,
              bottom: 0,
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(order.amount,
                    style: const TextStyle(
                        fontSize: fontSize, fontWeight: semibold, color: text, height: 1)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- Messages and the empty page ---------------------------------------------------------------

class Messages extends StatelessWidget {
  const Messages({super.key, required this.messages});

  final List<Message> messages;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(contentPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < messages.length; i++) ...[
            if (i > 0) const SizedBox(height: messageGap),
            MessageCard(message: messages[i]),
          ],
        ],
      ),
    );
  }
}

class MessageCard extends StatelessWidget {
  const MessageCard({super.key, required this.message});

  final Message message;

  static const _line = messageLine / fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: cardDecoration(),
      padding:
          const EdgeInsets.symmetric(vertical: messagePaddingV, horizontal: messagePaddingH),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Initials(message.initials, color: message.avatar, size: messageAvatar, font: 13),
          const SizedBox(width: messageTextX - messagePaddingH - messageAvatar),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: message.author,
                        style: const TextStyle(fontWeight: semibold, color: text)),
                    const TextSpan(text: '  '),
                    TextSpan(
                        text: message.time, style: const TextStyle(fontSize: 13, color: muted)),
                  ]),
                  style: const TextStyle(fontSize: fontSize, height: _line),
                ),
                Text(message.body,
                    style: const TextStyle(fontSize: fontSize, color: text, height: _line)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyPage extends StatelessWidget {
  const EmptyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: emptyTop),
      child: Align(
        alignment: Alignment.topCenter,
        child: Text(emptyLabel, style: TextStyle(fontSize: fontSize, color: muted, height: 1)),
      ),
    );
  }
}

// ---- The list scenario -------------------------------------------------------------------------

/// The orders in Flutter's virtual list under the full-width header.
class OrderList extends StatefulWidget {
  const OrderList({super.key, required this.count});

  final int count;

  @override
  State<OrderList> createState() => _OrderListState();
}

class _OrderListState extends State<OrderList> {
  bool sorted = false;
  late List<int> rows = listOrder(widget.count, false);

  void sort() {
    setState(() {
      sorted = !sorted;
      rows = listOrder(widget.count, sorted);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cardBg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OrdersHeader(sorted: sorted, onSort: sort, rounded: false),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => ListView.builder(
                itemCount: rows.length,
                itemExtent: orderRowHeight,
                itemBuilder: (context, r) {
                  final order = Order(rows[r]);
                  return OrderRow(
                    key: ValueKey(order.number),
                    order: order,
                    amountEnd: constraints.maxWidth - 24,
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
