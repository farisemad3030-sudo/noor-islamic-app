import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/platform/noor_actions_client.dart';
import '../../core/theme/app_colors.dart';

class SourcesScreen extends StatelessWidget {
  const SourcesScreen({super.key});

  static const _sources = <_SourceEntry>[
    _SourceEntry(
      title: 'القرآن الكريم — النص العثماني وبيانات المصحف',
      authority: 'مشروع تنزيل (Tanzil.net 1.1) برواية حفص عن عاصم',
      license: 'CC-BY 3.0',
      description:
          'جميع الآيات الـ ٦٬٢٣٦ والسور الـ ١١٤ والأجزاء والأحزاب وعلامات السجود مدمجة بالكامل داخل التطبيق بدون إنترنت ومُراجعة حركةً بحركة.',
    ),
    _SourceEntry(
      title: 'مصحف المدينة (١٥ سطراً · إصدار ١٤٤١ هـ) وخطوط الصفحات',
      authority: 'مجمع الملك فهد لطباعة المصحف الشريف / QUL (Quranic Universal Library)',
      license: 'KFGQPC / MIT',
      description:
          'تخطيط الصفحات الـ ٦٠٤ وخطوط QPC V2 وخط أسماء السور مطابقة لطبعة مصحف المدينة المنورة.',
    ),
    _SourceEntry(
      title: 'التفسير الميسر',
      authority: 'نخبة من العلماء بإشراف مجمع الملك فهد لطباعة المصحف الشريف (عبر Tanzil.net)',
      license: 'مصدر موثّق',
      description:
          'تفسير واضح وميسر مدمج بالكامل لجميع آيات القرآن الكريم ويعمل بدون إنترنت.',
    ),
    _SourceEntry(
      title: 'الأذكار والأدعية — كتاب حصن المسلم',
      authority: 'د. سعيد بن علي بن وهف القحطاني (نسخة asellam/HisnElMuslim)',
      license: 'MIT',
      description:
          '١٣٢ باباً من الأذكار المأثورة من الكتاب والسنة مع عدد التكرار والتخريج الحديثي لكل ذكر.',
    ),
    _SourceEntry(
      title: 'أسماء الله الحسنى وشرحها',
      authority:
          'شرح أسماء الله الحسنى في ضوء الكتاب والسنة — د. سعيد بن علي القحطاني (rn0x/Names_Of_Allah_Json)',
      license: 'MIT',
      description:
          'الأسماء الحسنى الـ ٩٩ مع المعاني المختصرة والشرح الموثّق والأدلة من القرآن والسنة.',
    ),
    _SourceEntry(
      title: 'التلاوات الصوتية (آية بآية والسور الكاملة)',
      authority: 'EveryAyah.com · MP3Quran.net API v3',
      license: 'بث وتحميل مباشر',
      description:
          'تلاوات آية بآية للتتبع الحي داخل المصحف، ومكتبة قراء عالمية لتنزيل السور والاستماع في الخلفية بدون إنترنت.',
    ),
    _SourceEntry(
      title: 'حساب مواقيت الصلاة واتجاه القبلة والتقويم الهجري',
      authority: 'مكتبة Adhan (Batoul Apps — adhan_dart / adhan-java)',
      license: 'MIT',
      description:
          'حساب فلكي دقيق ١٠٠٪ بدون إنترنت مع دعم الهيئة المصرية العامة للمساحة، أم القرى، ورابطة العالم الإسلامي وغيرها.',
    ),
    _SourceEntry(
      title: 'الخطوط العربية',
      authority: 'Noto Sans Arabic (Google Fonts) · Amiri (خالد حسني)',
      license: 'SIL OFL 1.1',
      description:
          'خطوط عربية مفتوحة المصدر لقراءة واضحة ومريحة للعين في الوضعين النهاري والليلي.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const actionsClient = NoorActionsClient();

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.sourcesPageTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          // Privacy & Integrity pledge card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [AppColors.emeraldPrimary, AppColors.emeraldDeep],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppColors.goldPrimary.withValues(alpha: 0.5),
              ),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.verified_user_rounded, color: AppColors.goldBright),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'ميثاق تطبيق نور — الصدق والخصوصية',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 10),
                Text(
                  '• بدون إعلانات نهائياً · بدون تتبع أو تحليلات · بدون حسابات.\n'
                  '• جميع النصوص الشرعية (القرآن والتفسير والأذكار وأسماء الله الحسنى) محقّقة ببصمة SHA-256 من مصادرها الموثّقة ولم تُولَّد بالذكاء الاصطناعي.\n'
                  '• الموقع الجغرافي يُستخدم محلياً فقط لحساب المواقيت واتجاه القبلة ولا يُغادر جهازك أبداً.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    height: 1.65,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          Text(
            'المصادر الشرعية والبيانات الموثّقة',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),

          for (final entry in _sources)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            entry.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            entry.license,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.authority,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      entry.description,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.55,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 6),

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    showLicensePage(
                      context: context,
                      applicationName: AppStrings.appName,
                      applicationVersion: '1.0.0',
                      applicationLegalese: AppStrings.offlineBadge,
                    );
                  },
                  icon: const Icon(Icons.description_outlined, size: 18),
                  label: const Text('تراخيص المكتبات'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () async {
                    final opened = await actionsClient.reportError(
                      subject: 'بلاغ خطأ أو ملاحظة — تطبيق نور',
                      body: 'صف الخطأ أو الملاحظة هنا مع ذكر رقم الآية أو الذكر:',
                    );
                    if (context.mounted && !opened) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم نسخ قالب البلاغ إلى الحافظة'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: const Text('الإبلاغ عن خطأ'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SourceEntry {
  const _SourceEntry({
    required this.title,
    required this.authority,
    required this.license,
    required this.description,
  });

  final String title;
  final String authority;
  final String license;
  final String description;
}
