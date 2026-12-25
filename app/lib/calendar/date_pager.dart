import 'package:material_ui/material_ui.dart';

/// Vuốt ngang qua từng tháng, tuần hoặc ngày, luôn khớp với ngày đang chọn.
class DatePager extends StatefulWidget {
  const DatePager({
    super.key,
    required this.selected,
    required this.pageCount,
    required this.pageOf,
    required this.onPage,
    required this.builder,
  });

  final DateTime selected;
  final int pageCount;
  final int Function(DateTime day) pageOf;

  /// Người dùng vuốt sang trang không chứa [selected].
  final ValueChanged<int> onPage;
  final Widget Function(BuildContext context, int page) builder;

  @override
  State<DatePager> createState() => _DatePagerState();
}

class _DatePagerState extends State<DatePager> {
  late int _page = widget.pageOf(widget.selected);
  late final _controller = PageController(initialPage: _page);

  @override
  void didUpdateWidget(DatePager old) {
    super.didUpdateWidget(old);
    final page = widget.pageOf(widget.selected);
    if (page == _page) return;
    final near = (page - _page).abs() == 1;
    _page = page;
    // Không được cuộn ngay trong lúc đang dựng giao diện.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || page != _page) return;
      if (near) {
        _controller.animateToPage(
          page,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      } else {
        _controller.jumpToPage(page);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: _controller,
    itemCount: widget.pageCount,
    onPageChanged: (page) {
      _page = page;
      if (widget.pageOf(widget.selected) != page) widget.onPage(page);
    },
    itemBuilder: widget.builder,
  );
}
