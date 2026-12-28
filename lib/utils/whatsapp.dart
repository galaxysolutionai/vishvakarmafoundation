/// Digits only; India 10-digit numbers get country code 91.
String normalizeWhatsappPhone(String raw) {
  var digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return '';
  if (digits.startsWith('0')) {
    digits = digits.replaceFirst(RegExp(r'^0+'), '');
  }
  if (digits.length == 10) {
    digits = '91$digits';
  }
  return digits;
}

bool looksLikeWhatsappPhone(String raw) {
  final n = normalizeWhatsappPhone(raw);
  return n.length >= 11 && n.length <= 15;
}
