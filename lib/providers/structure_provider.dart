import 'package:flutter/foundation.dart';
import '../data/repositories/structure_repository.dart';
import '../data/models/subject.dart';
import '../core/constants/academic_structure.dart';
import '../core/errors/app_failure.dart';

/// Subjects plus the selected track, year and semester, shared by pickers.
class StructureProvider extends ChangeNotifier {
  final StructureRepository _repository;

  StructureProvider({StructureRepository? repository})
      : _repository = repository ?? StructureRepository();

  ProgramType? _selectedTrack;
  int? _selectedYear;
  int? _selectedSemester;
  AppFailure? _lastError;
  bool _isSubmitting = false;

  ProgramType? get selectedTrack => _selectedTrack;
  int? get selectedYear => _selectedYear;
  int? get selectedSemester => _selectedSemester;
  AppFailure? get lastError => _lastError;
  bool get isSubmitting => _isSubmitting;

  /// Years for the selected track.
  List<int> get availableYears {
    final track = _selectedTrack;
    if (track == null) return [];
    return kTrackDefinitions[track]!.semestersPerYear.keys.toList()..sort();
  }

  /// Semesters for the selected track and year.
  List<int> get availableSemesters {
    final track = _selectedTrack;
    final year = _selectedYear;
    if (track == null || year == null) return [];
    final count = kTrackDefinitions[track]!.semestersPerYear[year];
    if (count == null) return [];
    return List.generate(count, (i) => i + 1);
  }

  void selectTrack(ProgramType? track) {
    _selectedTrack = track;
    // New track: reset year and semester.
    _selectedYear = null;
    _selectedSemester = null;
    notifyListeners();
  }

  void selectYear(int? year) {
    _selectedYear = year;
    _selectedSemester = null; // same reasoning as selectTrack above
    notifyListeners();
  }

  void selectSemester(int? semester) {
    _selectedSemester = semester;
    notifyListeners();
  }

  void resetSelection() {
    _selectedTrack = null;
    _selectedYear = null;
    _selectedSemester = null;
    notifyListeners();
  }

  Stream<List<Subject>> watchSubjectsForTrack(ProgramType track) {
    return _repository.watchSubjectsForTrack(track);
  }

  Stream<List<Subject>> watchAllSubjects() => _repository.watchAllSubjects();

  Future<void> createSubject(String name) async {
    if (_selectedTrack == null ||
        _selectedYear == null ||
        _selectedSemester == null) {
      _lastError = const UnknownFailure(
        'Select a track, year, and semester before creating a subject.',
      );
      notifyListeners();
      return;
    }

    _isSubmitting = true;
    _lastError = null;
    notifyListeners();

    try {
      await _repository.createSubject(
        name: name,
        programType: _selectedTrack!,
        year: _selectedYear!,
        semester: _selectedSemester!,
      );
    } on AppFailure catch (e) {
      _lastError = e;
      rethrow;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }
}
