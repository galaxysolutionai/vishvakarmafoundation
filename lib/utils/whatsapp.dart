import 'dart:io';

import 'package:flutter/material.dart';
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

/// Wait until the slip (logo, signature, layout) has painted.
Future<void> waitForSlipReady() async {
  await WidgetsBinding.instance.endOfFrame;
  await Future<void>.delayed(const Duration(milliseconds: 350));
  await WidgetsBinding.instance.endOfFrame;
}

/// Confirms the PNG exists and is fully written before WhatsApp opens.
Future<void> assertShareFileReady(File file) async {
  for (var i = 0; i < 8; i++) {
    if (await file.exists()) {
      final len = await file.length();
      if (len > 100) return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 80));
  }
  throw Exception('Receipt image is not ready yet. Try again.');
}

class WhatsappPreparingOverlay extends StatelessWidget {
  const WhatsappPreparingOverlay({super.key, this.label = 'Preparing receipt…'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: AbsorbPointer(
        child: ColoredBox(
          color: const Color(0x99000000),
          child: Center(
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2.6),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'WhatsApp will open after the slip is ready.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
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

  final installed = await WhatsAppShare.isInstalled() ||
      await WhatsAppShare.isInstalled(target: WhatsAppTarget.business);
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