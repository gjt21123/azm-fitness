/// The body weight and height the user entered on the result screen (RP3,
/// reference F15 and BR-10; d056–d058) as the result card holds them.
///
/// They are the calorie estimate's only weight input (RFC-0006 §B.4, D-047:
/// no default weight, no weight guessed from anything else) and the BMI's
/// inputs. Canonical units: kilograms and centimetres (AGENTS.md). Nothing
/// here reaches the server for a guest; a permanent account stores them in
/// `body_measurements` (BEP1c, `features/progress/application/body_metrics.dart`).
class BodyMetrics {
  const BodyMetrics({this.weightKg, this.heightCm, this.weightRecordedAt});

  /// The range the weight entry accepts, in kilograms.
  static const double minWeightKg = 20;
  static const double maxWeightKg = 300;

  /// The range the height entry accepts, in centimetres.
  static const double minHeightCm = 100;
  static const double maxHeightCm = 250;

  final double? weightKg;
  final double? heightCm;

  /// When the weight was last entered (UTC).
  final DateTime? weightRecordedAt;

  bool get hasWeight => weightKg != null;

  /// kg/m² (BR-10), or null without both inputs.
  double? get bmi => bmiOf(weightKg: weightKg, heightCm: heightCm);

  static bool validWeight(num kg) => kg >= minWeightKg && kg <= maxWeightKg;

  static bool validHeight(num cm) => cm >= minHeightCm && cm <= maxHeightCm;

  BodyMetrics withWeight(double kg, DateTime at) => BodyMetrics(
    weightKg: kg,
    heightCm: heightCm,
    weightRecordedAt: at.toUtc(),
  );

  BodyMetrics withHeight(double cm) => BodyMetrics(
    weightKg: weightKg,
    heightCm: cm,
    weightRecordedAt: weightRecordedAt,
  );

  /// A stored document; a missing or out-of-range value reads as absent.
  factory BodyMetrics.fromJson(Map<String, dynamic> json) {
    final weight = json['weight_kg'];
    final height = json['height_cm'];
    final at = json['weight_recorded_at'];
    return BodyMetrics(
      weightKg: weight is num && validWeight(weight) ? weight.toDouble() : null,
      heightCm: height is num && validHeight(height) ? height.toDouble() : null,
      weightRecordedAt: at is String ? DateTime.tryParse(at)?.toUtc() : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'weight_kg': weightKg,
    'height_cm': heightCm,
    'weight_recorded_at': weightRecordedAt?.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is BodyMetrics &&
      other.weightKg == weightKg &&
      other.heightCm == heightCm &&
      other.weightRecordedAt == weightRecordedAt;

  @override
  int get hashCode => Object.hash(weightKg, heightCm, weightRecordedAt);
}

/// CAL1 (REA4 C29): the one BMI formula, `kg / m²`, used by the result
/// card, the Report and the BMI sheet. Null without both inputs.
double? bmiOf({required double? weightKg, required double? heightCm}) {
  if (weightKg == null || heightCm == null || weightKg <= 0 || heightCm <= 0) {
    return null;
  }
  final metres = heightCm / 100;
  return weightKg / (metres * metres);
}

/// The six bands the reference's BMI scale draws (d057, d064), on the WHO
/// cut points of BR-10 (15/16/18.5/25/30/35/40). Below 16 and from 35 up
/// the WHO's finer classes are folded into the end bands, as on the scale.
///
/// CAL1 (REA4 C29): this is the app's only BMI classifier; the result card,
/// the Report and the BMI sheet all read it, in the order of
/// `AzmTokens.bmiScale`'s six colours.
enum BmiBand {
  severelyUnderweight,
  underweight,
  healthy,
  overweight,
  obese,
  severelyObese;

  static BmiBand of(double bmi) {
    if (bmi < 16) return BmiBand.severelyUnderweight;
    if (bmi < 18.5) return BmiBand.underweight;
    if (bmi < 25) return BmiBand.healthy;
    if (bmi < 30) return BmiBand.overweight;
    if (bmi < 35) return BmiBand.obese;
    return BmiBand.severelyObese;
  }

  /// The scale's tick labels, start to end.
  static const List<double> ticks = <double>[15, 16, 18.5, 25, 30, 35, 40];

  /// The six bands' share of the scale's width, measured from d064's bars
  /// (31, 46, 106, 76, 77, 76 px at 540 px wide, the gaps left out): the
  /// bands are drawn with the reference's widths, not in proportion to
  /// their value range (RP4-D06).
  static const List<double> widths = <double>[
    31 / 412,
    46 / 412,
    106 / 412,
    76 / 412,
    77 / 412,
    76 / 412,
  ];

  /// Where [bmi] sits along the drawn bands (gaps left out), 0 at 15 and 1
  /// at 40, interpolated inside its own band.
  static double position(double bmi) {
    final clamped = bmi.clamp(ticks.first, ticks.last).toDouble();
    var start = 0.0;
    for (var band = 0; band < widths.length; band++) {
      final low = ticks[band];
      final high = ticks[band + 1];
      if (clamped <= high || band == widths.length - 1) {
        return start + widths[band] * (clamped - low) / (high - low);
      }
      start += widths[band];
    }
    return 1;
  }
}

/// CAL1 (REA4 C29): the one geometry of the BMI scale, shared by the
/// result card (d057) and the Report (d064) so a value's marker sits at
/// the same place on both. It lays the six [BmiBand.widths] along [width]
/// with [gap] between them, left to right (a number line, RP4-D06), and
/// puts the marker inside the value's own band.
class BmiScaleGeometry {
  BmiScaleGeometry({required this.width, this.gap = 2});

  final double width;
  final double gap;

  /// The width the bands share once the gaps are taken out.
  double get drawn => width - gap * (BmiBand.widths.length - 1);

  /// Each band's left edge.
  List<double> get starts {
    final edges = <double>[];
    var x = 0.0;
    for (final share in BmiBand.widths) {
      edges.add(x);
      x += share * drawn + gap;
    }
    return edges;
  }

  /// Each band's drawn width.
  List<double> get bandWidths => <double>[
    for (final share in BmiBand.widths) share * drawn,
  ];

  /// Where the tick between band `i - 1` and band `i` sits (the middle of
  /// the gap; 0 and [width] at the ends).
  double tickX(int i) {
    if (i <= 0) return 0;
    if (i >= BmiBand.ticks.length - 1) return width;
    return starts[i] - gap / 2;
  }

  /// The marker's x for [bmi]: its position on the drawn bands plus the
  /// gaps before its band.
  double markerX(double bmi) =>
      BmiBand.position(bmi) * drawn + gap * BmiBand.of(bmi).index;
}
