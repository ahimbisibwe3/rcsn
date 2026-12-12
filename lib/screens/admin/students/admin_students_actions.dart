// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member

part of 'admin_students_screen.dart';

extension _AdminStudentsActions on _AdminStudentsScreenState {
  Future<void> _createStudent() async {
    final studentNumber = _studentNumberController.text.trim();
    final name = _nameController.text.trim();

    if (studentNumber.isEmpty ||
        name.isEmpty ||
        _selectedIntake == null ||
        _selectedTrack == null ||
        _selectedYear == null ||
        _selectedSemester == null) {
      setState(() {
        _error = const UnknownFailure(
          'Choose the intake, enter the student number and name, and select '
          'track, year, and semester.',
        );
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final set = _parseSet();
      final mismatch = await StudentNumberRepository().check(studentNumber);
      if (mismatch != null) throw UnknownFailure(mismatch);
      await _repository.createStudentRecord(
        studentNumber: studentNumber,
        name: name,
        programType: _selectedTrack!,
        year: _selectedYear!,
        semester: _selectedSemester!,
        intake: _selectedIntake!.id,
        setNumber: set,
      );
      _nameController.clear();
      // The next admission to the same intake and track gets the next number.
      await _suggestNumber();
      if (mounted) {
        _scaffoldKey.currentState?.closeEndDrawer();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Registered $name.')),
        );
      }
    } on SentForApproval catch (e) {
      // Queued, not an error: clear the form so it cannot be sent twice.
      _nameController.clear();
      if (mounted) {
        _scaffoldKey.currentState?.closeEndDrawer();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _changeStatus(StudentRecord student, StudentStatus status) async {
    if (status == StudentStatus.courseTerminated) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Terminate course?'),
          content: Text(
            '${student.name} will no longer be able to access their '
            'academic data. You can set them back to active later.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(c).pop(true),
              child: const Text('Terminate'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    if (!mounted) return;
    final details = await askStatusDetails(context, student, status);
    if (details == null) return;

    try {
      if (MovementEntry.leaving(
            status: status,
            personId: student.personKey,
            studentName: student.name,
            fromNumber: student.studentNumber,
          ) !=
          null) {
        // A transfer out or a termination is written with its history line.
        await StudentReentryRepository().leave(
          student: student,
          status: status,
          transferLetter: details.transferLetter,
        );
      } else {
        await _repository.updateStudentStatus(
          studentId: student.id,
          status: status,
          transferLetter: details.transferLetter,
          leaveReason: details.leaveReason,
          leaveSemesters: details.leaveSemesters,
        );
      }
    } on SentForApproval catch (e) {
      // Queued for the Registrar, not an error.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update status: $e')),
        );
      }
    }
  }
}
