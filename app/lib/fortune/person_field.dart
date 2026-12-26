import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import '../settings/app_settings.dart';
import 'fortune_parts.dart';
import '../lunar/age.dart';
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

/// Ngày sinh viết gọn, như 12/5/1990.
String birthText(DateTime birth) => '${birth.day}/${birth.month}/${birth.year}';

/// Ngày sinh và nam nữ của một người. Chưa nhập thì chỉ có nút nhập ngày sinh.
class PersonField extends StatelessWidget {
  const PersonField({
    super.key,
    required this.person,
    required this.onChanged,
    required this.today,
  });

  final Person? person;
  final ValueChanged<Person> onChanged;
  final DateTime today;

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
            onTap: () => onChanged(Person(birth: person.birth, male: male)),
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
                  today: today,
                );
                if (picked != null) onChanged(picked);
              },
              child: Row(
                children: [
                  Expanded(
                    child: person == null
                        ? Text(l10n.chooseBirthDate, style: text)
                        : Text.rich(
                            TextSpan(
                              text: '${l10n.birthDate} ',
                              children: [
                                TextSpan(
                                  text: birthText(person.birth),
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

/// Hỏi ngày sinh và nam nữ. Trả về null nếu huỷ.
Future<Person?> showPersonDialog(
  BuildContext context, {
  required Person? person,
  required DateTime today,
}) => showDialog<Person>(
  context: context,
  builder: (_) => _PersonDialog(person: person, today: today),
);

class _PersonDialog extends StatefulWidget {
  const _PersonDialog({required this.person, required this.today});

  final Person? person;
  final DateTime today;

  @override
  State<_PersonDialog> createState() => _PersonDialogState();
}

class _PersonDialogState extends State<_PersonDialog> {
  late final _day = _field(widget.person?.birth.day);
  late final _month = _field(widget.person?.birth.month);
  late final _year = _field(widget.person?.birth.year);
  late bool _male = widget.person?.male ?? true;
  bool _tried = false;

  static TextEditingController _field(int? value) =>
      TextEditingController(text: value == null ? '' : '$value');

  @override
  void dispose() {
    _day.dispose();
    _month.dispose();
    _year.dispose();
    super.dispose();
  }

  /// Ngày đã nhập, null khi thiếu, không có thật hoặc ở tương lai.
  DateTime? get _birth {
    final day = int.tryParse(_day.text);
    final month = int.tryParse(_month.text);
    final year = int.tryParse(_year.text);
    if (day == null || month == null || year == null) return null;
    if (year < minSupportedYear) return null;
    final date = DateTime.utc(year, month, day);
    return date.day == day && date.month == month && !date.isAfter(widget.today)
        ? date
        : null;
  }

  void _submit() {
    final birth = _birth;
    if (birth == null) {
      setState(() => _tried = true);
      return;
    }
    Navigator.pop(context, Person(birth: birth, male: _male));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final buttons = MaterialLocalizations.of(context);
    final text = Theme.of(context).textTheme.bodyMedium;
    final birth = _birth;
    final family = SettingsScope.of(context).family;
    final last = _year;

    Widget number(
      String key,
      TextEditingController controller,
      String label,
      int length,
      int flex,
    ) => Expanded(
      flex: flex,
      child: TextField(
        key: ValueKey(key),
        controller: controller,
        autofocus: controller == _day,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        textInputAction: controller == last
            ? TextInputAction.done
            : TextInputAction.next,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(length),
        ],
        decoration: InputDecoration(labelText: label),
        onChanged: (value) {
          setState(() {});
          // Gõ đủ số thì tự sang ô sau.
          if (controller != last && value.length == length) {
            FocusScope.of(context).nextFocus();
          }
        },
        onSubmitted: controller == last ? (_) => _submit() : null,
      ),
    );

    return AlertDialog(
      title: Text(l10n.birthDate),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (family.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (:name, :person) in family)
                    ChoicePill(
                      name: name,
                      outlined: true,
                      onTap: () => Navigator.pop(context, person),
                    ),
                ],
              ),
            ),
          Row(
            spacing: 10,
            children: [
              number('birthDay', _day, l10n.dayField, 2, 3),
              number('birthMonth', _month, l10n.monthField, 2, 3),
              number('birthYear', _year, l10n.yearField, 4, 4),
            ],
          ),
          const SizedBox(height: 8),
          if (birth != null)
            Text(
              l10n.birthDateLunar(l10n.lunarText(solarToLunar(birth))),
              style: text,
            )
          else if (_tried)
            Text(
              l10n.birthDateInvalid,
              style: text?.copyWith(color: Theme.of(context).colorScheme.error),
            )
          else
            Text(l10n.birthDateHint, style: text),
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

/// Hàng tên người nhà: bấm để điền sẵn, và nút lưu người đang xem.
class FamilyRow extends StatelessWidget {
  const FamilyRow({super.key, required this.person, required this.onChanged});

  final Person? person;
  final ValueChanged<Person> onChanged;

  Future<void> _save(BuildContext context, Person person) async {
    final settings = SettingsScope.read(context);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _NameDialog(),
    );
    if (name != null) settings.saveRelative(name, person);
  }

  Future<void> _remove(BuildContext context, String name) async {
    final settings = SettingsScope.read(context);
    final l10n = L10n.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.removeNameAsk(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.removeName(name)),
          ),
        ],
      ),
    );
    if (yes ?? false) settings.removeRelative(name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final family = SettingsScope.of(context).family;
    final current = person;
    final isSaved = family.any((p) => p.person == current);
    if (family.isEmpty && current == null) return const SizedBox.shrink();
    return PillRow(
      children: [
        for (final (:name, :person) in family)
          ChoicePill(
            name: name,
            selected: person == current,
            onTap: () => onChanged(person),
            onRemove: person == current ? () => _remove(context, name) : null,
            removeLabel: l10n.removeName(name),
          ),
        if (current != null && !isSaved)
          ChoicePill(
            name: l10n.saveName,
            outlined: true,
            onTap: () => _save(context, current),
          ),
      ],
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog();

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final buttons = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.saveNameTitle),
      scrollable: true,
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 20,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: l10n.saveNameHint,
          helperText: l10n.saveNameNote,
          helperMaxLines: 3,
        ),
        onSubmitted: (_) => _submit(),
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
