import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/calendar_provider.dart';
import '../providers/data_providers.dart';
import '../services/database/data_exception.dart';
import 'week_grid.dart';

class SessionEditor extends ConsumerStatefulWidget {
  final String user;
  final DateTime day;
  final CalendarEntry? plan;

  const SessionEditor({
    super.key,
    required this.user,
    required this.day,
    this.plan,
  });

  @override
  ConsumerState<SessionEditor> createState() => _SessionEditorState();
}

class _SessionEditorState extends ConsumerState<SessionEditor> {
  final _form = GlobalKey<FormState>();
  late String subject = widget.plan?.subject ?? '';
  late String title = widget.plan?.title ?? '';
  late int minutes = widget.plan?.minutes ?? 25;
  late DateTime date = widget.plan?.time ?? widget.day;
  late int? hour = widget.plan?.time.hour ?? 9;
  late int? minute = widget.plan?.time.minute ?? 0;
  String? error;

  DateTime get start =>
      DateTime(date.year, date.month, date.day, hour!, minute!);

  String? get preview {
    if (hour == null ||
        hour! > 23 ||
        minute == null ||
        minute! > 59 ||
        minutes < 1 ||
        minutes > 1440) {
      return null;
    }
    final end = start.add(Duration(minutes: minutes));
    if (start.hour != hour || end.isAfter(shiftDay(date, 1))) return null;
    final format = DateFormat('HH:mm', 'sl');
    return '${format.format(start)} – ${format.format(end)}';
  }

  Future<void> _pickDate() async {
    final day = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
    );
    if (day != null && mounted) {
      setState(() {
        date = day;
        error = null;
      });
    }
  }

  bool busy = false;
  Future<void> _save() async {
    if (busy || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    final time = start;
    if (time.hour != hour || !DateUtils.isSameDay(time, date)) {
      setState(() => error = 'Ta ura na izbrani dan ne obstaja.');
      return;
    }
    if (ref.read(currentUserIdProvider) != widget.user) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(calendarStoreProvider)
          .save(
            widget.user,
            id: widget.plan?.session.id,
            subject: subject,
            title: title,
            start: time,
            minutes: minutes,
            color: subjectColor(subject).toARGB32(),
          );
      if (mounted) Navigator.pop(context, time);
    } on DataException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _timeField(
    String label,
    int? initial,
    int max,
    ValueChanged<int?> update,
  ) {
    return Expanded(
      child: TextFormField(
        key: ValueKey(label),
        initialValue: initial?.toString().padLeft(2, '0'),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        selectAllOnFocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(2),
        ],
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: label,
          hintText: '00',
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
        onChanged: (v) => update(int.tryParse(v)),
        validator: (v) {
          final n = int.tryParse(v!);
          return n == null || n > max ? '0–$max' : null;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    title: Text(widget.plan == null ? 'Dodaj učno sejo' : 'Uredi učno sejo'),
    contentPadding: const EdgeInsets.fromLTRB(18, 20, 18, 8),
    content: SizedBox(
      width: 380,
      child: Form(
        key: _form,
        onChanged: () => setState(() => error = null),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              initialValue: subject,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Predmet',
                hintText: 'Npr. Matematika',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                prefixIcon: Icon(Icons.menu_book_outlined),
                counterText: '',
              ),
              validator: (v) => v!.trim().isEmpty ? 'Vnesi predmet.' : null,
              onSaved: (v) => subject = v!.trim(),
            ),
            const SizedBox(height: 14),
            TextFormField(
              initialValue: title,
              textInputAction: TextInputAction.next,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Naloga (neobvezno)',
                hintText: 'Npr. Integrali',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                prefixIcon: Icon(Icons.edit_note_rounded),
                counterText: '',
              ),
              onSaved: (v) => title = v!.trim(),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(14),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Datum',
                  prefixIcon: Icon(Icons.calendar_today_outlined),
                  suffixIcon: Icon(Icons.expand_more),
                ),
                child: Text(DateFormat('EEE, d. MMM y', 'sl').format(date)),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Začetek (24 h)',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _timeField('Ura', hour, 23, (v) => hour = v),
                const Padding(
                  padding: EdgeInsets.fromLTRB(10, 10, 10, 0),
                  child: Text(
                    ':',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                ),
                _timeField('Minuta', minute, 59, (v) => minute = v),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              initialValue: '$minutes',
              selectAllOnFocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              onChanged: (v) => minutes = int.tryParse(v) ?? 0,
              decoration: const InputDecoration(
                labelText: 'Trajanje (min)',
                prefixIcon: Icon(Icons.timelapse),
              ),
              validator: (v) {
                final n = int.tryParse(v!.trim());
                return n == null || n < 1 || n > 1440
                    ? 'Vnesi od 1 do 1440 minut.'
                    : null;
              },
              onSaved: (v) => minutes = int.parse(v!.trim()),
            ),
            if (preview != null && error == null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'Termin: $preview',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Prekliči'),
      ),
      FilledButton(onPressed: busy ? null : _save, child: const Text('Shrani')),
    ],
  );
}
