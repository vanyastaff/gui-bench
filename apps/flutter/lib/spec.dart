// The dashboard spec of gui-bench (`apps/shared/dashboard.rs`) in Dart: geometry, colors, texts
// and the data generators. Every number here is the spec's; the widgets live in `main.dart`.

import 'package:flutter/painting.dart';

// ---- Command line ------------------------------------------------------------------------------

/// The row count without `--rows`.
const int defaultRows = 100;

/// The usage line of every app.
const String usage = '[--scenario app|list] [--rows N]';

/// A scenario and its size.
sealed class Scenario {
  const Scenario(this.count);

  /// The number of orders (and of messages, for the app).
  final int count;
}

/// The workbench app with `count` orders and `count` messages, all of them real elements.
final class AppScenario extends Scenario {
  const AppScenario(super.count);
}

/// The order rows in the framework's virtual list.
final class ListScenario extends Scenario {
  const ListScenario(super.count);
}

/// Reads the scenario from the arguments after the program name, as `apps/shared/cli.rs` does.
Scenario parseScenario(List<String> args) {
  var scenario = 'app';
  var count = defaultRows;
  final it = args.iterator;
  while (it.moveNext()) {
    final argument = it.current;
    final split = argument.indexOf('=');
    final option = split < 0 ? argument : argument.substring(0, split);
    String value(String name) {
      if (split >= 0) return argument.substring(split + 1);
      if (!it.moveNext()) throw FormatException('$name needs a value');
      return it.current;
    }

    switch (option) {
      case '--scenario':
        scenario = value('--scenario');
      case '--rows':
        final text = value('--rows');
        final parsed = int.tryParse(text);
        if (parsed == null || parsed < 0) {
          throw FormatException('--rows takes a whole number, got `$text`');
        }
        count = parsed;
      default:
        throw FormatException('unknown argument `$argument`');
    }
  }
  return switch (scenario) {
    'app' => AppScenario(count),
    'list' => ListScenario(count),
    _ => throw FormatException('unknown scenario `$scenario`'),
  };
}

// ---- Geometry ----------------------------------------------------------------------------------

const double sidebarWidth = 240;
const double topbarHeight = 64;
const double contentPadding = 24;
const double gap = 16;
const double cardRadius = 12;
const double cardPadding = 20;

const double logoSize = 28;
const double logoRadius = 8;
const double navX = 12;
const double navWidth = 216;
const double navTop = 80;
const double navHeight = 40;
const double navStride = 44;
const double navRadius = 8;
const double navIcon = 16;
const int badgeItem = 6;
const int badgeCount = 3;
const double userRuleY = 720;
const double userAvatar = 32;

const double topbarTitleX = 264;
const double searchX = 676;
const double searchWidth = 280;
const double controlHeight = 36;
const double exportX = 1100;
const double exportWidth = 96;
const double topbarAvatarX = 1220;

const int kpiCount = 4;
const double kpiHeight = 112;
const int sparkBars = 12;
const double sparkBarWidth = 6;
const double sparkStep = 9;

const double row2Height = 320;
const double filtersWidth = 336;

const double segmentWidth = 64;
const double segmentHeight = 28;
const double plotX = 20; // 284 in the window, from the chart card's left edge
const double plotTop = 72; // 288 in the window, from the chart card's top edge
const double plotBottom = 300; // 516 in the window
const int chartBars = 24;
const double chartSlot = 25;
const List<double> gridLines = [84, 138, 192, 246]; // 300, 354, 408, 462 in the window

const double checkTop = 56; // 272 in the window, from the filter card's top edge
const double checkStride = 32;
const double checkX = 20; // 940 in the window
const double checkSize = 18;
const double compareY = 196; // 412 in the window
const double switchX = 276; // 1196 in the window
const double switchY = 199; // 415 in the window
const double switchWidth = 40;
const double switchHeight = 22;
const double buttonsY = 264; // 480 in the window
const double buttonWidth = 100;
const double resetX = 104; // 1024 in the window
const double applyX = 216; // 1136 in the window

