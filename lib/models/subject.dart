import 'model_utils.dart';

/// Predmet (tabela SUBJECT v ER diagramu).
///
/// Odstopanje od ER diagrama: dodano je neobvezno polje [description],
/// ker ga zahteva naloga #7 (urejanje imena in opisa predmeta).
class Subject {
  final String id;
  final String userId;
  final String name;
  final String? description;

  /// Barva kot ARGB število, npr. 0xFF7A9E7E.
  final int color;
  final bool archived;
  final DateTime createdAt;

  /// Čas zadnje spremembe; po njem sinhronizacija (#21) ugotovi,
  /// katera različica zapisa je novejša.
  final DateTime updatedAt;

  /// Mehko brisanje: zapis ostane v bazi, dokler brisanje ni
  /// sinhronizirano s Firestore.
  final bool deleted;

  const Subject({
    required this.id,
    required this.userId,
    required this.name,
    this.description,
    required this.color,
    this.archived = false,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
  });

  Subject copyWith({
    String? name,
    String? description,
    bool clearDescription = false,
    int? color,
    bool? archived,
    DateTime? updatedAt,
    bool? deleted,
  }) => Subject(
    id: id,
    userId: userId,
    name: name ?? this.name,
    description: clearDescription ? null : description ?? this.description,
    color: color ?? this.color,
    archived: archived ?? this.archived,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'user_id': userId,
    'name': name,
    'description': description,
    'color': color,
    'archived': encodeBool(archived),
    'created_at': encodeDate(createdAt),
    'updated_at': encodeDate(updatedAt),
    'deleted': encodeBool(deleted),
  };

  factory Subject.fromMap(Map<String, Object?> map) => Subject(
    id: requireField<String>(map, 'id'),
    userId: requireField<String>(map, 'user_id'),
    name: requireField<String>(map, 'name'),
    description: map['description'] as String?,
    color: requireField<int>(map, 'color'),
    archived: decodeBool(map['archived'], 'archived'),
    createdAt: decodeDate(map['created_at'], 'created_at'),
    updatedAt: decodeDate(map['updated_at'], 'updated_at'),
    deleted: decodeBool(map['deleted'], 'deleted'),
  );
}
