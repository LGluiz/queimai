import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:queimai/core/fit/fit_encoder.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:share_plus/share_plus.dart';

/// Handles rendering the shareable workout card to PNG, saving `.fit` to
/// Desktop Downloads, and invoking native share.
class ResumoViewModel extends ChangeNotifier {
  ResumoViewModel({required this.treino});

  final Treino treino;

  bool _isSharing = false;
  String? _statusMessage;

  bool get isSharing => _isSharing;
  String? get statusMessage => _statusMessage;
  bool get isDesktop =>
      !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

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

  /// Saves the `.fit` activity file locally:
  /// - Desktop (macOS, Windows, Linux): writes directly into `Downloads`
  ///   (falling back to a Save dialog if direct write is unavailable).
  /// - Mobile (Android, iOS): opens the native "Save to..." picker so the
  ///   user chooses where on the device to save the `.fit` file.
  Future<void> saveFitToDevice() async {
    if (_isSharing) return;
    _isSharing = true;
    _statusMessage = null;
    notifyListeners();

    try {
      final bytes = _readOrEncodeFitBytes();
      final fileName = _defaultFitFileName();

      if (isDesktop) {
        final downloadsDir = await getDownloadsDirectory();
        if (downloadsDir != null) {
          try {
            if (!downloadsDir.existsSync()) {
              downloadsDir.createSync(recursive: true);
            }
            final targetPath =
                '${downloadsDir.path}${Platform.pathSeparator}$fileName';
            File(targetPath).writeAsBytesSync(bytes, flush: true);
            _statusMessage = 'Salvo em Downloads: $fileName';
            return;
          } catch (_) {
            // Fall through to native Save dialog if direct write is denied.
          }
        }
      }

      final chosenUri = await FilePicker.saveFile(
        dialogTitle: 'Salvar arquivo .FIT',
        fileName: fileName,
        bytes: bytes,
      );
      if (chosenUri != null) {
        if (chosenUri.scheme == 'file') {
          final target = File.fromUri(chosenUri);
          if (!target.existsSync()) {
            target.writeAsBytesSync(bytes, flush: true);
          }
        }
        _statusMessage = 'Arquivo .FIT salvo: $fileName';
      }
    } catch (e) {
      _statusMessage = 'Não foi possível salvar o .FIT: $e';
    } finally {
      _isSharing = false;
      notifyListeners();
    }
  }

  Uint8List _readOrEncodeFitBytes() {
    final savedPath = treino.fitFilePath;
    if (savedPath != null && savedPath.isNotEmpty) {
      final file = File(savedPath);
      if (file.existsSync()) {
        return file.readAsBytesSync();
      }
    }
    return FitEncoder.encodeActivity(treino: treino, amostras: const []);
  }

  String _defaultFitFileName() {
    final savedPath = treino.fitFilePath;
    if (savedPath != null && savedPath.isNotEmpty) {
      final sep = savedPath.lastIndexOf(Platform.pathSeparator);
      final slash = savedPath.lastIndexOf('/');
      final idx = sep > slash ? sep : slash;
      final name = idx >= 0 ? savedPath.substring(idx + 1) : savedPath;
      if (name.toLowerCase().endsWith('.fit')) return name;
    }
    final d = treino.fim;
    final stamp =
        '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}_'
        '${d.hour.toString().padLeft(2, '0')}${d.minute.toString().padLeft(2, '0')}${d.second.toString().padLeft(2, '0')}';
    return 'queimai_$stamp.fit';
  }
}
