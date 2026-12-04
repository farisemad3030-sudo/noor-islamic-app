import 'package:flutter/services.dart';

/// Native platform helper for sharing Arabic text and opening error reports.
class NoorActionsClient {
  const NoorActionsClient();

  static const _channel = MethodChannel('app/noor_actions');
  static const supportEmail = 'FarisEmad2019@gmail.com';
  static const supportWhatsAppDigits = '201020933516';
  static const supportWhatsAppDisplay = '+20 102 093 3516';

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

  /// Attempts to open an email draft addressed to [email] with [subject] and [body].
  /// Returns true if a mail app opened; false if copied to clipboard instead.
  Future<bool> reportError({
    required String subject,
    required String body,
    String email = supportEmail,
  }) async {
    await Clipboard.setData(ClipboardData(text: '$subject\n\n$body'));
    try {
      final launched = await _channel.invokeMethod<bool>('reportError', {
        'email': email,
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

  /// Opens WhatsApp chat to [phone] with a pre-filled error report [message].
  /// Copies [message] to clipboard as fallback and returns true if launched.
  Future<bool> reportErrorWhatsApp({
    required String message,
    String phone = supportWhatsAppDigits,
  }) async {
    await Clipboard.setData(ClipboardData(text: message));
    try {
      final launched = await _channel.invokeMethod<bool>('reportErrorWhatsApp', {
        'phone': phone,
        'message': message,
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

  /// Returns geomagnetic declination in degrees (East positive, West negative)
  /// from Android's `GeomagneticField` so Magnetic North headings can be corrected
  /// to True North for accurate Qibla alignment worldwide.
  Future<double> getMagneticDeclination({
    required double latitude,
    required double longitude,
    double altitudeMeters = 0.0,
  }) async {
    try {
      final value = await _channel.invokeMethod<num>('getMagneticDeclination', {
        'lat': latitude,
        'lng': longitude,
        'alt': altitudeMeters,
      });
      return value?.toDouble() ?? 0.0;
    } on MissingPluginException {
      return 0.0;
    } on PlatformException {
      return 0.0;
    }
  }
}
