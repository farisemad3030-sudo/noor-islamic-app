import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Decoded premultiplied RGBA8888 pixel buffer produced directly from a bundled
/// KFGQPC 1441H indexed-palette PNG without touching Android's `ImageDecoder`.
@immutable
class DecodedMushafRgba {
  const DecodedMushafRgba({
    required this.width,
    required this.height,
    required this.rgba,
  });

  final int width;
  final int height;
  final Uint8List rgba;
}

/// Fast, 100% hardware-independent pure-Dart decoder & recolorer for KFGQPC 1441H
/// indexed-palette Mushaf PNGs (`assets/mushaf/p001.png..p604.png`).
///
/// Why decode directly to premultiplied RGBA8888 + `ui.ImageDescriptor.raw`?
/// On MediaTek `mt6785` / Android 15 / HyperOS devices (e.g. Redmi Note 10S),
/// Android's native `ImageDecoder` (`FlutterJNI.decodeImage`) bitwise-inverts
/// decoded indexed PNGs (`255 - R, 255 - G, 255 - B`) before Flutter ever paints
/// them—turning deep emerald `(26,84,61)` into pink `(229,171,194)` and ivory
/// calligraphy `(243,239,228)` into black `(12,16,27)`.
///
/// By decoding the tiny 8-bit indexed PNG in Dart (`zlib.decode` + PNG scanline
/// unfiltering + 256-entry premultiplied RGBA lookup table) and uploading the raw
/// pixels via `ui.ImageDescriptor.raw(..., PixelFormat.rgba8888)`:
/// - `android.graphics.ImageDecoder` is completely bypassed.
/// - GPU `ColorFiltered(ColorFilter.matrix(...))` and `saveLayer` FBOs are eliminated.
/// - Every Android/iOS GPU (Mali, Adreno, PowerVR, Apple, Skia, Impeller) renders
///   bit-exact identical calligraphy and borders across Day, Sepia, Night & AMOLED.
abstract final class MushafPngRecolorer {
  static const int _pngTypeIHDR = 0x49484452; // 'IHDR'
  static const int _pngTypePLTE = 0x504C5445; // 'PLTE'
  static const int _pngTypeTRNS = 0x74524E53; // 'tRNS'
  static const int _pngTypeIDAT = 0x49444154; // 'IDAT'
  static const int _pngTypeIEND = 0x49454E44; // 'IEND'

  static final Uint32List _crc32Table = _buildCrc32Table();

  static Uint32List _buildCrc32Table() {
    final table = Uint32List(256);
    for (var n = 0; n < 256; n++) {
      var c = n;
      for (var k = 0; k < 8; k++) {
        if ((c & 1) != 0) {
          c = 0xEDB88320 ^ (c >>> 1);
        } else {
          c = c >>> 1;
        }
      }
      table[n] = c;
    }
    return table;
  }