const double tableHeaderHeight = 44;
const double orderRowHeight = 52;
const double colOrder = 24;
const double colCustomer = 140;
const double colStatus = 440;
const double colProgress = 600;
const double colAmountEnd = 968;
const double progressWidth = 120;
const double progressHeight = 6;
const double avatar = 28;
const List<String> columns = ['ORDER', 'CUSTOMER', 'STATUS', 'PROGRESS', 'AMOUNT'];
const int sortColumn = 4;
const double sortX = 848;
const double sortWidth = 120;

const double liveX = 976;
const double liveY = 21;
const Duration liveInterval = Duration(milliseconds: 100);
const double spinnerX = 1040;
const double spinnerSize = 24;
const double spinnerRadius = 6;
const Duration spinnerPeriod = Duration(milliseconds: 1000);

const double menuY = 54;
const double menuWidth = 160;
const double menuPadding = 4;
const double menuItemHeight = 36;

const double messageGap = 12;
const double messagePaddingV = 16;
const double messagePaddingH = 20;
const double messageAvatar = 36;
const double messageTextX = 68;
const double messageLine = 20;

const double emptyTop = 72;

const double fontSize = 14;
const double titleFont = 16;

/// The shadow of every card: offset (0, 4), blur 12, `shadow` at 10 % alpha.
const BoxShadow shadowCard = BoxShadow(
  offset: Offset(0, 4),
  blurRadius: 12,
  color: Color(0x1A111827),
);

/// The shadow of the primary buttons and the switch knob: offset (0, 1), blur 3, 25 % alpha.
const BoxShadow shadowSmall = BoxShadow(
  offset: Offset(0, 1),
  blurRadius: 3,
  color: Color(0x40111827),
);

// ---- Colors ------------------------------------------------------------------------------------

Color rgb(int value) => Color(0xff000000 | value);

const pageBg = Color(0xfff3f4f6);
const cardBg = Color(0xffffffff);
const text = Color(0xff111827);
const muted = Color(0xff6b7280);
const rule = Color(0xffe5e7eb);

const sidebarBg = Color(0xff111827);
const sidebarText = Color(0xffd1d5db);
const sidebarMuted = Color(0xff9ca3af);
const sidebarRule = Color(0xff1f2937);
const navActive = Color(0xff1f2937);
const navHover = Color(0xff374151);
const navIconColor = Color(0xff4b5563);
const navIconActive = Color(0xff818cf8);
const logo = Color(0xff6366f1);
const badgeBg = Color(0xffef4444);

const topbarBg = Color(0xffffffff);
const inputBg = Color(0xfff9fafb);
const inputBorder = Color(0xffd1d5db);
const primary = Color(0xff4f46e5);
const primaryText = Color(0xffffffff);
const secondaryBg = Color(0xffffffff);
const secondaryBorder = Color(0xffd1d5db);
const userColor = Color(0xfff59e0b);

const spark = Color(0xffc7d2fe);
const upBg = Color(0xffdcfce7);
const upText = Color(0xff166534);
const downBg = Color(0xfffee2e2);
const downText = Color(0xff991b1b);

const segmentTrack = Color(0xfff3f4f6);
const grid = Color(0xffeef0f3);
const bar = Color(0xff6366f1);
const barPrevious = Color(0xffc7d2fe);
const switchOff = Color(0xffd1d5db);

const tableHeaderBg = Color(0xfff9fafb);
const rowRule = Color(0xfff3f4f6);
const rowHover = Color(0xffeef2ff);
const track = Color(0xffe5e7eb);
const menuHover = Color(0xfff3f4f6);

const List<int> avatarColors = [
  0xf87171, 0xfb923c, 0xfbbf24, 0x34d399, 0x22d3ee, 0x60a5fa, 0xa78bfa, 0xf472b6, //
];

