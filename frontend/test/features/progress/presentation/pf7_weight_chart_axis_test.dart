import 'package:azm_app/features/progress/presentation/report_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// PF7 (BOD1a-F02, DOC9-F03; D-054, RFC-0007 A1 §3): the weight chart's
/// seven days are today ±3, as the reference's p115 (20–26 around the 23rd).
void main() {
  test('the seven days run from today − 3 to today + 3', () {
    final start = weightChartStart(DateTime(2026, 10, 23, 18, 45));
    expect(start, DateTime(2026, 10, 20));
    final days = <int>[
      for (var i = 0; i < 7; i++)
        DateTime(start.year, start.month, start.day + i).day,
    ];
    expect(days, <int>[20, 21, 22, 23, 24, 25, 26]);
  });

  test('the window crosses a month and a year boundary', () {
    expect(weightChartStart(DateTime(2026, 11, 2)), DateTime(2026, 10, 30));
    expect(weightChartStart(DateTime(2027, 1, 1)), DateTime(2026, 12, 29));
  });
}