  /// Standard IEEE 802.3 CRC-32 used by PNG chunks.
  static int crc32(Uint8List bytes, int start, int length) {
    var c = 0xFFFFFFFF;
    final end = start + length;
    for (var i = start; i < end; i++) {
      c = _crc32Table[(c ^ bytes[i]) & 0xFF] ^ (c >>> 8);
    }
    return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  /// Decodes an 8-bit non-interlaced indexed PNG (`bitDepth=8, colorType=3`)
  /// into a premultiplied `PixelFormat.rgba8888` byte buffer, optionally
  /// applying the two-ink affine theme transform (`(24,22,20) -> targetInk`,
  /// `(191,232,193) -> targetOrnament`) directly to the palette lookup table.
  static DecodedMushafRgba decodeIndexedPngToPremulRgba(
    Uint8List source, {
    int? targetInkArgb,
    int? targetOrnamentArgb,
  }) {
    if (source.length < 33 ||
        source[0] != 0x89 ||
        source[1] != 0x50 ||
        source[2] != 0x4E ||
        source[3] != 0x47) {
      throw const FormatException('Not a valid PNG byte stream');
    }

    final bd = ByteData.sublistView(source);
    var pos = 8;
    var width = 0;
    var height = 0;
    var bitDepth = 0;
    var colorType = 0;
    var interlace = 0;

    var plteStart = -1;
    var plteLen = 0;
    var trnsStart = -1;
    var trnsLen = 0;
    final idatBuilder = BytesBuilder(copy: false);

    while (pos + 12 <= source.length) {
      final length = bd.getUint32(pos, Endian.big);
      final type = bd.getUint32(pos + 4, Endian.big);
      final dataStart = pos + 8;
      if (dataStart + length + 4 > source.length) break;

      if (type == _pngTypeIHDR && length >= 13) {
        width = bd.getUint32(dataStart, Endian.big);
        height = bd.getUint32(dataStart + 4, Endian.big);
        bitDepth = source[dataStart + 8];
        colorType = source[dataStart + 9];
        interlace = source[dataStart + 12];
      } else if (type == _pngTypePLTE) {
        plteStart = dataStart;
        plteLen = length;
      } else if (type == _pngTypeTRNS) {
        trnsStart = dataStart;
        trnsLen = length;
      } else if (type == _pngTypeIDAT) {
        idatBuilder.add(Uint8List.sublistView(source, dataStart, dataStart + length));
      } else if (type == _pngTypeIEND) {
        break;
      }
      pos = dataStart + length + 4;
    }

    if (width <= 0 ||
        height <= 0 ||
        bitDepth != 8 ||
        colorType != 3 ||
        interlace != 0 ||
        plteStart < 0 ||
        plteLen == 0 ||
        (plteLen % 3) != 0) {
      throw FormatException(
        'Unsupported Mushaf PNG format: ${width}x$height bd=$bitDepth ct=$colorType il=$interlace',
      );
    }

    // Build 256-entry premultiplied RGBA8888 lookup table (packed little-endian Uint32:
    // byte 0 = R, byte 1 = G, byte 2 = B, byte 3 = A).
    final lut = Uint32List(256);
    final entryCount = (plteLen ~/ 3).clamp(0, 256);
    final recolor = targetInkArgb != null && targetOrnamentArgb != null;

    var mR = 1.0, oR = 0.0;
    var mG = 1.0, oG = 0.0;
    var mB = 1.0, oB = 0.0;
    if (recolor) {
      final ri = ((targetInkArgb >> 16) & 0xFF).toDouble();
      final gi = ((targetInkArgb >> 8) & 0xFF).toDouble();
      final bi = (targetInkArgb & 0xFF).toDouble();

      final ro = ((targetOrnamentArgb >> 16) & 0xFF).toDouble();
      final go = ((targetOrnamentArgb >> 8) & 0xFF).toDouble();
      final bo = (targetOrnamentArgb & 0xFF).toDouble();

      mR = (ro - ri) / (191.0 - 24.0);
      oR = ri - 24.0 * mR;
      mG = (go - gi) / (232.0 - 22.0);
      oG = gi - 22.0 * mG;
      mB = (bo - bi) / (193.0 - 20.0);
      oB = bi - 20.0 * mB;
    }

    for (var i = 0; i < entryCount; i++) {
      final a = (trnsStart >= 0 && i < trnsLen) ? source[trnsStart + i] : 255;
      if (a == 0) {
        lut[i] = 0;
        continue;
      }
      final p = plteStart + i * 3;
      var r = source[p];
      var g = source[p + 1];
      var b = source[p + 2];
      if (recolor) {
        r = (mR * r + oR).round().clamp(0, 255);
        g = (mG * g + oG).round().clamp(0, 255);
        b = (mB * b + oB).round().clamp(0, 255);
      }
      final pr = a == 255 ? r : (r * a + 127) ~/ 255;
      final pg = a == 255 ? g : (g * a + 127) ~/ 255;
      final pb = a == 255 ? b : (b * a + 127) ~/ 255;
      // Little-endian packing so bytes in memory are [pr, pg, pb, a] for RGBA8888.
      lut[i] = (a << 24) | (pb << 16) | (pg << 8) | pr;
    }

    final rawScanlines = zlib.decode(idatBuilder.takeBytes());
    final stride = width + 1;
    if (rawScanlines.length < height * stride) {
      throw FormatException(
        'Truncated PNG IDAT payload: ${rawScanlines.length} < ${height * stride}',
      );
    }

    final rgbaBytes = Uint8List(width * height * 4);
    final rgbaWords = rgbaBytes.buffer.asUint32List();
    var prevRow = Uint8List(width);
    var currRow = Uint8List(width);

    var srcOffset = 0;
    var dstOffset = 0;
    for (var y = 0; y < height; y++) {
      final filterType = rawScanlines[srcOffset++];
      switch (filterType) {
        case 0: // None
          for (var x = 0; x < width; x++) {
            final idx = rawScanlines[srcOffset + x];
            currRow[x] = idx;
            rgbaWords[dstOffset + x] = lut[idx];
          }
        case 1: // Sub (bpp = 1)
          var left = 0;
          for (var x = 0; x < width; x++) {
            left = (rawScanlines[srcOffset + x] + left) & 0xFF;
            currRow[x] = left;
            rgbaWords[dstOffset + x] = lut[left];
          }
        case 2: // Up
          for (var x = 0; x < width; x++) {
            final idx = (rawScanlines[srcOffset + x] + prevRow[x]) & 0xFF;
            currRow[x] = idx;
            rgbaWords[dstOffset + x] = lut[idx];
          }
        case 3: // Average (bpp = 1)
          var left = 0;
          for (var x = 0; x < width; x++) {
            final up = prevRow[x];
            left = (rawScanlines[srcOffset + x] + ((left + up) >> 1)) & 0xFF;
            currRow[x] = left;
            rgbaWords[dstOffset + x] = lut[left];
          }
        case 4: // Paeth (bpp = 1)
          var left = 0;
          var upLeft = 0;
          for (var x = 0; x < width; x++) {
            final up = prevRow[x];
            final p = left + up - upLeft;
            final pa = (p - left).abs();
            final pb = (p - up).abs();
            final pc = (p - upLeft).abs();
            final pred = (pa <= pb && pa <= pc)
                ? left
                : (pb <= pc ? up : upLeft);
            final idx = (rawScanlines[srcOffset + x] + pred) & 0xFF;
            currRow[x] = idx;
            rgbaWords[dstOffset + x] = lut[idx];
            left = idx;
            upLeft = up;
          }
        default:
          throw FormatException('Unknown PNG filter type $filterType on row $y');
      }
      srcOffset += width;
      dstOffset += width;
      final tmp = prevRow;
      prevRow = currRow;
      currRow = tmp;
    }

    return DecodedMushafRgba(
      width: width,
      height: height,
      rgba: rgbaBytes,
    );
  }
}

/// Custom [ImageProvider] that decodes a bundled indexed-palette Mushaf PNG
/// directly to premultiplied RGBA8888 pixels via [MushafPngRecolorer] and
/// uploads them via `ui.ImageDescriptor.raw`—completely bypassing Android's
/// `ImageDecoder` and GPU `ColorFilter.matrix` shaders.
@immutable
class MushafThemedPageImage extends ImageProvider<MushafThemedPageImage> {
  const MushafThemedPageImage({
    required this.assetPath,
    this.targetInk,
    this.targetOrnament,
    this.bundle,
  });

