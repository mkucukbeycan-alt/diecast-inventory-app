// Renders the car art to a PNG for a visual check (not part of CI).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:diecastinventory/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final out = Platform.environment['CAR_ART_OUT'];
  testWidgets('render car art', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: Container(
              color: PL.red,
              padding: const EdgeInsets.fromLTRB(60, 20, 20, 20),
              child: const CarArt(width: 600),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 1);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File(out!).writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }, skip: out == null);
}
