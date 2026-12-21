import 'package:flutter/material.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/resumo/resumo_view_model.dart';
import 'package:queimai/widgets/treino_share_card.dart';

/// Dedicated workout summary screen shown right after finishing a ride or
/// when inspecting a past workout from history.
class ResumoScreen extends StatefulWidget {
  const ResumoScreen({
    super.key,
    required this.treino,
    required this.historyStore,
    this.fromHistory = false,
  });

  final Treino treino;
  final TreinoHistoryStore historyStore;
  final bool fromHistory;

  @override
  State<ResumoScreen> createState() => _ResumoScreenState();
}

class _ResumoScreenState extends State<ResumoScreen> {
  final GlobalKey _shareCardKey = GlobalKey();
  late final ResumoViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = ResumoViewModel(treino: widget.treino);
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _handleShare(BuildContext buttonContext) async {
    Rect? origin;
    final box = buttonContext.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      origin = box.localToGlobal(Offset.zero) & box.size;
    }
    await _viewModel.shareCard(
      cardKey: _shareCardKey,
      shareOrigin: origin,
    );
  }

  String? get _fitFileName {
    final path = widget.treino.fitFilePath;
    if (path == null || path.isEmpty) return null;
    final sep = path.lastIndexOf('/');
    return sep >= 0 ? path.substring(sep + 1) : path;
  }

  Future<void> _handleDelete(BuildContext context) async {
    final confirmed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _ConfirmarExclusaoTreinoScreen(treino: widget.treino),
      ),
    );
    if (confirmed != true) return;

    await widget.historyStore.deleteTreino(widget.treino.id);
    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.fromHistory ? 'Detalhe do treino' : 'Treino finalizado!',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (widget.fromHistory)
            IconButton(
              tooltip: 'Excluir do histórico',
              onPressed: () => _handleDelete(context),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  if (!widget.fromHistory) ...[
                    Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: QueimaiTheme.success,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _fitFileName != null
                                ? 'Treino e arquivo $_fitFileName salvos no aparelho.'
                                : 'Treino salvo automaticamente no seu histórico local.',
                            style: const TextStyle(
                              color: QueimaiTheme.success,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ] else if (_fitFileName != null) ...[
                    Row(
                      children: [
                        const Icon(
                          Icons.insert_drive_file_rounded,
                          color: QueimaiTheme.primarySoft,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Arquivo salvo: $_fitFileName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: QueimaiTheme.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  RepaintBoundary(
                    key: _shareCardKey,
                    child: TreinoShareCard(treino: widget.treino),
                  ),
                  const SizedBox(height: 20),
                  Builder(
                    builder: (buttonContext) => FilledButton.icon(
                      onPressed: _viewModel.isSharing
                          ? null
                          : () => _handleShare(buttonContext),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(double.infinity, 58),
                        textStyle: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      icon: _viewModel.isSharing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.ios_share_rounded),
                      label: Text(
                        _viewModel.isSharing
                            ? 'Preparando card...'
                            : 'Compartilhar para postar',
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _viewModel.isSharing
                        ? null
                        : _viewModel.saveFitToDevice,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                      side: BorderSide(
                        color: QueimaiTheme.primary.withValues(alpha: 0.65),
                      ),
                    ),
                    icon: const Icon(
                      Icons.download_rounded,
                      color: QueimaiTheme.primary,
                    ),
                    label: Text(
                      _viewModel.isDesktop
                          ? 'Salvar .FIT em Downloads'
                          : 'Salvar .FIT no dispositivo',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _viewModel.copyText,
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          label: const Text('Copiar texto'),
                        ),
                      ),
                      if (!widget.fromHistory) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.home_rounded, size: 18),
                            label: const Text('Início'),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_viewModel.statusMessage != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: QueimaiTheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: QueimaiTheme.border),
                      ),
                      child: Text(
                        _viewModel.statusMessage!,
                        style: const TextStyle(
                          color: QueimaiTheme.textPrimary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ConfirmarExclusaoTreinoScreen extends StatelessWidget {
  const _ConfirmarExclusaoTreinoScreen({required this.treino});

  final Treino treino;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Excluir treino',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: QueimaiTheme.danger.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.delete_outline_rounded,
                          color: QueimaiTheme.danger,
                          size: 26,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Deseja realmente excluir este treino?',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${Treino.formatDateShort(treino.fim)} · ${treino.kcal.round()} kcal · ${Treino.formatDuration(treino.duracaoAtivaSeg)}',
                        style: const TextStyle(
                          color: QueimaiTheme.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          fontFeatures: QueimaiTheme.tabularFigures,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Ele será removido permanentemente do seu histórico local neste aparelho.',
                        style: TextStyle(
                          color: QueimaiTheme.textSecondary,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: QueimaiTheme.danger,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 54),
                ),
                icon: const Icon(Icons.delete_forever_rounded),
                label: const Text('Sim, excluir treino'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(false),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                ),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
