import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Move and zoom a picture inside a square. Returns the square as a PNG.
class PhotoCropScreen extends StatefulWidget {
  final Uint8List bytes;
  const PhotoCropScreen({super.key, required this.bytes});

  @override
  State<PhotoCropScreen> createState() => _PhotoCropScreenState();
}

class _PhotoCropScreenState extends State<PhotoCropScreen> {
  final _boundary = GlobalKey();
  TransformationController? _controller;
  Size? _picture;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _measure();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _measure() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final image = (await codec.getNextFrame()).image;
      final size = Size(image.width.toDouble(), image.height.toDouble());
      image.dispose();
      codec.dispose();
      if (mounted) setState(() => _picture = size);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _use(double side) async {
    setState(() => _busy = true);
    final render =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage(pixelRatio: 512 / side);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (mounted) Navigator.of(context).pop(data?.buffer.asUint8List());
  }

  Widget _crop(Size picture, double side) {
    // The shorter side fills the square; the picture starts centred.
    final scale = side / math.min(picture.width, picture.height);
    final width = picture.width * scale;
    final height = picture.height * scale;
    _controller ??= TransformationController(
      Matrix4.translationValues((side - width) / 2, (side - height) / 2, 0),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(border: Border.all(color: Colors.grey)),
          child: RepaintBoundary(
            key: _boundary,
            child: SizedBox.square(
              dimension: side,
              child: ClipRect(
                child: InteractiveViewer(
                  transformationController: _controller,
                  constrained: false,
                  minScale: 1,
                  maxScale: 5,
                  child: Image.memory(
                    widget.bytes,
                    width: width,
                    height: height,
                    fit: BoxFit.fill,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text('Drag and zoom until the face is in the square.'),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : () => _use(side),
          child: const Text('Use photo'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final picture = _picture;
    return Scaffold(
      appBar: AppBar(title: const Text('Crop photo')),
      body: Center(
        child: _failed
            ? const Text('That picture could not be opened.')
            : picture == null
                ? const CircularProgressIndicator()
                : LayoutBuilder(
                    builder: (_, box) => _crop(
                      picture,
                      math.max(
                        120,
                        math.min(box.maxWidth - 32, box.maxHeight - 140),
                      ),
                    ),
                  ),
      ),
    );
  }
}
