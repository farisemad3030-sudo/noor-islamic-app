import 'package:flutter/services.dart';

/// Native platform helper for sharing Arabic text and opening error reports.
class NoorActionsClient {
  const NoorActionsClient();

  static const _channel = MethodChannel('app/noor_actions');

  Future<void> shareText({
    required String subject,
    required String text,
  }) async {
    try {
      final launched = await _channel.invokeMethod<bool>('shareText', {
        'subject': subject,
        'text': text,
      });
      if (launched == true) return;
    } on MissingPluginException {
      // Fall through to clipboard fallback in tests/desktop
    } on PlatformException {
      // Fall through to clipboard
    }
    await Clipboard.setData(ClipboardData(text: text));
  }

  /// Attempts to open an email draft with [subject] and [body].
  /// Returns true if a mail app opened; false if copied to clipboard instead.
  Future<bool> reportError({
    required String subject,
    required String body,
  }) async {
    await Clipboard.setData(ClipboardData(text: '$subject\n\n$body'));
    try {
      final launched = await _channel.invokeMethod<bool>('reportError', {
        'subject': subject,
        'body': body,
      });
      return launched ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> setKeepScreenOn(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>('setKeepScreenOn', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // No-op in headless widget tests.
    } on PlatformException {
      // Best-effort only.
    }
  }
}
