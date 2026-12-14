class Session {
  const Session({required this.role, required this.mustChangePassword});

  final String role;
  final bool mustChangePassword;
}

/// One message waiting to be sent by WhatsApp.
class QueueItem {
  const QueueItem({required this.id, required this.purpose, required this.product, required this.status, required this.createdAt, this.displayName, this.phoneMasked});

  factory QueueItem.fromJson(Map<String, dynamic> j) => QueueItem(
        id: j['id'] as int,
        purpose: j['purpose'] as String,
        product: j['product'] as String,
        status: j['status'] as String,
        displayName: j['display_name'] as String?,
        phoneMasked: j['phone_masked'] as String?,
        createdAt: serverTime(j['created_at'] as String),
      );

  final int id;
  final String purpose;
  final String product;
  final String status;
  final String? displayName;
  final String? phoneMasked;

  /// UTC.
  final DateTime createdAt;
}

/// The server sends UTC, sometimes without saying so; without a zone Dart would read it as local time.
DateTime serverTime(String value) {
  final zoned = RegExp(r'(Z|[+-]\d\d:?\d\d)$').hasMatch(value);
  return DateTime.parse(zoned ? value : '${value}Z').toUtc();
}

class Person {
  const Person({required this.id, required this.status, required this.memberships, this.displayName, this.phoneMasked});

  factory Person.fromJson(Map<String, dynamic> j) => Person(
        id: j['id'] as String,
        status: j['status'] as String,
        displayName: j['display_name'] as String?,
        phoneMasked: j['phone_masked'] as String?,
        memberships: [for (final m in j['memberships'] as List) (m['product'] as String, m['role'] as String)],
      );

  final String id;
  final String status;
  final String? displayName;
  final String? phoneMasked;
  final List<(String product, String role)> memberships;
}
