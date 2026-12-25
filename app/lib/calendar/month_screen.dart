import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../lunar/can_chi.dart';
import '../lunar/lunar_calendar.dart';
import 'day_detail.dart';
import 'day_text.dart';
import 'month_grid.dart';

/// Màn hình tháng, vuốt ngang để đổi tháng.
class MonthScreen extends StatefulWidget {
  const MonthScreen({super.key, this.now = DateTime.now});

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
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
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
          TextButton(onPressed: () => _goTo(_today), child: Text(l10n.today)),
          const SizedBox(width: 8),
        ],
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
                      itemBuilder: (context, page) => MonthGrid(
                        month: _monthOf(page),
                        today: _today,
                        selected: _selected,
                        onSelect: _goTo,
                      ),
                    ),
                  ),
                ],
              ),
            );
            final detail = SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: DayDetail(date: _selected),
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
                  height: min(box.maxHeight * 0.68, 480),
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
