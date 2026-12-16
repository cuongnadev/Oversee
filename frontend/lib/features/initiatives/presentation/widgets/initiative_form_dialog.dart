import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/roadmap/domain/roadmap_models.dart';
import 'package:frontend/shared/widgets/widgets.dart';

class InitiativeFormResult {
  final String name;
  final String? description;
  final InitiativeStatus status;
  final DateTime? targetDate;

  const InitiativeFormResult({
    required this.name,
    this.description,
    required this.status,
    this.targetDate,
  });
}

class InitiativeFormDialog extends StatefulWidget {
  const InitiativeFormDialog({super.key});

  static Future<InitiativeFormResult?> show(BuildContext context) {
    return showAnimatedDialog<InitiativeFormResult>(
      context: context,
      builder: (_) => const InitiativeFormDialog(),
    );
  }

  @override
  State<InitiativeFormDialog> createState() => _InitiativeFormDialogState();
}

class _InitiativeFormDialogState extends State<InitiativeFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  InitiativeStatus _status = InitiativeStatus.planned;
  DateTime? _targetDate;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickTargetDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _targetDate ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _targetDate = DateTime(picked.year, picked.month, picked.day));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;

    return Dialog(
      backgroundColor: AppColors.surfaceFor(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppColors.radiusXl),
        side: BorderSide(color: AppColors.borderFor(isDark)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.tr('New Initiative', 'Tạo Initiative mới'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryFor(isDark),
                  ),
                ),
                const SizedBox(height: 16),
                AppTextFormField(
                  key: const Key('initiative_name_field'),
                  controller: _nameCtrl,
                  label: l10n.tr('Initiative name', 'Tên Initiative'),
                  isRequired: true,
                  hintText: l10n.tr('e.g. Q4 Platform Reliability', 'VD: Nâng cấp độ ổn định Q4'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                ),
                const SizedBox(height: 12),
                AppTextFormField(
                  controller: _descCtrl,
                  label: l10n.tr('Description', 'Mô tả'),
                  maxLines: 3,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<InitiativeStatus>(
                        initialValue: _status,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: l10n.tr('Status', 'Trạng thái'),
                          isDense: true,
                        ),
                        items: InitiativeStatus.values
                            .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _status = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickTargetDate,
                        icon: const Icon(Icons.calendar_today_outlined, size: 15),
                        label: Text(
                          _targetDate == null
                              ? l10n.tr('Target date', 'Ngày mục tiêu')
                              : DateFormat('MMM d, y').format(_targetDate!),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AppSecondaryButton(
                      label: l10n.tr('Cancel', 'Hủy'),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 8),
                    AppPrimaryButton(
                      key: const Key('initiative_save_button'),
                      label: l10n.tr('Create', 'Tạo mới'),
                      onPressed: () {
                        if (!_formKey.currentState!.validate()) return;
                        Navigator.of(context).pop(
                          InitiativeFormResult(
                            name: _nameCtrl.text.trim(),
                            description: _descCtrl.text.trim().isEmpty
                                ? null
                                : _descCtrl.text.trim(),
                            status: _status,
                            targetDate: _targetDate,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
