import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/days.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import '../lunar/can_chi.dart';
import '../lunar/lunar_calendar.dart';
import '../planner/add_menu.dart';
import '../planner/day_agenda.dart';
import '../planner/planner_items.dart';
import '../reminders/reminder_screen.dart';
import 'day_detail.dart';
import 'day_text.dart';
import 'month_grid.dart';

/// Màn hình tháng, vuốt ngang để đổi tháng.
class MonthScreen extends StatefulWidget {
  const MonthScreen({
    super.key,
    required this.repository,
    this.now = DateTime.now,
    this.openDay,
  });

  final PlannerRepository repository;

  /// Ngày được yêu cầu mở từ bên ngoài, như khi bấm vào thông báo.
  final ValueNotifier<DateTime?>? openDay;

  /// Đồng hồ, thay được khi test.
  final DateTime Function() now;

  @override
  State<MonthScreen> createState() => _MonthScreenState();
}

class _MonthScreenState extends State<MonthScreen> with WidgetsBindingObserver {
  static const _pageCount = (maxSupportedYear - minSupportedYear + 1) * 12;

  late DateTime _today = _readToday();
  late DateTime _selected = _today;
  late int _page = _pageOf(_today);
  late final _controller = PageController(initialPage: _page);

  DateTime _readToday() {
    final now = widget.now();
    return DateTime.utc(now.year, now.month, now.day);
  }

  static int _pageOf(DateTime date) =>
      ((date.year - minSupportedYear) * 12 + date.month - 1).clamp(
        0,
        _pageCount - 1,
      );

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
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.openDay?.removeListener(_openRequestedDay);
    _controller.dispose();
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

  void _goTo(DateTime date) {
    setState(() => _selected = date);
    final page = _pageOf(date);
    if (page == _page) return;
    if ((page - _page).abs() == 1) {
      _controller.animateToPage(
        page,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      _controller.jumpToPage(page);
    }
  }

  void _onPageChanged(int page) {
    setState(() {
      _page = page;
      // Vuốt sang tháng khác: chọn hôm nay nếu có, không thì ngày đầu tháng.
      if (_pageOf(_selected) != page) {
        _selected = _pageOf(_today) == page ? _today : _monthOf(page);
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selected,
      firstDate: DateTime.utc(minSupportedYear),
      lastDate: DateTime.utc(maxSupportedYear, 12, 31),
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
    if (day != null && mounted) _goTo(day);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final month = _monthOf(_page);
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
                          l10n.monthTitle(month.month, '${month.year}'),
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
          IconButton(
            tooltip: l10n.reminders,
            icon: const Icon(Icons.notifications_none),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const ReminderScreen()),
            ),
          ),
          // Chữ hệ thống phóng to quá thì nút này đẩy mất tên tháng.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: TextButton(
              onPressed: () => _goTo(_today),
              child: Text(l10n.today),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'add-calendar',
        tooltip: l10n.add,
        onPressed: _add,
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final calendar = Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(
                children: [
                  const WeekdayHeader(),
                  const SizedBox(height: 4),
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: _pageCount,
                      onPageChanged: _onPageChanged,
                      itemBuilder: (context, page) {
                        final month = _monthOf(page);
                        final first = firstGridDay(month, DateTime.monday);
                        return PlannerItemsBuilder(
                          repository: widget.repository,
                          first: first,
                          last: addDays(first, 41),
                          builder: (context, items) => MonthGrid(
                            month: month,
                            today: _today,
                            selected: _selected,
                            onSelect: _goTo,
                            hasItems: items.hasOpenItemsOn,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
            final detail = SingleChildScrollView(
              // Chừa chỗ dưới cùng cho nút thêm.
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 88),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: DayDetail(date: _selected),
                  ),
                  const SizedBox(height: 8),
                  DayAgenda(
                    repository: widget.repository,
                    day: _selected,
                    now: widget.now,
                    onSaved: _goTo,
                  ),
                ],
              ),
            );
            if (box.maxWidth > box.maxHeight) {
              return Row(
                children: [
                  Expanded(flex: 3, child: calendar),
                  const VerticalDivider(width: 1),
                  Expanded(flex: 2, child: detail),
                ],
              );
            }
            return Column(
              children: [
                SizedBox(
                  height: min(box.maxHeight * 0.62, 460),
                  child: calendar,
                ),
                const Divider(height: 1),
                Expanded(child: detail),
              ],
            );
          },
        ),
      ),
    );
  }
}
