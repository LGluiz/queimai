import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:share_plus/share_plus.dart';

/// Handles rendering the shareable workout card to PNG and invoking native share.
class ResumoViewModel extends ChangeNotifier {
  ResumoViewModel({required this.treino});

  final Treino treino;

  bool _isSharing = false;
  String? _statusMessage;

  bool get isSharing => _isSharing;
  String? get statusMessage => _statusMessage;

  /// Captures the [cardKey] RepaintBoundary as a high-res PNG and opens the
  /// native share sheet with both image and caption text.
  Future<void> shareCard({
    required GlobalKey cardKey,
    Rect? shareOrigin,
  }) async {
    if (_isSharing) return;
    _isSharing = true;
    _statusMessage = null;
    notifyListeners();

    final text = treino.buildShareText();

    try {
      final boundary = cardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;

      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 3.0);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final pngBytes = byteData.buffer.asUint8List();
          final dir = await getTemporaryDirectory();
          final file = File('${dir.path}/queimai_${treino.id}.png');
          await file.writeAsBytes(pngBytes, flush: true);

          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(file.path, mimeType: 'image/png')],
              text: text,
              subject: 'Meu treino no Queimai',
              sharePositionOrigin: shareOrigin,
            ),
          );
          return;
        }
      }

      await SharePlus.instance.share(
        ShareParams(
          text: text,
          subject: 'Meu treino no Queimai',
          sharePositionOrigin: shareOrigin,
        ),
      );
    } catch (e) {
      _statusMessage = 'Não foi possível abrir o compartilhamento: $e';
    } finally {
      _isSharing = false;
      notifyListeners();
    }
  }

  /// Copies the formatted ride summary text to the clipboard.
  Future<void> copyText() async {
    await Clipboard.setData(ClipboardData(text: treino.buildShareText()));
    _statusMessage = 'Resumo copiado para a área de transferência!';
    notifyListeners();
  }
}
