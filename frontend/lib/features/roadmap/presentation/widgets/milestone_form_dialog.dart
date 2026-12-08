import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/roadmap/domain/roadmap_models.dart';
import 'package:frontend/shared/widgets/widgets.dart';

class MilestoneFormResult {
  final String name;
  final String? description;
  final DateTime targetDate;
  final MilestoneStatus status;

  const MilestoneFormResult({
    required this.name,
    this.description,
    required this.targetDate,
    required this.status,
  });
}

class MilestoneFormDialog extends StatefulWidget {
  final MilestoneModel? existing;

  const MilestoneFormDialog({super.key, this.existing});

  static Future<MilestoneFormResult?> show(
    BuildContext context, {
    MilestoneModel? existing,
  }) {
    return showAnimatedDialog<MilestoneFormResult>(
      context: context,
      builder: (_) => MilestoneFormDialog(existing: existing),
    );
  }

  @override
  State<MilestoneFormDialog> createState() => _MilestoneFormDialogState();
}

class _MilestoneFormDialogState extends State<MilestoneFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late DateTime _targetDate;
  late MilestoneStatus _status;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _descCtrl = TextEditingController(text: widget.existing?.description ?? '');
    _targetDate =
        widget.existing?.targetDate ?? DateTime.now().add(const Duration(days: 14));
    _status = widget.existing?.status ?? MilestoneStatus.planned;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _targetDate,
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
    final isEdit = widget.existing != null;

    return Dialog(
      backgroundColor: AppColors.surfaceFor(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppColors.radiusXl),
        side: BorderSide(color: AppColors.borderFor(isDark)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isEdit
                      ? l10n.tr('Edit Milestone', 'Chỉnh sửa Milestone')
                      : l10n.tr('New Milestone', 'Tạo Milestone mới'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryFor(isDark),
                  ),
                ),
                const SizedBox(height: 16),
                AppTextFormField(
                  key: const Key('milestone_name_field'),
                  controller: _nameCtrl,
                  label: l10n.tr('Milestone name', 'Tên Milestone'),
                  isRequired: true,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                ),
                const SizedBox(height: 12),
                AppTextFormField(
                  controller: _descCtrl,
                  label: l10n.tr('Description', 'Mô tả'),
                  maxLines: 2,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<MilestoneStatus>(
                        initialValue: _status,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: l10n.tr('Status', 'Trạng thái'),
                          isDense: true,
                        ),
                        items: MilestoneStatus.values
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
                        onPressed: _pickDate,
                        icon: const Icon(Icons.event_outlined, size: 15),
                        label: Text(DateFormat('MMM d, y').format(_targetDate)),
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
                      key: const Key('milestone_save_button'),
                      label: isEdit
                          ? l10n.tr('Save', 'Lưu')
                          : l10n.tr('Create', 'Tạo mới'),
                      onPressed: () {
                        if (!_formKey.currentState!.validate()) return;
                        Navigator.of(context).pop(
                          MilestoneFormResult(
                            name: _nameCtrl.text.trim(),
                            description: _descCtrl.text.trim().isEmpty
                                ? null
                                : _descCtrl.text.trim(),
                            targetDate: _targetDate,
                            status: _status,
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
