import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/l10n/app_strings.dart';
import 'core/router.dart';
import 'core/storage/theme_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/update/app_update_dialog.dart';
import 'core/update/app_update_service.dart';
import 'features/azkar/azkar_providers.dart';
import 'features/extras/widget_bridge.dart';
import 'features/prayer/prayer_providers.dart';

class NoorApp extends ConsumerStatefulWidget {
  const NoorApp({super.key});

  @override
  ConsumerState<NoorApp> createState() => _NoorAppState();
}

class _NoorAppState extends ConsumerState<NoorApp> with WidgetsBindingObserver {
  static const _widgetBridge = WidgetBridgeClient();
  bool _syncedWidgetAzkar = false;
  bool _checkedAppUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPendingWidgetRoute();
      unawaited(_syncVerifiedWidgetAzkarOnce());
      unawaited(_checkAppUpdateOnStartup());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPendingWidgetRoute();
      unawaited(ref.read(prayedTrackerProvider.notifier).syncFromNative());
    }
  }

  Future<void> _syncVerifiedWidgetAzkarOnce() async {
    if (_syncedWidgetAzkar) return;
    _syncedWidgetAzkar = true;
    try {
      final dataset = await ref.read(azkarDatasetProvider.future);
      await _widgetBridge.syncAzkarPools(buildVerifiedAzkarWidgetPools(dataset));
    } catch (_) {
      // Best-effort startup widget pool sync
    }
  }

  Future<void> _checkPendingWidgetRoute() async {
    final route = await _widgetBridge.consumeLaunchRoute();
    if (!mounted || route == null || route.isEmpty) return;
    ref.read(routerProvider).push(route);
  }

  Future<void> _checkAppUpdateOnStartup() async {
    if (_checkedAppUpdate) return;
    _checkedAppUpdate = true;
    // Never hit GitHub API during automated widget/unit tests.
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final service = ref.read(appUpdateServiceProvider);
      final result = await service.checkForUpdate(force: false);
      if (!mounted ||
          result.status != AppUpdateStatus.updateAvailable ||
          result.release == null) {
        return;
      }
      final release = result.release!;
      if (!service.hasAlreadyNotifiedTag(release.tagName)) {
        await ref.read(appUpdateBridgeProvider).showUpdateNotification(
              version: release.version,
              notes: release.releaseNotes,
            );
        await service.markTagNotified(release.tagName);
      }
      final navContext = rootNavigatorKey.currentContext;
      if (navContext != null && navContext.mounted) {
        await showAppUpdateDialog(
          navContext,
          ref,
          release,
          currentVersion: result.currentVersion,
        );
      }
    } catch (_) {
      // Best-effort background update check; never disturb offline startup.
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
