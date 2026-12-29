import 'dart:io';

import 'package:flutter/services.dart';
import 'package:whatsapp_share_plus/whatsapp_share_plus.dart';

const _whatsappShareChannel = MethodChannel('vishvakarma/whatsapp_receipt');

/// Digits-only international form for WhatsApp (e.g. `919876543210`).
/// Adds India `91` when the user enters a 10-digit mobile without country code.
String normalizeWhatsappPhone(String raw) {
  var digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return '';

  if (digits.startsWith('00') && digits.length - 2 >= WhatsAppPhoneNumber.minDigits) {
    digits = digits.substring(2);
  }

  while (digits.length > 10 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }

  if (digits.length == 10 && RegExp(r'^[6-9]\d{9}$').hasMatch(digits)) {
    digits = '91$digits';
  }

  try {
    return WhatsAppPhoneNumber.parse(digits);
  } catch (_) {
  }

  try {
    return WhatsAppPhoneNumber.parse(raw);
  } catch (_) {
    return '';
  }
}

bool looksLikeWhatsappPhone(String raw) {
  return normalizeWhatsappPhone(raw).isNotEmpty;
}

/// Shares [path] to WhatsApp (with [phoneRaw] when set).
Future<void> shareImageOnWhatsapp({
  required String text,
  required String imagePath,
  String? phoneRaw,
}) async {
  final trimmed = phoneRaw?.trim() ?? '';
  final phone =
      trimmed.isEmpty ? null : normalizeWhatsappPhone(trimmed);

  if (trimmed.isNotEmpty && (phone == null || phone.isEmpty)) {
    throw Exception('Enter a valid WhatsApp number.');
  }

  final installed = await WhatsAppShare.isInstalled();
  if (!installed) {
    throw Exception('WhatsApp is not installed.');
  }

  if (Platform.isAndroid && phone != null && phone.isNotEmpty) {
    try {
      await _whatsappShareChannel.invokeMethod<void>('shareReceipt', {
        'phone': phone,
        'path': imagePath,
        'text': text,
      });
      return;
    } on MissingPluginException {
      // Fall through to plugin share.
    } on PlatformException catch (e) {
      throw Exception(e.message ?? 'Could not open WhatsApp.');
    }
  }

  await WhatsAppShare.share(
    text: text,
    phone: phone,
    files: [ShareFile.fromPath(imagePath)],
  );
}