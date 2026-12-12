part of 'staff_repository.dart';

extension StaffCreation on StaffRepository {
  /// Creates staff with a random password and emails a reset link. The
  /// Leading Director invites the Directors, the Principal and the Deputy;
  /// the Principal adds only the Registrar and Bursar. Everyone else applies
  /// for themselves and is approved (StaffApplicationRepository). Returns the
  /// new person's uid.
  Future<String> createStaff({
    required String name,
    required String email,
    required String phone,
    required UserRole role,
    bool asLeadingDirector = false,
  }) async {
    await ConnectivityGuard.requireOnline();
    final phoneError = validatePhone(phone);
    if (phoneError != null) throw StaffManagementFailure(phoneError);
    // The Leading Director invites Directors, the Principal and the Deputy;
    // the Principal adds the Registrar and Bursar.
    final creatable = asLeadingDirector
        ? const [
            UserRole.director,
            UserRole.principal,
            UserRole.deputyPrincipal,
          ]
        : const [UserRole.registrar, UserRole.bursar];
    if (!creatable.contains(role)) {
      throw const StaffManagementFailure(
        'That position cannot be added here. Other staff register '
        'themselves and are approved under Applications.',
      );
    }
    if (!asLeadingDirector && _auth.currentUser != null) {
      // The rules allow only the Principal; say so before trying.
      final me = await _staff.doc(_auth.currentUser!.uid).get();
      if (me.data()?['role'] != UserRole.principal.name) {
        throw const StaffManagementFailure(
          'Only the Principal adds the Registrar and Bursar.',
        );
      }
    }
    final creatorUid = _auth.currentUser?.uid;
    if (creatorUid == null) {
      throw const UnauthorizedActionFailure('Please sign in again.');
    }

    // One Deputy only; rules can't count.
    if (role == UserRole.deputyPrincipal) {
      try {
        final existing = await _staff
            .where('role', isEqualTo: UserRole.deputyPrincipal.name)
            .where('status', isEqualTo: 'active')
            .limit(1)
            .get();
        if (existing.docs.isNotEmpty) {
          throw const StaffManagementFailure(
            'There is already a Deputy Principal. The Directors must '
            'terminate them first to appoint a new one.',
          );
        }
      } catch (e) {
        throw _mapWriteError(e);
      }
    }

    // One Principal only.
    if (role == UserRole.principal) {
      try {
        final existing = await _staff
            .where('role', isEqualTo: UserRole.principal.name)
            .limit(1)
            .get();
        if (existing.docs.isNotEmpty) {
          throw const StaffManagementFailure('There is already a Principal.');
        }
      } catch (e) {
        throw _mapWriteError(e);
      }
    }

    final secondary = FirebaseAuth.instanceFor(app: await _secondaryApp());
    try {
      final UserCredential credential;
      try {
        credential = await secondary.createUserWithEmailAndPassword(
          email: email,
          password: _randomPassword(),
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          throw const StaffManagementFailure(
            'An account with that email already exists.',
          );
        }
        if (e.code == 'invalid-email') {
          throw const StaffManagementFailure('Enter a valid email address.');
        }
        throw StaffManagementFailure(
          e.message ?? 'Could not create the account.',
        );
      }

      final newUser = credential.user!;
      try {
        final record = <String, dynamic>{
          'name': name,
          'email': email,
          'phone': phone.trim(),
          'role': role.name,
          if (role == UserRole.director) 'leading': false,
          'status': 'active',
          'createdAt': FieldValue.serverTimestamp(),
          'createdBy': creatorUid,
        };
        if (role == UserRole.director) {
          // The record and its roster entry go together.
          await PrincipalActionRepository(firestore: _firestore, auth: _auth)
              .syncRoster();
          final batch = _firestore.batch()
            ..set(_staff.doc(newUser.uid), record)
            ..update(_firestore.collection('director_roster').doc('current'), {
              'uids': FieldValue.arrayUnion([newUser.uid]),
            });
          await batch.commit();
        } else {
          await _staff.doc(newUser.uid).set(record);
        }
      } catch (e) {
        // Do not leave a login with no staff record behind.
        await newUser.delete().catchError((_) {});
        throw _mapWriteError(e);
      }

      try {
        await secondary.sendPasswordResetEmail(email: email);
      } on FirebaseAuthException catch (e) {
        throw StaffManagementFailure(
          'The account was created, but the invite email could not be sent '
          '(${e.message ?? e.code}). Use "Resend invite" on the staff list.',
        );
      }
      return newUser.uid;
    } finally {
      await secondary.signOut();
    }
  }

  Future<FirebaseApp> _secondaryApp() async {
    for (final app in Firebase.apps) {
      if (app.name == StaffRepository._secondaryAppName) return app;
    }
    return Firebase.initializeApp(
      name: StaffRepository._secondaryAppName,
      options: Firebase.app().options,
    );
  }

  String _randomPassword() {
    final random = Random.secure();
    final bytes = List<int>.generate(24, (_) => random.nextInt(256));
    return base64UrlEncode(bytes);
  }
}