// ---- Texts and data ----------------------------------------------------------------------------

const appName = 'Acme Analytics';
const userName = 'Ada Lovelace';
const userRole = 'Admin';
const userInitials = 'AL';
const searchPlaceholder = 'Search customers';
const exportLabel = 'Export';
const chartTitle = 'Revenue';
const filtersTitle = 'Filters';
const compareLabel = 'Compare to previous period';
const resetLabel = 'Reset';
const applyLabel = 'Apply';
const liveLabel = 'Live updates';
const emptyLabel = 'Nothing here yet';
const List<String> menuItems = ['Export CSV', 'Export PDF', 'Print'];

/// What the content shows; the active nav item picks it.
enum ContentPage { overview, messages, empty }

const int messagesItem = badgeItem;

ContentPage pageOf(int item) => switch (item) {
      0 => ContentPage.overview,
      messagesItem => ContentPage.messages,
      _ => ContentPage.empty,
    };

const List<String> navItems = [
  'Overview', 'Orders', 'Customers', 'Products', 'Analytics', 'Reports', 'Messages', 'Settings', //
  'Help',
];

const List<String> segments = ['Day', 'Week', 'Month'];

/// One metric card.
class Kpi {
  const Kpi(this.label, this.value, this.delta, this.up, this.spark);
  final String label;
  final String value;
  final String delta;
  final bool up;
  final List<double> spark;
}

const List<Kpi> kpis = [
  Kpi('Total revenue', r'$84,254', '+12.4%', true,
      [14, 18, 16, 22, 20, 26, 24, 30, 28, 34, 38, 44]),
  Kpi('Active users', '2,431', '+4.1%', true, [20, 22, 18, 24, 26, 22, 28, 30, 26, 32, 30, 34]),
  Kpi('Conversion', '3.28%', '-0.6%', false, [36, 34, 38, 30, 32, 28, 30, 24, 26, 22, 20, 18]),
  Kpi('Avg. order', r'$94.12', '+1.9%', true, [24, 26, 22, 28, 24, 30, 28, 26, 32, 30, 34, 32]),
];

String _two(int value) => value.toString().padLeft(2, '0');

