import 'package:material_ui/material_ui.dart';

import '../services/api.dart';
import '../theme.dart';
import 'ui.dart';

/// Quick reasons plus "Other" with free text. [onSubmit] may throw: the message is shown here.
class ReasonPicker extends StatefulWidget {
  const ReasonPicker({
    super.key,
    required this.title,
    required this.reasons,
    required this.submitLabel,
    required this.onSubmit,
    required this.onCancel,
  });

  final String title, submitLabel;
  final List<String> reasons;
  final Future<void> Function(String reason) onSubmit;
  final VoidCallback onCancel;

  @override
  State<ReasonPicker> createState() => _ReasonPickerState();
}

class _ReasonPickerState extends State<ReasonPicker> {
  static const _other = 'Other';
  final _text = TextEditingController();
  String? _selected, _error;
  bool _busy = false;

  String get _reason => _selected == _other ? _text.text.trim() : _selected ?? '';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_reason);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.md,
    children: [
      Text(widget.title, style: textStyle(FontSize.xl, weight: FontWeight.w800)),
      Wrap(
        spacing: Space.sm,
        runSpacing: Space.sm,
        children: [
          for (final reason in [...widget.reasons, _other])
            ChoiceChip(
              label: Text(reason),
              selected: _selected == reason,
              showCheckmark: false,
              onSelected: (_) => setState(() => _selected = reason),
              labelStyle: textStyle(
                FontSize.md,
                weight: _selected == reason ? FontWeight.w800 : FontWeight.w600,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              backgroundColor: AppColors.white,
              selectedColor: AppColors.brandLight,
              shape: const StadiumBorder(),
              side: BorderSide(
                width: 1.5,
                color: _selected == reason ? AppColors.brandDark : AppColors.border,
              ),
            ),
        ],
      ),
      if (_selected == _other)
        TextField(
          controller: _text,
          autofocus: true,
          maxLength: 200,
          decoration: const InputDecoration(hintText: 'Type the reason', counterText: ''),
          onChanged: (_) => setState(() {}),
        ),
      if (_error != null) ErrorText(_error),
      Row(
        spacing: Space.md,
        children: [
          Expanded(
            flex: 5,
            child: AppButton('Back', look: ButtonLook.outline, onPressed: _busy ? null : widget.onCancel),
          ),
          Expanded(
            flex: 7,
            child: AppButton(
              widget.submitLabel,
              look: ButtonLook.danger,
              busy: _busy,
              onPressed: _reason.isEmpty ? null : _submit,
            ),
          ),
        ],
      ),
    ],
  );
}
