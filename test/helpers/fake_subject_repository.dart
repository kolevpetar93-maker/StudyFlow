import 'package:studyflow/models/models.dart';
import 'package:studyflow/services/database/data_exception.dart';
import 'package:studyflow/services/database/subject_repository.dart';

/// Predmeti v pomnilniku za widget teste. Posnema pravila prave
/// SubjectRepository (obrezano ime, unikatno ime ne glede na velike črke,
/// arhiviranje, brisanje), ki so z bazo preverjena v database_test.dart.
class FakeSubjectRepository implements SubjectRepository {
  final List<Subject> subjects = [];
  final Map<String, int> counts = {};
  var _nextId = 0;
  final _now = DateTime.utc(2026, 12, 14);

  @override
  Future<List<Subject>> getSubjects(
    String userId, {
    bool includeArchived = false,
  }) async {
    final list = [
      for (final s in subjects)
        if (s.userId == userId && (includeArchived || !s.archived)) s,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  @override
  Future<Subject?> getById(String id) async {
    for (final s in subjects) {
      if (s.id == id) return s;
    }
    return null;
  }

  String _check(String name, {String? exceptId}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Ime predmeta je obvezno.');
    }
    if (subjects.any(
      (s) => s.id != exceptId && s.name.toLowerCase() == trimmed.toLowerCase(),
    )) {
      throw DuplicateNameException(trimmed);
    }
    return trimmed;
  }

  @override
  Future<Subject> create({
    required String userId,
    required String name,
    String? description,
    required int color,
  }) async {
    final desc = description?.trim();
    final subject = Subject(
      id: 's${_nextId++}',
      userId: userId,
      name: _check(name),
      description: desc == null || desc.isEmpty ? null : desc,
      color: color,
      createdAt: _now,
      updatedAt: _now,
    );
    subjects.add(subject);
    return subject;
  }

  @override
  Future<Subject> update(Subject subject) async {
    final updated = subject.copyWith(
      name: _check(subject.name, exceptId: subject.id),
    );
    final i = subjects.indexWhere((s) => s.id == subject.id);
    if (i < 0) throw const NotFoundException('Predmet');
    subjects[i] = updated;
    return updated;
  }

  @override
  Future<void> setArchived(String id, bool archived) async {
    final i = subjects.indexWhere((s) => s.id == id);
    if (i < 0) throw const NotFoundException('Predmet');
    subjects[i] = subjects[i].copyWith(archived: archived);
  }

  @override
  Future<void> delete(String id) async {
    final before = subjects.length;
    subjects.removeWhere((s) => s.id == id);
    if (subjects.length == before) throw const NotFoundException('Predmet');
  }

  @override
  Future<Map<String, int>> taskCounts(String userId) async => {
    for (final s in subjects) s.id: counts[s.id] ?? 0,
  };
}
