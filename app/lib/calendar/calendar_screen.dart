import 'package:material_ui/material_ui.dart';

import '../data/days.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import '../lunar/can_chi.dart';
import '../lunar/lunar_calendar.dart';
import '../planner/add_menu.dart';
import '../planner/day_agenda.dart';
import '../planner/event_form.dart';
import '../planner/planner_items.dart';
import '../planner/task_form.dart';
import '../reminders/reminder_screen.dart';
import '../settings/app_settings.dart';
import '../settings/settings_screen.dart';
import '../transfer/backup_screen.dart';
import '../transfer/file_gateway.dart';
import 'agenda_list.dart';
import 'date_pager.dart';
import 'almanac_cards.dart';
import 'day_detail.dart';
import 'day_text.dart';
import 'month_grid.dart';
import 'time_grid.dart';

/// Màn hình lịch: tháng, tuần, ngày hoặc danh sách, chung một ngày đang chọn.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    super.key,
    required this.repository,
    this.now = DateTime.now,
    this.openDay,
    this.files = const DeviceFiles(),
  });

  final PlannerRepository repository;
  final FileGateway files;

  /// Ngày được yêu cầu mở từ bên ngoài, như khi bấm vào thông báo.
  final ValueNotifier<DateTime?>? openDay;

  /// Đồng hồ, thay được khi test.
  final DateTime Function() now;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static final _firstDay = DateTime.utc(minSupportedYear);
  static final _lastDay = DateTime.utc(maxSupportedYear, 12, 31);

  late DateTime _today = _readToday();
  late DateTime _selected = _today;
  late final _tabs = TabController(
    length: CalendarView.values.length,
    vsync: this,
    initialIndex: _view.index,
  );
  late CalendarView _view = SettingsScope.read(context).view;
  int _weekStart = DateTime.monday;
  late final _scroll = TimeGridScroll(widget.now());

  DateTime _readToday() {
    final now = widget.now();
    return DateTime.utc(now.year, now.month, now.day);
  }

  /// Đầu tuần chứa ngày đầu tiên của lịch.
  DateTime get _firstWeek =>
      addDays(_firstDay, -((_firstDay.weekday - _weekStart) % 7));

  static int _monthPage(DateTime day) =>
      (day.year - minSupportedYear) * 12 + day.month - 1;

  static DateTime _monthOf(int page) =>
      DateTime.utc(minSupportedYear, 1 + page);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.openDay?.addListener(_openRequestedDay);
    // Mở app bằng cách bấm thông báo thì ngày đã có sẵn từ trước.
    WidgetsBinding.instance.addPostFrameCallback((_) => _openRequestedDay());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _weekStart = SettingsScope.of(context).weekStart;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.openDay?.removeListener(_openRequestedDay);
    _tabs.dispose();
    super.dispose();
  }

  void _openRequestedDay() {
    final day = widget.openDay?.value;
    if (day == null || !mounted) return;
    widget.openDay!.value = null;
    _goTo(day);
  }

  // Mở lại app sang ngày hôm sau thì ô "hôm nay" phải nhảy theo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final today = _readToday();
    if (today == _today) return;
    final followToday = _selected == _today;
    setState(() => _today = today);
    if (followToday) _goTo(today);
  }

  void _goTo(DateTime date) => setState(() {
    if (date.isBefore(_firstDay)) {
      _selected = _firstDay;
    } else {
      _selected = date.isAfter(_lastDay) ? _lastDay : date;
    }
  });

  /// Vuốt sang khoảng [first] đến [last]: chọn hôm nay nếu có, không thì ngày
  /// đầu.
  void _goToRange(DateTime first, DateTime last) =>
      _goTo(_today.isBefore(first) || _today.isAfter(last) ? first : _today);

  void _show(CalendarView view) {
    SettingsScope.read(context).view = view;
    setState(() {
      _view = view;
      _tabs.index = view.index;
    });
  }

  /// Vừa lưu một mục vào ngày [day]. Danh sách đang thấy ngày đó rồi thì đứng
  /// yên, khỏi mất chỗ đang xem.
  void _onSaved(DateTime day) {
    if (_view == CalendarView.list) {
      final offset = day.difference(_selected).inDays;
      if (offset >= 0 && offset < AgendaList.chunk) return;
    }
    _goTo(day);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selected,
      firstDate: _firstDay,
      lastDate: _lastDay,
    );
    if (picked == null || !mounted) return;
    _goTo(DateTime.utc(picked.year, picked.month, picked.day));
  }

  Future<void> _add() async {
    final day = await showAddMenu(
      context,
      repository: widget.repository,
      day: _selected,
      now: widget.now,
    );
    if (day != null && mounted) _onSaved(day);
  }

  late final _gridActions = TimeGridActions(
    onEvent: (occurrence, day) => openOccurrence(
      context,
      occurrence,
      repository: widget.repository,
      day: day,
      now: widget.now,
      onSaved: _onSaved,
    ),
    onTask: (task) async {
      final day = await openTaskForm(
        context,
        repository: widget.repository,
        task: task,
      );
      if (day != null && mounted) _onSaved(day);
    },
    onToggleTask: (task) =>
        widget.repository.setTaskDone(task.id, task.doneAt == null),
    onSlot: (start) async {
      final day = await openEventForm(
        context,
        repository: widget.repository,
        day: dayOf(start),
        now: widget.now,
        start: start,
      );
      if (day != null && mounted) _onSaved(day);
    },
  );

  Widget _timeGrid(List<DateTime> days) => PlannerItemsBuilder(
    repository: widget.repository,
    first: days.first,
    last: days.last,
    builder: (context, items) => TimeGrid(
      days: days,
      items: items,
      today: _today,
      now: widget.now,
      scroll: _scroll,
      actions: _gridActions,
    ),
  );

  Widget _monthPager() => Column(
    children: [
      const SizedBox(height: 6),
      WeekdayHeader(weekStart: _weekStart),
      const SizedBox(height: 4),
      Expanded(
        child: DatePager(
          selected: _selected,
          pageCount: _monthPage(_lastDay) + 1,
          pageOf: _monthPage,
          onPage: (page) =>
              _goToRange(_monthOf(page), addDays(_monthOf(page + 1), -1)),
          builder: (context, page) {
            final month = _monthOf(page);
            final first = firstGridDay(month, _weekStart);
            return PlannerItemsBuilder(
              repository: widget.repository,
              first: first,
              last: addDays(first, 41),
              builder: (context, items) => MonthGrid(
                month: month,
                weekStart: _weekStart,
                today: _today,
                selected: _selected,
                onSelect: _goTo,
                items: items,
              ),
            );
          },
        ),
      ),
    ],
  );

  Widget _month() => LayoutBuilder(
    builder: (context, box) {
      final look = LookStyle.of(context).look;
      final wide = box.maxWidth > box.maxHeight;
      final calendar = switch (look) {
        Look.bloc || Look.clean => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: _monthPager(),
        ),
        Look.moon || Look.glass => Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: LookPanel(
            radius: look == Look.glass ? 28 : 22,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
              child: _monthPager(),
            ),
          ),
        ),
      };
      final agenda = DayAgenda(
        repository: widget.repository,
        day: _selected,
        now: widget.now,
        onSaved: _onSaved,
      );
      final bottom = EdgeInsets.only(bottom: bottomGap(context));
      if (wide) {
        return Row(
          children: [
            Expanded(
              flex: 3,
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.paddingOf(context).bottom,
                ),
                child: calendar,
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              flex: 2,
              child: SingleChildScrollView(
                padding: bottom,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DayDetail(date: _selected),
                    agenda,
                    AlmanacCards(date: _selected),
                  ],
                ),
              ),
            ),
          ],
        );
      }
      final height = switch (look) {
        // Tờ lịch ở trên đã chiếm chỗ nên lưới thấp hơn.
        Look.bloc => (box.maxHeight * 0.5).clamp(280.0, 350.0),
        Look.clean => (box.maxHeight * 0.68).clamp(320.0, 490.0),
        Look.moon || Look.glass => (box.maxHeight * 0.55).clamp(300.0, 390.0),
      };
      return SingleChildScrollView(
        padding: bottom,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (look == Look.bloc) DayHeader(date: _selected),
            SizedBox(height: height, child: calendar),
            if (look == Look.bloc)
              HolidayCards(date: _selected)
            else
              DayDetail(date: _selected),
            agenda,
            AlmanacCards(date: _selected),
          ],
        ),
      );
    },
  );

  Widget _week() => DatePager(
    // Đổi ngày đầu tuần thì số trang lệch đi, phải dựng lại từ đầu.
    key: ValueKey((CalendarView.week, _weekStart)),
    selected: _selected,
    pageCount: _lastDay.difference(_firstWeek).inDays ~/ 7 + 1,
    pageOf: (day) => day.difference(_firstWeek).inDays ~/ 7,
    onPage: (page) {
      final first = addDays(_firstWeek, page * 7);
      _goToRange(first, addDays(first, 6));
    },
    builder: (context, page) {
      final first = addDays(_firstWeek, page * 7);
      final days = [for (var i = 0; i < 7; i++) addDays(first, i)];
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: timeGutter),
            child: Column(
              children: [
                const SizedBox(height: 6),
                WeekdayHeader(weekStart: _weekStart),
                SizedBox(
                  height: 60,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final day in days)
                        Expanded(
                          child:
                              day.isBefore(_firstDay) || day.isAfter(_lastDay)
                              ? const SizedBox.shrink()
                              : DayCell(
                                  key: ValueKey(day),
                                  date: day,
                                  inMonth: true,
                                  isToday: day == _today,
                                  isSelected: day == _selected,
                                  onTap: () {
                                    _goTo(day);
                                    _show(CalendarView.day);
                                  },
                                ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _timeGrid(days)),
        ],
      );
    },
  );

  Widget _day() => DatePager(
    key: const ValueKey(CalendarView.day),
    selected: _selected,
    pageCount: _lastDay.difference(_firstDay).inDays + 1,
    pageOf: (day) => day.difference(_firstDay).inDays,
    onPage: (page) => _goTo(addDays(_firstDay, page)),
    builder: (context, page) {
      final day = addDays(_firstDay, page);
      return LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth > box.maxHeight;
          final detail = DayDetail(date: day, compact: !wide);
          final grid = Expanded(flex: 3, child: _timeGrid([day]));
          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Chữ hệ thống phóng to thì cuộn, không lấn hết lưới giờ.
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.4),
                  child: SingleChildScrollView(child: detail),
                ),
                grid,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 2, child: SingleChildScrollView(child: detail)),
              const VerticalDivider(width: 1),
              grid,
            ],
          );
        },
      );
    },
  );

  Widget _list() => AgendaList(
    // Đổi ngày bắt đầu thì về lại đầu danh sách.
    key: ValueKey((CalendarView.list, _selected)),
    repository: widget.repository,
    first: _selected,
    now: widget.now,
    onSaved: _onSaved,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: Tooltip(
          message: l10n.pickDate,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: _pickDate,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.monthTitle(_selected.month, '${_selected.year}'),
                          style: text.titleLarge,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          l10n.yearCanChi(
                            l10n.canChiText(
                              canChiOfYear(solarToLunar(_selected).year),
                            ),
                          ),
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
        ),
        actions: [
          // Chữ hệ thống phóng to quá thì nút này đẩy mất tên tháng.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: LookPanel(
              radius: 20,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  minimumSize: const Size(0, 38),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _goTo(_today),
                child: Text(l10n.today),
              ),
            ),
          ),
          PopupMenuButton<Widget>(
            tooltip: l10n.menu,
            onSelected: (screen) => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => screen),
            ),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: const ReminderScreen(),
                child: Text(l10n.reminders),
              ),
              PopupMenuItem(
                value: BackupScreen(
                  repository: widget.repository,
                  now: widget.now,
                  files: widget.files,
                ),
                child: Text(l10n.backup),
              ),
              PopupMenuItem(
                value: const SettingsScreen(),
                child: Text(l10n.settings),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
              child: LookPanel(
                radius: LookStyle.of(context).isGlass ? 24 : 13,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: TabBar(
                    controller: _tabs,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    onTap: (i) => _show(CalendarView.values[i]),
                    tabs: [
                      for (final name in [
                        l10n.viewMonth,
                        l10n.viewWeek,
                        l10n.viewDay,
                        l10n.viewList,
                      ])
                        Tab(
                          height: 34,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(name),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'add-calendar',
        tooltip: l10n.add,
        onPressed: _add,
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        bottom: false,
        child: switch (_view) {
          CalendarView.month => _month(),
          CalendarView.week => _week(),
          CalendarView.day => _day(),
          CalendarView.list => _list(),
        },
      ),
    );
  }
}
