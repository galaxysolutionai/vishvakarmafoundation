import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Renders a signature PNG. White / near-white pad background is converted to
/// transparent pixels in memory (no ColorFiltered — that painted the slip black).
class SignatureImage extends StatefulWidget {
  const SignatureImage({
    super.key,
    required this.base64OrBytes,
    this.height = 56,
    this.width,
    this.fit = BoxFit.contain,
    this.preprocessed = false,
  });

  final Object base64OrBytes;
  final double? height;
  final double? width;
  final BoxFit fit;
  /// When true, [base64OrBytes] is already a transparent PNG [Uint8List].
  final bool preprocessed;

  /// Decode + white→transparent for PDF capture (avoids empty slip race).
  static Future<Uint8List> prepareTransparentPng(Object base64OrBytes) async {
    final raw = base64OrBytes is Uint8List
        ? base64OrBytes
        : base64Decode(base64OrBytes as String);
    return whiteToTransparentPng(raw);
  }

  /// Near-white → transparent; ink → opaque black with soft edges.
  static Future<Uint8List> whiteToTransparentPng(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (raw == null) return bytes;

    final pixels = raw.buffer.asUint8List();
    for (var i = 0; i < pixels.length; i += 4) {
      final r = pixels[i];
      final g = pixels[i + 1];
      final b = pixels[i + 2];
      final lum = (0.299 * r + 0.587 * g + 0.114 * b).round();
      final alpha = (255 - lum).clamp(0, 255);
      pixels[i] = 0;
      pixels[i + 1] = 0;
      pixels[i + 2] = 0;
      pixels[i + 3] = alpha;
    }

    final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: image.width,
      height: image.height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final outCodec = await descriptor.instantiateCodec();
    final outFrame = await outCodec.getNextFrame();
    final png = await outFrame.image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    outFrame.image.dispose();
    if (png == null) return bytes;
    return png.buffer.asUint8List();
  }

  @override
  State<SignatureImage> createState() => _SignatureImageState();
}

class _SignatureImageState extends State<SignatureImage> {
  Uint8List? _transparentPng;
  Object? _sourceKey;

  Uint8List get _rawBytes {
    if (widget.base64OrBytes is Uint8List) {
      return widget.base64OrBytes as Uint8List;
    }
    return base64Decode(widget.base64OrBytes as String);
  }

  @override
  void initState() {
    super.initState();
    if (widget.preprocessed && widget.base64OrBytes is Uint8List) {
      _transparentPng = widget.base64OrBytes as Uint8List;
    } else {
      _process();
    }
  }

  @override
  void didUpdateWidget(covariant SignatureImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.base64OrBytes != widget.base64OrBytes ||
        oldWidget.preprocessed != widget.preprocessed) {
      if (widget.preprocessed && widget.base64OrBytes is Uint8List) {
        _sourceKey = widget.base64OrBytes;
        setState(() => _transparentPng = widget.base64OrBytes as Uint8List);
      } else {
        _process();
      }
    }
  }

  Future<void> _process() async {
    final key = widget.base64OrBytes;
    _sourceKey = key;
    try {
      final out = await SignatureImage.whiteToTransparentPng(_rawBytes);
      if (!mounted || _sourceKey != key) return;
      setState(() => _transparentPng = out);
    } catch (_) {
      if (!mounted || _sourceKey != key) return;
      // Fall back to original bytes if decode fails.
      setState(() => _transparentPng = _rawBytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _transparentPng;
    return SizedBox(
      height: widget.height,
      width: widget.width ?? 140,
      child: bytes == null
          ? const SizedBox.shrink()
          : Image.memory(
              bytes,
              height: widget.height,
              width: widget.width,
              fit: widget.fit,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) =>
                  const SizedBox.shrink(),
            ),
    );
  }
}
