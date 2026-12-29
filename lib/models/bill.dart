class BillLineItem {
  const BillLineItem({
    required this.name,
    required this.quantity,
    required this.rupees,
  });

  final String name;
  final double quantity;
  /// Rate per unit (₹).
  final double rupees;

  double get lineTotal => quantity * rupees;

  Map<String, dynamic> toJson() => {
        'name': name,
        'quantity': quantity,
        'rupees': rupees,
      };

  factory BillLineItem.fromJson(Map<String, dynamic> json) {
    return BillLineItem(
      name: json['name'] as String? ?? '',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 0,
      rupees: (json['rupees'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Firestore field [paymentStatus]: `paid` | `unpaid`
class Bill {
  Bill({
    required this.id,
    required this.billNo,
    required this.billNoNum,
    required this.date,
    required this.items,
    required this.total,
    required this.createdBy,
    required this.createdByEmail,
    this.createdByName = '',
    required this.createdAt,
    this.paymentStatus = 'unpaid',
  });

  final String id;
  final String billNo;
  final int billNoNum;
  final String date;
  final List<BillLineItem> items;
  final double total;
  final String createdBy;
  final String createdByEmail;
  final String createdByName;
  final String createdAt;
  final String paymentStatus;

  bool get isPaid => paymentStatus == 'paid';
  bool get isUnpaid => !isPaid;

  String get paymentLabel => isPaid ? 'Paid' : 'Unpaid';

  String get creatorLabel =>
      createdByName.trim().isNotEmpty ? createdByName.trim() : createdByEmail;

  Bill copyWith({
    List<BillLineItem>? items,
    double? total,
    String? paymentStatus,
  }) {
    return Bill(
      id: id,
      billNo: billNo,
      billNoNum: billNoNum,
      date: date,
      items: items ?? this.items,
      total: total ?? this.total,
      createdBy: createdBy,
      createdByEmail: createdByEmail,
      createdByName: createdByName,
      createdAt: createdAt,
      paymentStatus: paymentStatus ?? this.paymentStatus,
    );
  }

  Map<String, dynamic> toJson() => {
        'billNo': billNo,
        'billNoNum': billNoNum,
        'date': date,
        'items': items.map((e) => e.toJson()).toList(),
        'total': total,
        'createdBy': createdBy,
        'createdByEmail': createdByEmail,
        'createdByName': createdByName,
        'createdAt': createdAt,
        'paymentStatus': paymentStatus,
      };

  factory Bill.fromJson(Map<String, dynamic> json) {
    final itemsRaw = json['items'];
    final items = <BillLineItem>[];
    if (itemsRaw is List) {
      for (final e in itemsRaw) {
        if (e is Map) {
          items.add(
            BillLineItem.fromJson(Map<String, dynamic>.from(e)),
          );
        }
      }
    }

    final createdRaw = json['createdAt'];
    String createdAt = '';
    if (createdRaw is String) {
      createdAt = createdRaw;
    } else if (createdRaw != null) {
      createdAt = createdRaw.toString();
    }

    final statusRaw =
        (json['paymentStatus'] as String? ?? 'unpaid').toLowerCase();
    final paymentStatus = statusRaw == 'paid' ? 'paid' : 'unpaid';

    return Bill(
      id: json['id'] as String? ?? '',
      billNo: json['billNo'] as String? ?? '',
      billNoNum: (json['billNoNum'] as num?)?.toInt() ?? 0,
      date: json['date'] as String? ?? '',
      items: items,
      total: (json['total'] as num?)?.toDouble() ?? 0,
      createdBy: json['createdBy'] as String? ?? '',
      createdByEmail: json['createdByEmail'] as String? ?? '',
      createdByName: json['createdByName'] as String? ?? '',
      createdAt: createdAt,
      paymentStatus: paymentStatus,
    );
  }
}