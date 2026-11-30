import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/issue/domain/issue_sidesheet_models.dart';

/// Attachments row & list matching Figma node `25:1809`–`25:1817`.
class IssueAttachmentsSection extends StatelessWidget {
  final List<IssueAttachmentModel> attachments;
  final Future<bool> Function({required String fileName, required String fileUrl}) onAddAttachment;
  final Future<void> Function(String attachmentId) onDeleteAttachment;

  const IssueAttachmentsSection({
    super.key,
    required this.attachments,
    required this.onAddAttachment,
    required this.onDeleteAttachment,
  });

  Future<void> _showAddDialog(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    String? error;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return AlertDialog(
            backgroundColor: AppColors.surfaceFor(isDark),
            title: Text(
              l10n.addAttachmentTitle,
              style: TextStyle(
                color: AppColors.textPrimaryFor(isDark),
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: l10n.fileNameLabel,
                      hintText: 'design-spec.pdf',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: urlCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.fileUrlLabel,
                      hintText: 'https://...',
                      isDense: true,
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: TextStyle(color: AppColors.errorFor(isDark), fontSize: 11.5),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(l10n.cancel),
              ),
              ElevatedButton(
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  final url = urlCtrl.text.trim();
                  final parsed = Uri.tryParse(url);
                  if (name.isEmpty) {
                    setModalState(() => error = 'File name is required.');
                    return;
                  }
                  if (parsed == null ||
                      (parsed.scheme != 'http' && parsed.scheme != 'https') ||
                      parsed.host.isEmpty) {
                    setModalState(() => error = 'Enter a valid http:// or https:// URL.');
                    return;
                  }
                  final ok = await onAddAttachment(fileName: name, fileUrl: url);
                  if (ok && ctx.mounted) {
                    Navigator.of(ctx).pop();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentSolidFor(isDark),
                  foregroundColor: Colors.white,
                ),
                child: Text(l10n.addButton),
              ),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
    urlCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);
    final surface3 = AppColors.surface3For(isDark);
    final borderSoft = AppColors.borderSoftFor(isDark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.attachmentsLabel,
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: surface3,
                    borderRadius: BorderRadius.circular(AppColors.radiusSm),
                  ),
                  child: Text(
                    '${attachments.length}',
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            InkWell(
              onTap: () => _showAddDialog(context),
              borderRadius: BorderRadius.circular(AppColors.radiusMd),
              hoverColor: AppColors.hoverFor(isDark),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.attach_file_rounded, size: 13, color: textSecondary),
                    const SizedBox(width: 4),
                    Text(
                      l10n.attachButton,
                      style: TextStyle(color: textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (attachments.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final att in attachments)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: borderSoft, width: 0.7)),
              ),
              child: Row(
                children: [
                  Icon(Icons.insert_drive_file_outlined, size: 14, color: AppColors.accentFor(isDark)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          att.fileName,
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          att.fileUrl,
                          style: TextStyle(color: textMuted, fontSize: 10),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (att.formattedSize != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Text(
                        att.formattedSize!,
                        style: TextStyle(color: textMuted, fontSize: 10),
                      ),
                    ),
                  IconButton(
                    icon: Icon(Icons.copy_rounded, size: 13, color: textMuted),
                    tooltip: l10n.copyLinkTooltip,
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: att.fileUrl));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l10n.linkCopied), duration: const Duration(seconds: 1)),
                      );
                    },
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, size: 13, color: textMuted),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onDeleteAttachment(att.id),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
