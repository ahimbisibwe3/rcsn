import 'carried_balance.dart';

/// What this student still owes from before, as the Worker returns it.
class CircularBalanceView {
  final bool tuitionClear;
  final int tuitionBehind;
  final bool requirementsClear;
  final List<BalanceItem> requirementsBehind;

  const CircularBalanceView({
    required this.tuitionClear,
    required this.tuitionBehind,
    required this.requirementsClear,
    required this.requirementsBehind,
  });

  bool get isClear => tuitionClear && requirementsClear;

  factory CircularBalanceView.fromJson(Map<String, dynamic> json) =>
      CircularBalanceView(
        tuitionClear: json['tuitionClear'] == true,
        tuitionBehind: (json['tuitionBehind'] as num?)?.toInt() ?? 0,
        requirementsClear: json['requirementsClear'] == true,
        requirementsBehind: [
          for (final i in json['requirementsBehind'] as List? ?? const [])
            BalanceItem.fromMap(Map<String, dynamic>.from(i as Map)),
        ],
      );
}

/// Where and when the class reports. `YYYY-MM-DD` and `HH:mm`.
class CircularReporting {
  final String date;
  final String time;
  final String note;

  const CircularReporting({
    required this.date,
    required this.time,
    this.note = '',
  });

  factory CircularReporting.fromJson(Map<String, dynamic> json) =>
      CircularReporting(
        date: json['reportingDate'] as String? ?? '',
        time: json['reportingTime'] as String? ?? '',
        note: json['note'] as String? ?? '',
      );
}