  final String assetPath;
  final Color? targetInk;
  final Color? targetOrnament;
  final AssetBundle? bundle;

  @override
  Future<MushafThemedPageImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<MushafThemedPageImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    MushafThemedPageImage key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      _loadImageInfo(key),
      informationCollector: () => <DiagnosticsNode>[
        DiagnosticsProperty<ImageProvider>('Image provider', this),
        DiagnosticsProperty<String>('Asset path', key.assetPath),
      ],
    );
  }

  Future<ImageInfo> _loadImageInfo(MushafThemedPageImage key) async {
    final byteData = await (key.bundle ?? rootBundle).load(key.assetPath);
    final rawBytes = Uint8List.fromList(
      byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      ),
    );
    final inkArgb = key.targetInk?.toARGB32();
    final ornamentArgb = key.targetOrnament?.toARGB32();

    // Run off the UI thread on real devices; run inline under `flutter test`
    // so FakeAsync widget tests never block on real Isolate message loops.
    final isTest = Platform.environment.containsKey('FLUTTER_TEST');
    final DecodedMushafRgba decoded = isTest
        ? MushafPngRecolorer.decodeIndexedPngToPremulRgba(
            rawBytes,
            targetInkArgb: inkArgb,
            targetOrnamentArgb: ornamentArgb,
          )
        : await Isolate.run(
            () => MushafPngRecolorer.decodeIndexedPngToPremulRgba(
              rawBytes,
              targetInkArgb: inkArgb,
              targetOrnamentArgb: ornamentArgb,
            ),
          );

    final buffer = await ui.ImmutableBuffer.fromUint8List(decoded.rgba);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: decoded.width,
      height: decoded.height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    ui.Codec? codec;
    try {
      codec = await descriptor.instantiateCodec();
      final frame = await codec.getNextFrame();
      return ImageInfo(
        image: frame.image,
        scale: 1.0,
        debugLabel:
            'MushafThemedPageImage(${key.assetPath}, ink=${inkArgb?.toRadixString(16) ?? 'day'})',
      );
    } finally {
      codec?.dispose();
      descriptor.dispose();
      buffer.dispose();
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MushafThemedPageImage &&
        other.assetPath == assetPath &&
        other.targetInk == targetInk &&
        other.targetOrnament == targetOrnament &&
        other.bundle == bundle;
  }

  @override
  int get hashCode =>
      Object.hash(assetPath, targetInk, targetOrnament, bundle);
}