/// Returns a number with a comma between every three digits.
String thousands(int value) {
  final digits = value.toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

/// Returns the value text of metric card `k` at live tick `tick`.
String kpiValue(int k, int tick) {
  if (tick == 0) return kpis[k].value;
  final step = (tick * 37 + k * 11) % 97;
  return switch (k) {
    0 => '\$${thousands(84000 + step * 13)}',
    1 => thousands(2400 + step),
    2 => '3.${_two(step)}%',
    _ => '\$${90 + step % 9}.${_two(step)}',
  };
}

const List<int> _wave = [0, 22, 48, 70, 88, 96, 90, 74, 52, 30, 12, 4];

/// The height in px of chart bar `i` of series `series`: between 40 and 216.
double barHeight(int series, int i) {
  final base = _wave[(i + series * 3) % _wave.length].toDouble();
  final jitter = ((i * 37 + series * 53) % 41).toDouble();
  return 40 + base + jitter + 20 * series;
}

/// The height in px of chart bar `i` of the previous period of series `series`.
double previousHeight(int series, int i) =>
    (barHeight(series, (i + 5) % chartBars) * 0.8).roundToDouble();

/// The status of an order, in the order of the filter checkboxes.
enum Status {
  paid('Paid', Color(0xffdcfce7), Color(0xff166534)),
  pending('Pending', Color(0xfffef3c7), Color(0xff92400e)),
  shipped('Shipped', Color(0xffdbeafe), Color(0xff1e40af)),
  refunded('Refunded', Color(0xfffee2e2), Color(0xff991b1b));

  const Status(this.label, this.background, this.color);
  final String label;
  final Color background;
  final Color color;
}

const List<String> firstNames = [
  'Olivia', 'Liam', 'Emma', 'Noah', 'Ava', 'Elias', 'Mia', 'Lucas', 'Sofia', 'Mateo', 'Clara', //
  'Jonas', 'Lea', 'Felix', 'Hanna', 'Theo',
];
const List<String> lastNames = [
  'Schmidt', 'Garcia', 'Nguyen', 'Okafor', 'Rossi', 'Kowalski', 'Silva', 'Tanaka', 'Dubois', //
  'Moreau', 'Larsen', 'Novak', 'Petrov',
];

/// One order of the table.
class Order {
  Order(int i)
      : index = i,
        number = 10200 + i,
        customer = '${firstNames[(i * 7) % firstNames.length]} '
            '${lastNames[(i * 5 + i ~/ 3) % lastNames.length]}',
        initials = '${firstNames[(i * 7) % firstNames.length][0]}'
            '${lastNames[(i * 5 + i ~/ 3) % lastNames.length][0]}',
        avatar = rgb(avatarColors[(i * 5) % avatarColors.length]),
        status = const [Status.paid, Status.refunded, Status.shipped, Status.pending][i % 4],
        progress = (i * 37) % 101,
        cents = centsOf(i);

  final int index;
  final int number;
  final String customer;
  final String initials;
  final Color avatar;
  final Status status;
  final int progress;
  final int cents;

  late final String customerLower = customer.toLowerCase();
  late final String amount = '\$${thousands(cents ~/ 100)}.${_two(cents % 100)}';
  late final String numberText = '#$number';
}

/// Returns the amount of order `i` in cents.
int centsOf(int i) => ((i * 7919) % 500000) + 1000;

/// Orders by amount, largest first; orders with the same amount keep their order.
int byAmount(Order a, Order b) {
  final byCents = b.cents.compareTo(a.cents);
  return byCents != 0 ? byCents : a.index.compareTo(b.index);
}

/// Returns the indices of the list's rows: by amount, largest first, when `sorted`.
List<int> listOrder(int count, bool sorted) {
  final indices = List<int>.generate(count, (i) => i);
  if (sorted) {
    indices.sort((a, b) {
      final byCents = centsOf(b).compareTo(centsOf(a));
      return byCents != 0 ? byCents : a.compareTo(b);
    });
  }
  return indices;
}

const List<String> sentences = [
  'The export for last quarter is ready and I attached the summary to the ticket.',
  'Could you take another look at the numbers for the northern region before the call?',
  'We shipped the fix this morning.',
  'Refunds are up a little this week, mostly from one campaign that ran with the wrong price.',
  'Thanks, that works for me.',
  'I moved the review to Thursday so that everyone from the warehouse team can join us.',
  'The new dashboard loads much faster on the old laptops, which the support team noticed at once.',
  'Please confirm the address.',
  'Two orders are still waiting for the customs papers and should go out early next week.',
  'Let me know if anything is missing.',
  'Conversion went down after the redesign of the checkout, so we are testing the old layout again.',
  'Great work on the launch!',
];

/// One message of the feed.
class Message {
  Message(int i)
      : author = '${firstNames[(i * 3 + 1) % firstNames.length]} '
            '${lastNames[(i * 7 + 2) % lastNames.length]}',
        initials = '${firstNames[(i * 3 + 1) % firstNames.length][0]}'
            '${lastNames[(i * 7 + 2) % lastNames.length][0]}',
        avatar = rgb(avatarColors[(i * 3) % avatarColors.length]),
        time = '${_two(8 + (i ~/ 6) % 10)}:${_two((i * 7) % 60)}',
        body = [for (var k = 0; k <= i % 3; k++) sentences[(i * 5 + k * 7) % sentences.length]]
            .join(' ');

  final String author;
  final String initials;
  final Color avatar;
  final String time;
  final String body;
}
