import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/initials.dart';

/// Where a stored result document stands. Wire names match the rules.
enum SignedDocumentStatus {
  draft('draft', 'Draft'),
  awaitingSignature('awaiting_signature', 'Awaiting signature'),
  returned('returned', 'Returned'),
  released('released', 'Released');

  final String wire;
  final String label;
  const SignedDocumentStatus(this.wire, this.label);

  static SignedDocumentStatus fromWire(Object? wire) =>
      SignedDocumentStatus.values.firstWhere(
        (s) => s.wire == wire,
        orElse: () => SignedDocumentStatus.draft,
      );
}

/// How a signature was made. Stored with every signature, so a drawn one can
/// be added later without changing what is already kept. Only `typed` is
/// accepted for now.
enum SignatureType {
  typed('typed'),
  drawn('drawn');

  final String wire;
  const SignatureType(this.wire);

  static SignatureType? fromWire(Object? wire) {
    for (final t in values) {
      if (t.wire == wire) return t;
    }
    return null;
  }
}

/// One signature: the signer's own name and position, their initials, how it
/// was made, and the date. Earlier signatures kept before initials and type
/// were added have neither ([initials] and [type] are null).
class DocumentSignature {
  final String uid;
  final String name;
  final String position;
  final String? initials;
  final SignatureType? type;
  final DateTime? signedAt;

  const DocumentSignature({
    required this.uid,
    required this.name,
    required this.position,
    this.initials,
    this.type,
    this.signedAt,
  });

  factory DocumentSignature.fromMap(Map<String, dynamic> map) =>
      DocumentSignature(
        uid: map['uid'] as String? ?? '',
        name: map['name'] as String? ?? '',
        position: map['position'] as String? ?? '',
        initials: map['initials'] as String?,
        type: SignatureType.fromWire(map['type']),
        signedAt: (map['signedAt'] as Timestamp?)?.toDate(),
      );

  /// The name as printed: with the initials when they were kept.
  String get printedName =>
      (initials ?? '').isEmpty ? name : '$name ($initials)';

  /// Written by the app. A server timestamp cannot sit inside an array, so
  /// the date is the phone's clock; the rules accept it only within a short
  /// window around the server's own time, so it cannot be back-dated.
  Map<String, dynamic> toWrite() => {
        'uid': uid,
        'name': name,
        'position': position,
        'initials': initialsOf(name),
        'type': SignatureType.typed.wire,
        'signedAt': Timestamp.now(),
      };

  /// What an earlier signature looks like when sent back unchanged.
  /// Only the fields it had when it was kept: the rules compare the whole
  /// signature.
  Map<String, dynamic> toKeep() => {
        'uid': uid,
        'name': name,
        'position': position,
        if (initials != null) 'initials': initials,
        if (type != null) 'type': type!.wire,
        'signedAt': signedAt == null ? null : Timestamp.fromDate(signedAt!),
      };
}

/// Who stands behind a document: [PreparedBy] wrote it (typed name, position,
/// initials, the date); the boss's verification mark is the same stamp with
/// `mark` set.
class DocumentStamp {
  final String uid;
  final String name;
  final String position;
  final String initials;
  final DateTime? at;

  const DocumentStamp({
    required this.uid,
    required this.name,
    required this.position,
    required this.initials,
    this.at,
  });

  /// The caller's own stamp, as the repository writes it. The date is the
  /// server's (a stamp sits in a map, not an array, so that is allowed).
  factory DocumentStamp.mine({
    required String uid,
    required String name,
    required String position,
  }) =>
      DocumentStamp(
        uid: uid,
        name: name,
        position: position,
        initials: initialsOf(name),
      );

  static DocumentStamp? fromMap(Object? raw) {
    if (raw is! Map) return null;
    return DocumentStamp(
      uid: raw['uid'] as String? ?? '',
      name: raw['name'] as String? ?? '',
      position: raw['position'] as String? ?? '',
      initials: raw['initials'] as String? ?? '',
      at: (raw['at'] as Timestamp?)?.toDate(),
    );
  }

  /// `{type: typed}` for a preparer's typed signature, `{mark: verified}` for
  /// a boss's verification mark.
  Map<String, dynamic> toWrite(Map<String, String> extra) => {
        'uid': uid,
        'name': name,
        'position': position,
        'initials': initials,
        ...extra,
        'at': FieldValue.serverTimestamp(),
      };

  /// `Mary Ann Okello (MAO), Deputy Registrar, 8 Dec 2026` for printing.
  String line() {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final date = at;
    return '$name ($initials), $position'
        '${date == null ? '' : ', ${date.day} ${months[date.month - 1]} ${date.year}'}';
  }
}

/// A result slip or transcript kept so that it can be signed.
class SignedDocument {
  final String id;

  /// `result_slip` or `transcript`.
  final String kind;
  final String studentNumber;
  final String studentName;
  final String title;

  /// The document as text; see `ResultDocumentJson`.
  final String content;
  final SignedDocumentStatus status;
  final String createdBy;
  final String? signerUid;
  final String? signerName;
  final List<DocumentSignature> signatures;

  /// Who last wrote the wording (typed signature), and the boss's mark once
  /// the boss has verified it. Documents kept before these existed have none.
  final DocumentStamp? preparedBy;
  final DocumentStamp? verifiedBy;
  final String? returnReason;
  final DateTime? updatedAt;
  final DateTime? releasedAt;

  const SignedDocument({
    required this.id,
    required this.kind,
    required this.studentNumber,
    required this.studentName,
    required this.title,
    required this.content,
    required this.status,
    required this.createdBy,
    this.signerUid,
    this.signerName,
    this.signatures = const [],
    this.preparedBy,
    this.verifiedBy,
    this.returnReason,
    this.updatedAt,
    this.releasedAt,
  });

  factory SignedDocument.fromMap(String id, Map<String, dynamic> map) =>
      SignedDocument(
        id: id,
        kind: map['kind'] as String? ?? 'result_slip',
        studentNumber: map['studentNumber'] as String? ?? '',
        studentName: map['studentName'] as String? ?? '',
        title: map['title'] as String? ?? '',
        content: map['content'] as String? ?? '{}',
        status: SignedDocumentStatus.fromWire(map['status']),
        createdBy: map['createdBy'] as String? ?? '',
        signerUid: map['signerUid'] as String?,
        signerName: map['signerName'] as String?,
        signatures: [
          for (final s in (map['signatures'] as List?) ?? const [])
            if (s is Map<String, dynamic>) DocumentSignature.fromMap(s),
        ],
        preparedBy: DocumentStamp.fromMap(map['preparedBy']),
        verifiedBy: DocumentStamp.fromMap(map['verifiedBy']),
        returnReason: map['returnReason'] as String?,
        updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
        releasedAt: (map['releasedAt'] as Timestamp?)?.toDate(),
      );

  bool signedBy(String uid) => signatures.any((s) => s.uid == uid);

  /// The Registrar has signed, and so has the chosen signer if there is one.
  /// The rules check the same before release.
  bool isFullySigned(String registrarUid) =>
      signedBy(registrarUid) &&
      (signerUid == null || signedBy(signerUid!)) &&
      signatures.length == (signerUid == null ? 1 : 2);

  bool get isReleased => status == SignedDocumentStatus.released;
}
