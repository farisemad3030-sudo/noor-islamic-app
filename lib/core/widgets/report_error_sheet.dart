import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../platform/noor_actions_client.dart';
import '../theme/app_colors.dart';

/// Shows an Arabic RTL bottom sheet letting the user send an error report or
/// suggestion via WhatsApp (`+20 102 093 3516`), Gmail (`FarisEmad2019@gmail.com`),
/// or copy the pre-formatted report text to the clipboard.
Future<void> showReportErrorSheet({
  required BuildContext context,
  required String subject,
  required String body,
  NoorActionsClient actions = const NoorActionsClient(),
}) async {
  final fullMessage = '$subject\n\n$body';

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      final isDark = theme.brightness == Brightness.dark;
      final whatsappBg = isDark ? const Color(0xFF15803D) : const Color(0xFF16A34A);

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.flag_rounded,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'الإبلاغ عن خطأ أو ملاحظة',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'اختر وسيلة التواصل المناسبة — سيتم إرفاق تفاصيل المرجع تلقائياً',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 1. WhatsApp button
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: whatsappBg,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () async {
                  Navigator.of(sheetCtx).pop();
                  final opened = await actions.reportErrorWhatsApp(
                    message: fullMessage,
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        content: Text(
                          opened
                              ? 'تم فتح واتساب لإرسال البلاغ'
                              : 'تعذّر فتح واتساب — تم نسخ تفاصيل البلاغ إلى الحافظة',
                        ),
                      ),
                    );
                },
                icon: const Icon(Icons.chat_rounded, size: 20),
                label: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'إرسال عبر واتساب (WhatsApp)',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    Text(
                      NoorActionsClient.supportWhatsAppDisplay,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontSize: 11.5, color: Colors.white70),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // 2. Gmail / Email button
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? AppColors.emeraldMedium
                      : AppColors.emeraldPrimary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () async {
                  Navigator.of(sheetCtx).pop();
                  final opened = await actions.reportError(
                    subject: subject,
                    body: body,
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        content: Text(
                          opened
                              ? 'تم فتح البريد الإلكتروني لإرسال البلاغ'
                              : 'تم نسخ تفاصيل البلاغ إلى الحافظة (${NoorActionsClient.supportEmail})',
                        ),
                      ),
                    );
                },
                icon: const Icon(Icons.email_rounded, size: 20),
                label: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'إرسال عبر البريد الإلكتروني (Gmail)',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    Text(
                      NoorActionsClient.supportEmail,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontSize: 11.5, color: Colors.white70),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // 3. Copy report text
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: fullMessage));
                  if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        behavior: SnackBarBehavior.floating,
                        content: Text('تم نسخ تفاصيل البلاغ إلى الحافظة'),
                      ),
                    );
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('نسخ تفاصيل البلاغ فقط'),
              ),
            ],
          ),
        ),
      );
    },
  );
}
