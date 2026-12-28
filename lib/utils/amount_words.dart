/// Proper Gujarati number words (cheque / slip style).
const _upto99 = <String>[
  '',
  'એક',
  'બે',
  'ત્રણ',
  'ચાર',
  'પાંચ',
  'છ',
  'સાત',
  'આઠ',
  'નવ',
  'દસ',
  'અગિયાર',
  'બાર',
  'તેર',
  'ચૌદ',
  'પંદર',
  'સોળ',
  'સત્તર',
  'અઢાર',
  'ઓગણીસ',
  'વીસ',
  'એકવીસ',
  'બાવીસ',
  'ત્રેવીસ',
  'ચોવીસ',
  'પચ્ચીસ',
  'છવ્વીસ',
  'સત્તાવીસ',
  'અઠ્ઠાવીસ',
  'ઓગણત્રીસ',
  'ત્રીસ',
  'એકત્રીસ',
  'બત્રીસ',
  'તેત્રીસ',
  'ચોત્રીસ',
  'પાંત્રીસ',
  'છત્રીસ',
  'સડત્રીસ',
  'અડત્રીસ',
  'ઓગણચાલીસ',
  'ચાલીસ',
  'એકતાલીસ',
  'બેતાલીસ',
  'ત્રેતાલીસ',
  'ચુમ્માલીસ',
  'પિસ્તાલીસ',
  'છેતાલીસ',
  'સુડતાલીસ',
  'અડતાલીસ',
  'ઓગણપચાસ',
  'પચાસ',
  'એકાવન',
  'બાવન',
  'ત્રેપન',
  'ચોપન',
  'પંચાવન',
  'છપ્પન',
  'સત્તાવન',
  'અઠ્ઠાવન',
  'ઓગણસાઠ',
  'સાઠ',
  'એકસઠ',
  'બાસઠ',
  'ત્રેસઠ',
  'ચોસઠ',
  'પાંસઠ',
  'છાસઠ',
  'સડસઠ',
  'અડસઠ',
  'ઓગણસિત્તેર',
  'સિત્તેર',
  'એકોતેર',
  'બોતેર',
  'તોતેર',
  'ચુમોતેર',
  'પંચોતેર',
  'છોતેર',
  'સિત્તોતેર',
  'અઠ્ઠોતેર',
  'ઓગણ્યાસી',
  'એંસી',
  'એક્યાસી',
  'બ્યાસી',
  'ત્ર્યાસી',
  'ચોર્યાસી',
  'પંચાસી',
  'છ્યાસી',
  'સિત્યાસી',
  'અઠ્યાસી',
  'નેવ્યાસી',
  'નેવું',
  'એકાણું',
  'બાણું',
  'ત્રાણું',
  'ચોરાણું',
  'પંચાણું',
  'છન્નું',
  'સત્તાણું',
  'અઠ્ઠાણું',
  'નવ્વાણું',
];

const _hundreds = <String>[
  '',
  'એકસો',
  'બસો',
  'ત્રણસો',
  'ચારસો',
  'પાંચસો',
  'છસો',
  'સાતસો',
  'આઠસો',
  'નવસો',
];

String _under100(int n) {
  if (n <= 0 || n > 99) return '';
  return _upto99[n];
}

String _under1000(int n) {
  if (n <= 0) return '';
  if (n < 100) return _under100(n);
  final h = n ~/ 100;
  final r = n % 100;
  if (r == 0) return _hundreds[h];
  return '${_hundreds[h]} ${_under100(r)}';
}

String amountToWords(num value) {
  var numValue = value.floor();
  if (numValue == 0) return 'શૂન્ય પૂરા';
  if (numValue > 999999999) return 'રકમ ખૂબ મોટી છે';

  final crore = numValue ~/ 10000000;
  numValue %= 10000000;
  final lakh = numValue ~/ 100000;
  numValue %= 100000;
  final thousand = numValue ~/ 1000;
  final rest = numValue % 1000;

  final parts = <String>[];
  if (crore > 0) parts.add('${_under100(crore)} કરોડ');
  if (lakh > 0) parts.add('${_under100(lakh)} લાખ');
  if (thousand > 0) parts.add('${_under100(thousand)} હજાર');
  if (rest > 0) parts.add(_under1000(rest));

  return '${parts.join(' ')} પૂરા';
}

String padReceiptNo(int n) => n.toString().padLeft(4, '0');

String todayFormatted() {
  final d = DateTime.now();
  final dd = d.day.toString().padLeft(2, '0');
  final mm = d.month.toString().padLeft(2, '0');
  return '$dd-$mm-${d.year}';
}

String formatInr(num n) {
  final s = n.toStringAsFixed(n.truncateToDouble() == n ? 0 : 2);
  final parts = s.split('.');
  var intPart = parts[0];
  final neg = intPart.startsWith('-');
  if (neg) intPart = intPart.substring(1);

  String grouped;
  if (intPart.length <= 3) {
    grouped = intPart;
  } else {
    final last3 = intPart.substring(intPart.length - 3);
    var rest = intPart.substring(0, intPart.length - 3);
    final chunks = <String>[];
    while (rest.length > 2) {
      chunks.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) chunks.insert(0, rest);
    grouped = '${chunks.join(',')},$last3';
  }

  final dec = parts.length > 1 ? '.${parts[1]}' : '';
  return '₹ ${neg ? '-' : ''}$grouped$dec';
}
