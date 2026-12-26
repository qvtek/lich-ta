import 'package:material_ui/material_ui.dart';

import 'calendar/calendar_screen.dart';
import 'data/planner_repository.dart';
import 'fortune/fortune_screen.dart';
import 'l10n/app_localizations.dart';
import 'look/look.dart';
import 'look/look_widgets.dart';
import 'planner/tasks_screen.dart';
import 'reminders/reminder_scope.dart';
import 'transfer/file_gateway.dart';

/// Khung chính với ba thẻ: lịch, công việc và xem ngày.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.repository,
    required this.now,
    this.files = const DeviceFiles(),
  });

  final PlannerRepository repository;
  final FileGateway files;
  final DateTime Function() now;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  late final _openDay = ReminderScope.of(context).openDay;

  // Bấm thông báo lúc đang ở thẻ Công việc thì chuyển về lịch.
  void _showCalendar() {
    if (_openDay.value != null) setState(() => _tab = 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _openDay
      ..removeListener(_showCalendar)
      ..addListener(_showCalendar);
  }

  @override
  void dispose() {
    _openDay.removeListener(_showCalendar);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final glass = LookStyle.of(context).isGlass;
    final edge = MediaQuery.viewPaddingOf(context).bottom;
    void select(int tab) => setState(() => _tab = tab);
    return LookBackdrop(
      child: Scaffold(
        // Kiểu kính: nội dung cuộn luồn dưới thanh nổi.
        extendBody: glass,
        body: Builder(
          builder: (context) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              // Trả lại phần mép dưới để nút thêm đứng ngang với thanh nổi.
              data: glass
                  ? media.copyWith(
                      viewPadding: media.viewPadding.copyWith(bottom: edge),
                    )
                  : media,
              child: IndexedStack(
                index: _tab,
                children: [
                  CalendarScreen(
                    repository: widget.repository,
                    now: widget.now,
                    openDay: _openDay,
                    files: widget.files,
                  ),
                  TasksScreen(repository: widget.repository, now: widget.now),
                  FortuneScreen(
                    repository: widget.repository,
                    now: widget.now,
                    files: widget.files,
                  ),
                ],
              ),
            );
          },
        ),
        bottomNavigationBar: glass
            ? _GlassDock(tab: _tab, onSelect: select)
            : NavigationBar(
                height: 64,
                selectedIndex: _tab,
                onDestinationSelected: select,
                destinations: [
                  NavigationDestination(
                    icon: const Icon(Icons.calendar_month_outlined),
                    selectedIcon: const Icon(Icons.calendar_month),
                    label: l10n.tabCalendar,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.check_circle_outline),
                    selectedIcon: const Icon(Icons.check_circle),
                    label: l10n.tabTasks,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.star_outline),
                    selectedIcon: const Icon(Icons.star),
                    label: l10n.tabFortune,
                  ),
                ],
              ),
      ),
    );
  }
}

/// Thanh chuyển thẻ nổi của kiểu kính, chừa góc phải cho nút thêm.
class _GlassDock extends StatelessWidget {
  const _GlassDock({required this.tab, required this.onSelect});

  final int tab;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    Widget item(int index, IconData icon, String label) {
      final selected = index == tab;
      final color = selected ? style.onTab : style.muted;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: Material(
            color: selected ? style.tab : Colors.transparent,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onSelect(index),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 22, color: color),
                      Text(
                        label,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        88,
        16 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: SizedBox(
            height: 60,
            child: LookPanel(
              radius: 30,
              blur: true,
              color: style.nav,
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Row(
                  children: [
                    item(0, Icons.calendar_month, l10n.tabCalendar),
                    item(1, Icons.check_circle_outline, l10n.tabTasks),
                    item(2, Icons.star_outline, l10n.tabFortune),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
