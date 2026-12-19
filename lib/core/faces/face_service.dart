import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import '../services/media_service.dart';
import 'face_matcher.dart';
import 'face_attributes.dart';

typedef FaceVector = ({
  double area,
  Float32List vector,
  FaceVisualAttributes attributes,
});

/// Detecta rostros (ML Kit) y calcula su huella (FaceNet, 128 valores).
/// Todo corre en el teléfono; nada se envía a internet.
class FaceService {
  FaceService._();
  static final FaceService instance = FaceService._();

  static const _modelAsset = 'assets/models/facenet.tflite';
  static const _inputSize = 160;
  static const _embeddingSize = 128;
  static const _maxSide = 720;
  static const _maxFacesPerPhoto = 4;
  static const _minFacePixels = 48;
  static const _maxYaw = 40.0;

  // Segundo intento para fotos donde no se encontró ningún rostro.
  static const _deepMaxSide = 1440;
  static const _deepMinFacePixels = 32;
  static const _deepMaxYaw = 60.0;

  Interpreter? _interpreter;
  FaceDetector? _detector;
  FaceDetector? _deepDetector;

  Future<void>? _loading;
  int _activeAnalyses = 0;
  bool _disposeRequested = false;

  /// Varias fotos se analizan a la vez: el modelo debe cargarse una sola vez.
  Future<void> _ensureReady() {
    if (_interpreter != null) return Future.value();
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  FaceVisualAttributes _describeVisualAttributes(
      Uint8List rgba, int width, int height, Face face) {
    final box = face.boundingBox;
    final hairPixels = <List<double>>[];
    final left = math.max(0, box.left - box.width * 0.15).round();
    final right =
        math.min(width.toDouble(), box.right + box.width * 0.15).round();
    final top = math.max(0, box.top - box.height * 0.45).round();
    final bottom = math.max(0, box.top + box.height * 0.08).round();
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        final i = (y * width + x) * 4;
        if (i + 2 >= rgba.length) continue;
        final hsv = _rgbToHsv(rgba[i], rgba[i + 1], rgba[i + 2]);
        if (hsv[2] > 0.12) hairPixels.add(hsv);
      }
    }

    String hairColor = 'desconocido';
    var hairConfidence = 0.0;
    if (hairPixels.length >= 20) {
      final hs = hairPixels.map((v) => v[0]).toList()..sort();
      final ss = hairPixels.map((v) => v[1]).toList()..sort();
      final vs = hairPixels.map((v) => v[2]).toList()..sort();
      final h = hs[hs.length ~/ 2];
      final s = ss[ss.length ~/ 2];
      final v = vs[vs.length ~/ 2];
      if (v < 0.28) {
        hairColor = 'oscuro';
        hairConfidence = 0.72;
      } else if (h >= 0 && h < 0.075 && s > 0.35) {
        hairColor = 'rojo';
        hairConfidence = 0.58;
      } else if (h >= 0.075 && h < 0.18 && s > 0.18) {
        hairColor = 'rubio';
        hairConfidence = 0.48;
      } else if (h >= 0.04 && h < 0.18) {
        hairColor = 'castaño';
        hairConfidence = 0.54;
      } else {
        hairColor = 'otro';
        hairConfidence = 0.35;
      }
    }

    final ratio = box.width / math.max(1, box.height);
    String faceShape;
    if (ratio < 0.72) {
      faceShape = 'largo';
    } else if (ratio < 0.88) {
      faceShape = 'ovalado';
    } else if (ratio < 1.08) {
      faceShape = 'redondo';
    } else {
      faceShape = 'cuadrado';
    }

    final yaw = (face.headEulerAngleY ?? 0).abs();
    final roll = (face.headEulerAngleZ ?? 0).abs();
    final selfieScore =
        ((box.width * box.height) / (width * height) * 8).clamp(0.0, 1.0) *
                0.45 +
            ((18 - yaw.clamp(0, 18)) / 18).clamp(0.0, 1.0) * 0.35 +
            ((20 - roll.clamp(0, 20)) / 20).clamp(0.0, 1.0) * 0.20;

    String pose;
    if (yaw <= 12 && roll <= 12) {
      pose = 'frontal';
    } else if (yaw >= 25) {
      pose = 'perfil';
    } else if (roll >= 18) {
      pose = 'inclinado';
    } else {
      pose = 'tres-cuartos';
    }

    final centerX = box.center.dx / width;
    final centerY = box.center.dy / height;
    final position = [
      centerX < 0.38 ? 'izquierda' : (centerX > 0.62 ? 'derecha' : 'centro'),
      centerY < 0.38 ? 'superior' : (centerY > 0.62 ? 'inferior' : 'medio'),
    ].join('-');

