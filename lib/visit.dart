class Visit {
  const Visit({
    required this.id,
    required this.shopName,
    required this.outcome,
    required this.note,
    required this.photoPath,
    required this.createdAt,
    required this.syncStatus,
    this.syncError,
  });

  final String id;
  final String shopName;
  final String outcome;
  final String note;
  final String photoPath;
  final DateTime createdAt;
  final String syncStatus; // pending | synced | failed
  final String? syncError;

  Visit copyWith({String? syncStatus, String? syncError}) => Visit(
        id: id,
        shopName: shopName,
        outcome: outcome,
        note: note,
        photoPath: photoPath,
        createdAt: createdAt,
        syncStatus: syncStatus ?? this.syncStatus,
        syncError: syncError,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'shop_name': shopName,
        'outcome': outcome,
        'note': note,
        'photo_path': photoPath,
        'created_at': createdAt.toIso8601String(),
        'sync_status': syncStatus,
        'sync_error': syncError,
      };

  factory Visit.fromMap(Map<String, Object?> map) => Visit(
        id: map['id']! as String,
        shopName: map['shop_name']! as String,
        outcome: map['outcome']! as String,
        note: map['note'] as String? ?? '',
        photoPath: map['photo_path']! as String,
        createdAt: DateTime.parse(map['created_at']! as String),
        syncStatus: map['sync_status']! as String,
        syncError: map['sync_error'] as String?,
      );
}
