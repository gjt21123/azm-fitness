import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/progress/application/report_math.dart';

/// A connected weight log held in memory, for the Report's Weight and BMI
/// cards (RP4). The real source arrives with BEP1. One entry per day, as
/// the contract the screens rely on: logging a day again replaces it.
class FakeBodyMetricsSource implements BodyMetricsSource {
  FakeBodyMetricsSource({List<WeightEntry>? weights, this.heightCm})
    : _weights = <DateTime, double>{
        for (final entry in weights ?? const <WeightEntry>[])
          dateOnly(entry.day): entry.kg,
      };

  final Map<DateTime, double> _weights;
  double? heightCm;
  int writes = 0;

  /// When set, the next write fails with it and the flag clears.
  Object? failNextWrite;

  @override
  bool get connected => true;

  @override
  Future<BodyMetrics> read() async {
    final days = _weights.keys.toList()..sort();
    return BodyMetrics(
      weights: <WeightEntry>[
        for (final day in days) WeightEntry(day: day, kg: _weights[day]!),
      ],
      heightCm: heightCm,
    );
  }

  @override
  Future<void> logWeight({required DateTime day, required double kg}) async {
    _throwIfFailing();
    writes++;
    _weights[dateOnly(day)] = kg;
  }

  @override
  Future<void> setHeight({required double cm}) async {
    _throwIfFailing();
    writes++;
    heightCm = cm;
  }

  void _throwIfFailing() {
    final failure = failNextWrite;
    if (failure != null) {
      failNextWrite = null;
      throw failure;
    }
  }
}
