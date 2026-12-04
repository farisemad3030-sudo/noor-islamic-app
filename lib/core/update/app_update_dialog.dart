import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app_update_service.dart';

Future<void> showAppUpdateDialog(
  BuildContext context,
  WidgetRef ref,
  AppReleaseInfo release, {
  String? currentVersion,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _AppUpdateDialog(
      release: release,
      currentVersion: currentVersion,
    ),
  );
}

enum _InstallPhase {
  idle,
  downloading,
  needsPermission,
  launchingInstaller,
  error,
}

class _AppUpdateDialog extends ConsumerStatefulWidget {
  const _AppUpdateDialog({
    required this.release,
    this.currentVersion,
  });

  final AppReleaseInfo release;
  final String? currentVersion;

  @override
  ConsumerState<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends ConsumerState<_AppUpdateDialog> {
  _InstallPhase _phase = _InstallPhase.idle;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  bool _cancelled = false;
  File? _downloadedApk;
  String? _errorText;

  double? get _progress {
    if (_totalBytes <= 0) return null;
    return (_receivedBytes / _totalBytes).clamp(0.0, 1.0);
  }

  String _formatMb(int bytes) {
    final mb = bytes / (1024 * 1024);
    return mb.toStringAsFixed(1);
  }

  Future<void> _startDownloadAndInstall() async {
    setState(() {
      _phase = _InstallPhase.downloading;
      _receivedBytes = 0;
      _totalBytes = widget.release.apkBytes;
      _cancelled = false;
      _errorText = null;
    });

    final service = ref.read(appUpdateServiceProvider);
    try {
      final file = await service.downloadApk(
        widget.release,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            if (total > 0) _totalBytes = total;
          });
        },
        isCancelled: () => _cancelled,
      );

      if (!mounted) return;
      if (file == null || _cancelled) {
        setState(() => _phase = _InstallPhase.idle);
        return;
      }

      _downloadedApk = file;
      await _proceedToInstall();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _InstallPhase.error;
        _errorText = 'تعذّر تحميل التحديث. تأكد من اتصالك بالإنترنت وحاول مجدداً.\n($e)';
      });
    }
  }

  Future<void> _proceedToInstall() async {
    final apk = _downloadedApk;
    if (apk == null) return;
    final bridge = ref.read(appUpdateBridgeProvider);

    final allowed = await bridge.canInstallPackages();
    if (!mounted) return;
    if (!allowed) {
      setState(() => _phase = _InstallPhase.needsPermission);
      return;
    }

    setState(() => _phase = _InstallPhase.launchingInstaller);
    final launched = await bridge.installApk(apk.path);
    if (!mounted) return;
    if (launched) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _phase = _InstallPhase.error;
        _errorText = 'تعذّر فتح مثبّت أندرويد تلقائياً. حاول مرة أخرى.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final release = widget.release;
    final notes = release.releaseNotes.isEmpty
        ? 'تحسينات في الأداء وإصلاحات جديدة لتطبيق نور.'
        : release.releaseNotes;

    return PopScope(
      canPop: _phase != _InstallPhase.downloading,
      child: AlertDialog(
        icon: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.system_update_rounded,
            color: theme.colorScheme.onPrimaryContainer,
            size: 26,
          ),
        ),
        title: const Text(
          'تحديث جديد متاح',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (widget.currentVersion != null)
                    Chip(
                      label: Text(
                        'الحالي: v${widget.currentVersion}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  Chip(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    label: Text(
                      'الجديد: v${release.version}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  if (release.apkBytes > 0)
                    Chip(
                      label: Text(
                        '${release.apkSizeMb.toStringAsFixed(1)} MB',
                        style: const TextStyle(fontSize: 12),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ما الجديد في هذا الإصدار:',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      notes,
                      style: const TextStyle(fontSize: 13, height: 1.5),
                    ),
                  ],
                ),
              ),
              if (_phase == _InstallPhase.downloading) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(value: _progress),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _progress != null
                          ? 'جارٍ التحميل... ${(_progress! * 100).round()}%'
                          : 'جارٍ التحميل...',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _totalBytes > 0
                          ? '${_formatMb(_receivedBytes)} / ${_formatMb(_totalBytes)} MB'
                          : '${_formatMb(_receivedBytes)} MB',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
              if (_phase == _InstallPhase.needsPermission) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.tertiaryContainer
                        .withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'تم تحميل التحديث بنجاح! يرجى تفعيل إذن «تثبيت التطبيقات من هذا المصدر» لتطبيق نور، ثم الرجوع والضغط على «متابعة التثبيت».',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: theme.colorScheme.onTertiaryContainer,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
              if (_phase == _InstallPhase.launchingInstaller) ...[
                const SizedBox(height: 14),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 10),
                    Text('جارٍ فتح شاشة التثبيت...'),
                  ],
                ),
              ],
              if (_phase == _InstallPhase.error && _errorText != null) ...[
                const SizedBox(height: 14),
                Text(
                  _errorText!,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: _buildActions(context),
      ),
    );
  }

  List<Widget> _buildActions(BuildContext context) {
    switch (_phase) {
      case _InstallPhase.idle:
      case _InstallPhase.error:
        return [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('لاحقاً'),
          ),
          FilledButton.icon(
            onPressed: _startDownloadAndInstall,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(
              _phase == _InstallPhase.error
                  ? 'إعادة المحاولة'
                  : 'تحميل وتثبيت الآن',
            ),
          ),
        ];
      case _InstallPhase.downloading:
        return [
          TextButton(
            onPressed: () {
              setState(() => _cancelled = true);
            },
            child: const Text('إلغاء التحميل'),
          ),
        ];
      case _InstallPhase.needsPermission:
        return [
          TextButton(
            onPressed: () async {
              await ref
                  .read(appUpdateBridgeProvider)
                  .openInstallPermissionSettings();
            },
            child: const Text('فتح الإعدادات'),
          ),
          FilledButton.icon(
            onPressed: _proceedToInstall,
            icon: const Icon(Icons.install_mobile_rounded, size: 18),
            label: const Text('متابعة التثبيت'),
          ),
        ];
      case _InstallPhase.launchingInstaller:
        return const [];
    }
  }
}
