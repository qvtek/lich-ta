import 'package:material_ui/material_ui.dart';

import '../app_menu.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import '../look/look_widgets.dart';
import '../lunar/age.dart';
import '../transfer/file_gateway.dart';
import 'age_view.dart';
import 'good_days_view.dart';
import 'match_view.dart';

/// Thẻ Xem ngày: xem tuổi, so tuổi hai người, tìm ngày tốt.
class FortuneScreen extends StatefulWidget {
  const FortuneScreen({
    super.key,
    required this.repository,
    required this.now,
    required this.files,
  });

  final PlannerRepository repository;
  final DateTime Function() now;
  final FileGateway files;

  @override
  State<FortuneScreen> createState() => _FortuneScreenState();
}

class _FortuneScreenState extends State<FortuneScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this);

  // Ngày sinh không lưu lại: rời app là bỏ trống.
  Person? _person;
  Person? _partner;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => setState(() => _person = _partner = null),
    );
  }

  void _setPerson(Person value) => setState(() => _person = value);

  @override
  void dispose() {
    _lifecycle.dispose();
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final now = widget.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.fortuneTitle),
        actions: [
          AppMenu(
            repository: widget.repository,
            now: widget.now,
            files: widget.files,
          ),
        ],
        bottom: LookTabBar(
          controller: _tabs,
          names: [l10n.fortuneAge, l10n.fortuneMatch, l10n.fortuneDays],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          AgeView(person: _person, onChanged: _setPerson, today: today),
          MatchView(
            person: _person,
            partner: _partner,
            onPersonChanged: _setPerson,
            onPartnerChanged: (value) => setState(() => _partner = value),
            today: today,
          ),
          GoodDaysView(
            repository: widget.repository,
            now: widget.now,
            today: today,
            person: _person,
            onPersonChanged: _setPerson,
          ),
        ],
      ),
    );
  }
}