    final relativeSize = box.width * box.height / (width * height);
    final photoType = relativeSize > 0.12
        ? 'primer-plano'
        : (relativeSize > 0.035 ? 'medio-plano' : 'plano-general');

    final clothing = _regionHueVector(
      rgba,
      width,
      height,
      math.max(0, box.left - box.width * 0.25).round(),
      math.min(width.toDouble(), box.right + box.width * 0.25).round(),
      math.min(height.toDouble(), box.bottom).round(),
      math.min(height.toDouble(), box.bottom + box.height * 1.0).round(),
    );
    final background = _regionHueVector(
      rgba,
      width,
      height,
      0,
      width,
      0,
      math.max(1, (height * 0.18).round()),
      includeFullWidth: true,
    );
    return FaceVisualAttributes(
      hairColor: hairColor,
      hairConfidence: hairConfidence,
      faceShape: faceShape,
      selfieScore: selfieScore,
      clothingVector: clothing,
      backgroundVector: background,
      pose: pose,
      position: position,
      photoType: photoType,
    );
  }

  Float32List _regionHueVector(Uint8List rgba, int width, int height, int left,
      int right, int top, int bottom,
      {bool includeFullWidth = false}) {
    final bins = List<double>.filled(12, 0);
    left = left.clamp(0, width).toInt();
    right = right.clamp(0, width).toInt();
    top = top.clamp(0, height).toInt();
    bottom = bottom.clamp(0, height).toInt();
    var count = 0;
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        final i = (y * width + x) * 4;
        if (i + 2 >= rgba.length) continue;
        final hsv = _rgbToHsv(rgba[i], rgba[i + 1], rgba[i + 2]);
        if (hsv[1] < 0.12 || hsv[2] < 0.12) continue;
        final bin = math.min(11, (hsv[0] * 12).floor());
        bins[bin] += hsv[1] * hsv[2];
        count++;
      }
    }
    if (count == 0) return Float32List(12);
    return normalizedVector(bins);
  }

  List<double> _rgbToHsv(int r, int g, int b) {
    final rf = r / 255;
    final gf = g / 255;
    final bf = b / 255;
    final maxC = math.max(rf, math.max(gf, bf));
    final minC = math.min(rf, math.min(gf, bf));
    final delta = maxC - minC;
    var hue = 0.0;
    if (delta != 0) {
      if (maxC == rf) {
        hue = ((gf - bf) / delta) % 6;
      } else if (maxC == gf) {
        hue = (bf - rf) / delta + 2;
      } else {
        hue = (rf - gf) / delta + 4;
      }
      hue /= 6;
      if (hue < 0) hue += 1;
    }
    final sat = maxC == 0 ? 0.0 : delta / maxC;
    return [hue, sat, maxC];
  }

  Future<void> _load() async {
    final interpreter = await Interpreter.fromAsset(_modelAsset,
        options: InterpreterOptions()..threads = 2);
    final input = interpreter.getInputTensor(0).shape;
    final output = interpreter.getOutputTensor(0).shape;
    if (input.length != 4 ||
        input[1] != _inputSize ||
        input[2] != _inputSize ||
        input[3] != 3 ||
        output.last != _embeddingSize) {
      interpreter.close();
      throw StateError('Modelo facial inesperado: $input -> $output');
    }
    _interpreter = interpreter;
    _detector = FaceDetector(
        options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.accurate,
      minFaceSize: 0.04,
      enableContours: false,
      enableClassification: false,
    ));
    _deepDetector = FaceDetector(
        options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.accurate,
      minFaceSize: 0.02,
      enableContours: false,
      enableClassification: false,
    ));
  }

  Future<void> dispose() async {
    _disposeRequested = true;
    if (_activeAnalyses == 0 && _loading == null) {
      await _closeResources();
    }
  }

  Future<void> _closeResources() async {
    _interpreter?.close();
    _interpreter = null;
    await _detector?.close();
    _detector = null;
    await _deepDetector?.close();
    _deepDetector = null;
    _disposeRequested = false;
  }

  void _endAnalysis() {
    if (_activeAnalyses > 0) _activeAnalyses--;
    if (_disposeRequested && _activeAnalyses == 0) {
      _closeResources();
    }
  }

  /// Rostros válidos de una foto de la bóveda, o null si no se pudo leer.
  /// Lista vacía = sin rostro visible (de espaldas, tapado, muy pequeño...).
  Future<List<FaceVector>?> analyzePhoto(String encryptedPath,
      {bool deep = false}) async {
    if (_disposeRequested) return null;
    _activeAnalyses++;
    try {
      await _ensureReady();
      final bytes = await MediaService.instance.getPhotoBytes(encryptedPath);
      if (bytes == null) {
        _endAnalysis();
        return null;
      }

      ui.ImmutableBuffer? buffer;
      ui.ImageDescriptor? descriptor;
      ui.Codec? codec;
      ui.Image? image;
      Directory? tempDir;
      try {
        buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
        descriptor = await ui.ImageDescriptor.encoded(buffer);
        final maxSide = deep ? _deepMaxSide : _maxSide;
        final longest = math.max(descriptor.width, descriptor.height);
        codec = longest > maxSide
            ? await descriptor.instantiateCodec(
                targetWidth:
                    descriptor.width >= descriptor.height ? maxSide : null,
                targetHeight:
                    descriptor.height > descriptor.width ? maxSide : null)
            : await descriptor.instantiateCodec();
        final frame = await codec.getNextFrame();
        image = frame.image;
        codec.dispose();
        codec = null;
        descriptor.dispose();
        descriptor = null;
        buffer.dispose();
        buffer = null;

        // ML Kit lee un archivo. Se escribe una copia reducida en el caché
        // privado de la app y se borra de inmediato.
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        if (png == null) return null;
        tempDir = await (await getTemporaryDirectory()).createTemp('sg_face_');
        final file = File(p.join(tempDir.path, 'f.png'));
        await file.writeAsBytes(png.buffer.asUint8List(), flush: false);
        final faces = await (deep ? _deepDetector! : _detector!)
            .processImage(InputImage.fromFilePath(file.path));

        final minPixels = deep ? _deepMinFacePixels : _minFacePixels;
        final maxYaw = deep ? _deepMaxYaw : _maxYaw;
        final usable = faces.where((f) {
          final yaw = f.headEulerAngleY ?? 0;
          return f.boundingBox.width >= minPixels &&
              f.boundingBox.height >= minPixels &&
              yaw.abs() <= maxYaw;
        }).toList()
          ..sort((a, b) => (b.boundingBox.width * b.boundingBox.height)
              .compareTo(a.boundingBox.width * a.boundingBox.height));

        final total = (image.width * image.height).toDouble();
        final fullPixels =
            await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final result = <FaceVector>[];
        for (final face in usable.take(_maxFacesPerPhoto)) {
          final vector = await _embed(image, face.boundingBox);
          if (vector == null) continue;
          result.add((
            area: face.boundingBox.width * face.boundingBox.height / total,
            vector: vector,
            attributes: fullPixels == null
                ? FaceVisualAttributes.unknown
                : _describeVisualAttributes(
                    fullPixels.buffer.asUint8List(),
                    image.width,
                    image.height,
                    face,
                  ),
          ));
        }
        return result;
      } catch (_) {
        return null;
      } finally {
        _endAnalysis();
        image?.dispose();
        codec?.dispose();
        descriptor?.dispose();
        buffer?.dispose();
        if (tempDir != null) {
          try {
            await tempDir.delete(recursive: true);
          } catch (_) {}
        }
      }
    } catch (_) {
      _endAnalysis();
      return null;
    }
  }

  Future<Float32List?> _embed(ui.Image image, ui.Rect box) async {
    final side = math.max(box.width, box.height) * 1.1;
    final src =
        ui.Rect.fromCenter(center: box.center, width: side, height: side);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      image,
      src,
      ui.Rect.fromLTWH(0, 0, _inputSize.toDouble(), _inputSize.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    final crop = await picture.toImage(_inputSize, _inputSize);
    picture.dispose();
    final data = await crop.toByteData(format: ui.ImageByteFormat.rawRgba);
    crop.dispose();
    if (data == null) return null;
    final rgba = data.buffer.asUint8List();

    // Estandarización por imagen: (x - media) / desviación, como en el
    // preprocesado original del modelo.
    const n = _inputSize * _inputSize * 3;
    final pixels = Float32List(n);
    var j = 0;
    var sum = 0.0;
    for (var i = 0; i < rgba.length; i += 4) {
      pixels[j++] = rgba[i].toDouble();
      pixels[j++] = rgba[i + 1].toDouble();
      pixels[j++] = rgba[i + 2].toDouble();
    }
    for (final v in pixels) {
      sum += v;
    }
    final mean = sum / n;
    var sq = 0.0;
    for (final v in pixels) {
      sq += (v - mean) * (v - mean);
    }
    final std = math.max(math.sqrt(sq / n), 1 / math.sqrt(n));
    for (var i = 0; i < n; i++) {
      pixels[i] = (pixels[i] - mean) / std;
    }

    final input = pixels.reshape([1, _inputSize, _inputSize, 3]);
    final output =
        List.generate(1, (_) => List<double>.filled(_embeddingSize, 0));
    _interpreter!.run(input, output);
    final vector = normalize(output[0]);
    // Un vector nulo o con valores no numéricos no sirve para comparar.
    if (vector.any((v) => v.isNaN) || vector.every((v) => v == 0)) return null;
    return vector;
  }
}
