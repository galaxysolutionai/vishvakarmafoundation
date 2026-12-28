class Receipt {
  Receipt({
    required this.id,
    required this.receiptNo,
    required this.receiptNoNum,
    required this.date,
    required this.name,
    required this.village,
    required this.amount,
    required this.amountWords,
    required this.payMode,
    required this.cheque,
    this.whatsapp = '',
    required this.createdBy,
    required this.createdByEmail,
    this.createdByName = '',
    required this.createdAt,
    this.signatureNo = 0,
    this.signatureEmail = '',
    this.signatureBase64 = '',
  });

  final String id;
  final String receiptNo;
  final int receiptNoNum;
  final String date;
  final String name;
  final String village;
  final double amount;
  final String amountWords;
  final String payMode;
  final String cheque;
  final String whatsapp;
  final String createdBy;
  final String createdByEmail;
  final String createdByName;
  final String createdAt;
  /// Locked signature number used on this slip (1, 2, 3…). 0 = legacy / none.
  final int signatureNo;
  final String signatureEmail;
  /// Snapshot of the Sig # image saved with the receipt (no re-fetch needed).
  final String signatureBase64;

  String get creatorLabel =>
      createdByName.trim().isNotEmpty ? createdByName.trim() : createdByEmail;

  Receipt copyWith({
    String? name,
    String? village,
    double? amount,
    String? amountWords,
    String? payMode,
    String? cheque,
    String? whatsapp,
  }) {
    return Receipt(
      id: id,
      receiptNo: receiptNo,
      receiptNoNum: receiptNoNum,
      date: date,
      name: name ?? this.name,
      village: village ?? this.village,
      amount: amount ?? this.amount,
      amountWords: amountWords ?? this.amountWords,
      payMode: payMode ?? this.payMode,
      cheque: cheque ?? this.cheque,
      whatsapp: whatsapp ?? this.whatsapp,
      createdBy: createdBy,
      createdByEmail: createdByEmail,
      createdByName: createdByName,
      createdAt: createdAt,
      signatureNo: signatureNo,
      signatureEmail: signatureEmail,
      signatureBase64: signatureBase64,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'receiptNo': receiptNo,
        'receiptNoNum': receiptNoNum,
        'date': date,
        'name': name,
        'village': village,
        'amount': amount,
        'amountWords': amountWords,
        'payMode': payMode,
        'cheque': cheque,
        'whatsapp': whatsapp,
        'createdBy': createdBy,
        'createdByEmail': createdByEmail,
        'createdByName': createdByName,
        'createdAt': createdAt,
        'signatureNo': signatureNo,
        'signatureEmail': signatureEmail,
        'signatureBase64': signatureBase64,
      };

  factory Receipt.fromJson(Map<String, dynamic> json) {
    final createdRaw = json['createdAt'];
    String createdAt = '';
    if (createdRaw is String) {
      createdAt = createdRaw;
    } else if (createdRaw != null) {
      createdAt = createdRaw.toString();
    }

    return Receipt(
      id: json['id'] as String? ?? '',
      receiptNo: json['receiptNo'] as String? ?? '',
      receiptNoNum: (json['receiptNoNum'] as num?)?.toInt() ?? 0,
      date: json['date'] as String? ?? '',
      name: json['name'] as String? ?? '',
      village: json['village'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      amountWords: json['amountWords'] as String? ?? '',
      payMode: json['payMode'] as String? ?? 'રોકડા',
      cheque: json['cheque'] as String? ?? '',
      whatsapp: json['whatsapp'] as String? ?? '',
      createdBy: json['createdBy'] as String? ?? '',
      createdByEmail: json['createdByEmail'] as String? ?? '',
      createdByName: json['createdByName'] as String? ?? '',
      createdAt: createdAt,
      signatureNo: (json['signatureNo'] as num?)?.toInt() ?? 0,
      signatureEmail: json['signatureEmail'] as String? ?? '',
      signatureBase64: json['signatureBase64'] as String? ?? '',
    );
  }
}
