import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import '../lunar/age.dart';
import '../lunar/can_chi.dart';
import '../lunar/lunar_calendar.dart';

/// Ô bấm để chọn hoặc nhập, cao bằng nhau trên mọi thẻ con.
class FieldBox extends StatelessWidget {
  const FieldBox({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => LookPanel(
    radius: 13,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
          child: child,
        ),
      ),
    ),
  );
}

/// Năm sinh và nam nữ của một người. Chưa chọn thì chỉ có nút chọn năm sinh.
class PersonField extends StatelessWidget {
  const PersonField({
    super.key,
    required this.person,
    required this.onChanged,
    required this.lastYear,
  });

  final Person? person;
  final ValueChanged<Person> onChanged;

  /// Năm sinh muộn nhất nhập được.
  final int lastYear;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final text = Theme.of(context).textTheme.bodyMedium!
        .copyWith(color: style.text, letterSpacing: 0);
    final person = this.person;
    Widget gender(bool male, String name) {
      final selected = person!.male == male;
      return Semantics(
        button: true,
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: Material(
          color: selected ? style.tab : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onChanged(
              Person(
                birthYear: person.birthYear,
                male: male,
                beforeTet: person.beforeTet,
              ),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 40),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    name,
                    style: text.copyWith(
                      fontWeight: FontWeight.w600,
                      color: selected ? style.onTab : style.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: FieldBox(
              onTap: () async {
                final picked = await showPersonDialog(
                  context,
                  person: person,
                  lastYear: lastYear,
                );
                if (picked != null) onChanged(picked);
              },
              child: Row(
                children: [
                  Expanded(
                    child: person == null
                        ? Text(l10n.chooseBirthYear, style: text)
                        : Text.rich(
                            TextSpan(
                              text: '${l10n.birthYear} ',
                              children: [
                                TextSpan(
                                  text: '${person.birthYear}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            style: text,
                          ),
                  ),
                  Icon(Icons.expand_more, color: style.muted),
                ],
              ),
            ),
          ),
          if (person != null)
            LookPanel(
              radius: 13,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    gender(true, l10n.male),
                    gender(false, l10n.female),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Hỏi năm sinh, nam nữ, và có sinh trước Tết không. Trả về null nếu huỷ.
Future<Person?> showPersonDialog(
  BuildContext context, {
  required Person? person,
  required int lastYear,
}) => showDialog<Person>(
  context: context,
  builder: (_) => _PersonDialog(person: person, lastYear: lastYear),
);

class _PersonDialog extends StatefulWidget {
  const _PersonDialog({required this.person, required this.lastYear});

  final Person? person;
  final int lastYear;

  @override
  State<_PersonDialog> createState() => _PersonDialogState();
}

class _PersonDialogState extends State<_PersonDialog> {
  late final _year = TextEditingController(
    text: widget.person == null ? '' : '${widget.person!.birthYear}',
  );
  late bool _male = widget.person?.male ?? true;
  late bool _beforeTet = widget.person?.beforeTet ?? false;
  bool _tried = false;

  @override
  void dispose() {
    _year.dispose();
    super.dispose();
  }

  int? get _validYear {
    final year = int.tryParse(_year.text);
    return year == null || year < minSupportedYear || year > widget.lastYear
        ? null
        : year;
  }

  void _submit() {
    final year = _validYear;
    if (year == null) {
      setState(() => _tried = true);
      return;
    }
    Navigator.pop(
      context,
      Person(birthYear: year, male: _male, beforeTet: _beforeTet),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final buttons = MaterialLocalizations.of(context);
    final year = _validYear;
    final tet = year == null ? null : lunarToSolar(LunarDate(1, 1, year));
    return AlertDialog(
      title: Text(l10n.birthYear),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _year,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
            decoration: InputDecoration(
              helperText: l10n.birthYearHint,
              errorText: _tried && year == null
                  ? l10n.birthYearInvalid(
                      '$minSupportedYear',
                      '${widget.lastYear}',
                    )
                  : null,
              errorMaxLines: 3,
              helperMaxLines: 3,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: true, label: Text(l10n.male)),
              ButtonSegment(value: false, label: Text(l10n.female)),
            ],
            selected: {_male},
            onSelectionChanged: (value) => setState(() => _male = value.single),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(l10n.beforeTet),
            subtitle: tet == null
                ? null
                : Text(
                    l10n.beforeTetHint(
                      '$year',
                      tet.day,
                      tet.month,
                      l10n.canChiText(canChiOfYear(year! - 1)),
                    ),
                  ),
            value: _beforeTet,
            onChanged: (value) => setState(() => _beforeTet = value!),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(buttons.cancelButtonLabel),
        ),
        TextButton(onPressed: _submit, child: Text(buttons.okButtonLabel)),
      ],
    );
  }
}
