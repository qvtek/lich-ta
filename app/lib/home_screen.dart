import 'package:material_ui/material_ui.dart';

import 'calendar/calendar_screen.dart';
import 'data/planner_repository.dart';
import 'l10n/app_localizations.dart';
import 'planner/tasks_screen.dart';
import 'reminders/reminder_scope.dart';
import 'transfer/file_gateway.dart';

/// Khung chính với hai thẻ: lịch và công việc.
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
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          CalendarScreen(
            repository: widget.repository,
            now: widget.now,
            openDay: _openDay,
            files: widget.files,
          ),
          TasksScreen(repository: widget.repository, now: widget.now),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        height: 64,
        selectedIndex: _tab,
        onDestinationSelected: (tab) => setState(() => _tab = tab),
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
        ],
      ),
    );
  }
}
