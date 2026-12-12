import 'dart:math' as math;
import 'dart:typed_data';

class FaceVisualAttributes {
  final String hairColor;
  final double hairConfidence;
  final String faceShape;
  final double selfieScore;
  final Float32List clothingVector;
  final Float32List backgroundVector;
  final String pose;
  final String position;
  final String photoType;

  const FaceVisualAttributes({
    required this.hairColor,
    required this.hairConfidence,
    required this.faceShape,
    required this.selfieScore,
    required this.clothingVector,
    required this.backgroundVector,
    this.pose = 'desconocido',
    this.position = 'centro',
    this.photoType = 'desconocido',
  });

  Map<String, dynamic> toJson() => {
        'hair': hairColor,
        'hairConfidence': hairConfidence,
        'faceShape': faceShape,
        'selfie': selfieScore,
        'clothing': clothingVector.toList(),
        'background': backgroundVector.toList(),
        'pose': pose,
        'position': position,
        'photoType': photoType,
      };

  static FaceVisualAttributes fromJson(Map<String, dynamic>? json) {
    if (json == null) return unknown;
    final clothing = _floatList(json['clothing']);
    final background = _floatList(json['background']);
    return FaceVisualAttributes(
      hairColor: json['hair'] as String? ?? 'desconocido',
      hairConfidence:
          (json['hairConfidence'] as num?)?.toDouble() ?? 0,
      faceShape: json['faceShape'] as String? ?? 'desconocido',
      selfieScore: (json['selfie'] as num?)?.toDouble() ?? 0,
      clothingVector: clothing,
      backgroundVector: background,
      pose: json['pose'] as String? ?? 'desconocido',
      position: json['position'] as String? ?? 'centro',
      photoType: json['photoType'] as String? ?? 'desconocido',
    );
  }

  static final unknown = FaceVisualAttributes(
    hairColor: 'desconocido',
    hairConfidence: 0,
    faceShape: 'desconocido',
    selfieScore: 0,
    clothingVector: Float32List(12),
    backgroundVector: Float32List(12),
    pose: 'desconocido',
    position: 'centro',
    photoType: 'desconocido',
  );

  static Float32List _floatList(dynamic value) {
    if (value is! List) return Float32List(12);
    return Float32List.fromList(
        value.map((item) => (item as num).toDouble()).toList());
  }
}

Float32List normalizedVector(List<double> values) {
  var sum = 0.0;
  for (final value in values) {
    sum += value * value;
  }
  final norm = math.sqrt(sum);
  final out = Float32List(values.length);
  if (norm == 0) return out;
  for (var i = 0; i < out.length; i++) {
    out[i] = values[i] / norm;
  }
  return out;
}

double vectorSimilarity(Float32List a, Float32List b) {
  final length = math.min(a.length, b.length);
  var dot = 0.0;
  for (var i = 0; i < length; i++) {
    dot += a[i] * b[i];
  }
  return dot;
}
