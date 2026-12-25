import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:queimai/core/calc/zonas.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/criar_treino/criar_treino_view_model.dart';
import 'package:queimai/widgets/status_chip.dart';

/// Zwift-inspired interactive ERG Workout Builder.
///
/// Supports both **drag-and-drop** and **1-tap** adding of Z1–Z6 power zone
/// blocks, Warmup, Cooldown, Intervals, Free Ride, and Cadence targets, with
/// live interactive timeline editing, Watts/%FTP toggle, and `.ZWO` export.
class CriarTreinoScreen extends StatefulWidget {
  const CriarTreinoScreen({
    super.key,
    required this.perfilStore,
    this.initialWorkout,
  });

  final PerfilStore perfilStore;
  final WorkoutPlan? initialWorkout;

  @override
  State<CriarTreinoScreen> createState() => _CriarTreinoScreenState();
}

class _CriarTreinoScreenState extends State<CriarTreinoScreen> {
  late final CriarTreinoViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    final perfil = widget.perfilStore.perfil;
    _viewModel = CriarTreinoViewModel(
      ftpW: perfil.ftpW,
      efficiency: perfil.eficiencia,
      initialWorkout: widget.initialWorkout,
    );
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _saveAndClose() {
    if (!_viewModel.canSave) return;
    final plan = _viewModel.buildDraftPlan();
    Navigator.of(context).pop(plan);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(
              _viewModel.isEditing ? 'Editar Treino' : 'Criar Treino',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            actions: [
              IconButton(
                tooltip: 'Exportar .ZWO',
                onPressed: _viewModel.canSave && !_viewModel.isExporting
                    ? _viewModel.exportZwo
                    : null,
                icon: _viewModel.isExporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: FilledButton(
                  onPressed: _viewModel.canSave ? _saveAndClose : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: const Text(
                    'Salvar',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 760;
              return isWide
                  ? _buildWideLayout(context, constraints)
                  : _buildPortraitLayout(context);
            },
          ),
        );
      },
    );
  }

  Widget _buildStatusBanner() {
    if (_viewModel.statusMessage == null) return const SizedBox.shrink();
    final color =
        _viewModel.isError ? QueimaiTheme.danger : QueimaiTheme.success;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(
          _viewModel.statusMessage!,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  /// Landscape / Tablet layout matching the Zwift reference:
  /// Metadata + interactive timeline + selected block editor on left/center,
  /// and vertical Z1–Z6 + special blocks + trash palette rail on the right.
  Widget _buildWideLayout(BuildContext context, BoxConstraints constraints) {
    final isShort = constraints.maxHeight < 520;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, isShort ? 4 : 8, 16, isShort ? 8 : 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Main workspace (left/center)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildStatusBanner(),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _MetadataHeaderCard(
                              viewModel: _viewModel,
                              compact: true,
                            ),
                            const SizedBox(height: 10),
                            _WorkoutTimelineCanvasCard(
                              viewModel: _viewModel,
                              height: isShort ? 150 : 210,
                            ),
                            const SizedBox(height: 10),
                            if (_viewModel.selectedBlock != null)
                              _SelectedBlockEditorCard(viewModel: _viewModel)
                            else
                              const _EmptySelectionHint(),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _SummaryFooterBar(
                      viewModel: _viewModel,
                      onSave: _saveAndClose,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Right palette rail (Z1-Z6 + Warmup/Cooldown/Intervals/FreeRide/Cadence + Trash)
              SizedBox(
                width: 96,
                child: _VerticalPaletteRail(viewModel: _viewModel),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Portrait / mobile layout:
  /// Compact name/description, interactive timeline, horizontal Z1-Z6 + special
  /// palette strip, selected block editor, and pinned summary/save bar.
  Widget _buildPortraitLayout(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
                children: [
                  _buildStatusBanner(),
                  _MetadataHeaderCard(viewModel: _viewModel, compact: true),
                  const SizedBox(height: 10),
                  _WorkoutTimelineCanvasCard(
                    viewModel: _viewModel,
                    height: 175,
                  ),
                  const SizedBox(height: 10),
                  _HorizontalPaletteStrip(viewModel: _viewModel),
                  const SizedBox(height: 10),
                  if (_viewModel.selectedBlock != null)
                    _SelectedBlockEditorCard(viewModel: _viewModel)
                  else
                    const _EmptySelectionHint(),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: _SummaryFooterBar(
                  viewModel: _viewModel,
                  onSave: _saveAndClose,
                  compact: true,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetadataHeaderCard extends StatelessWidget {
  const _MetadataHeaderCard({
    required this.viewModel,
    this.compact = false,
  });

  final CriarTreinoViewModel viewModel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 12 : 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: viewModel.nameController,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Nome do treino',
                      isDense: true,
                      filled: true,
                      fillColor: QueimaiTheme.background,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: QueimaiTheme.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: QueimaiTheme.border),
                      ),
                      suffixIcon: const Icon(Icons.edit_rounded, size: 17),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                StatusChip(
                  label: 'FTP ${viewModel.ftpW} W',
                  color: QueimaiTheme.primary,
                  icon: Icons.bolt_rounded,
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: viewModel.descriptionController,
              maxLines: 1,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Descrição opcional (ex.: 4× 4m Z4 @ 95 rpm)',
                hintStyle: const TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 12.5,
                ),
                isDense: true,
                filled: true,
                fillColor: QueimaiTheme.background,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: QueimaiTheme.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: QueimaiTheme.border),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: CriarTreinoViewModel.availableTags.map((tag) {
                final selected = viewModel.tags.contains(tag);
                return FilterChip(
                  label: Text(
                    tag,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  selected: selected,
                  selectedColor: QueimaiTheme.primary.withValues(alpha: 0.25),
                  onSelected: (_) => viewModel.toggleTag(tag),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive Zwift-style timeline canvas with Z1–Z6 guide lines, time axis,
/// single-target precision drag-and-drop (left, middle, and right/end insertion
/// without ever shifting layout widths), and tap-to-select blocks.
class _WorkoutTimelineCanvasCard extends StatefulWidget {
  const _WorkoutTimelineCanvasCard({
    required this.viewModel,
    required this.height,
  });

  final CriarTreinoViewModel viewModel;
  final double height;

  @override
  State<_WorkoutTimelineCanvasCard> createState() =>
      _WorkoutTimelineCanvasCardState();
}

class _WorkoutTimelineCanvasCardState
    extends State<_WorkoutTimelineCanvasCard> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _graphAreaKey = GlobalKey();
  final ValueNotifier<int?> _hoverInsertIndex = ValueNotifier<int?>(null);

  static const _zoneLevels = [
    ('Z6', 1.25, PowerZone.z6),
    ('Z5', 1.10, PowerZone.z5),
    ('Z4', 0.96, PowerZone.z4),
    ('Z3', 0.82, PowerZone.z3),
    ('Z2', 0.66, PowerZone.z2),
    ('Z1', 0.50, PowerZone.z1),
  ];

  @override
  void dispose() {
    _scrollController.dispose();
    _hoverInsertIndex.dispose();
    super.dispose();
  }

  /// Computes exact insertion slot `0..blockWidths.length` from a global drag
  /// offset by comparing against each block's horizontal midpoint.
  int _computeInsertIndex(Offset globalOffset, List<double> blockWidths) {
    if (blockWidths.isEmpty) return 0;
    final box =
        _graphAreaKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return blockWidths.length;

    final local = box.globalToLocal(globalOffset);
    final scrollOffset = _scrollController.hasClients
        ? _scrollController.offset
        : 0.0;
    // Slight rightward bias (+18) accounts for Draggable feedback top-left anchor
    final pointerX = local.dx + scrollOffset + 18.0;

    var cursorX = 0.0;
    for (var i = 0; i < blockWidths.length; i++) {
      final midpoint = cursorX + (blockWidths[i] * 0.5);
      if (pointerX < midpoint) {
        return i;
      }
      cursorX += blockWidths[i];
    }
    return blockWidths.length;
  }

  /// Computes the horizontal pixel position of the vertical insertion line.
  double _indicatorXForSlot(int slot, List<double> blockWidths, double maxW) {
    var x = 0.0;
    final limit = slot.clamp(0, blockWidths.length);
    for (var i = 0; i < limit; i++) {
      x += blockWidths[i];
    }
    return x.clamp(1.5, math.max(1.5, maxW - 1.5));
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = widget.viewModel;
    final blocks = viewModel.blocks;
    final totalSec = viewModel.totalDurationSeconds;
    final maxFtp = math.max(
      1.35,
      blocks.fold<double>(
        1.25,
        (m, b) => math.max(m, math.max(b.startFtpFraction, b.endFtpFraction)),
      ) * 1.08,
    );

    return ValueListenableBuilder<int?>(
      valueListenable: _hoverInsertIndex,
      builder: (context, hoverSlot, _) {
        final isHovering = hoverSlot != null;

        return AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          decoration: BoxDecoration(
            color: QueimaiTheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isHovering ? QueimaiTheme.primary : QueimaiTheme.border,
              width: isHovering ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: widget.height,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Y-axis Zone labels (Z6 down to Z1)
                    SizedBox(
                      width: 26,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: _zoneLevels.map((z) {
                          return Text(
                            z.$1,
                            style: TextStyle(
                              color: QueimaiTheme.colorForPowerZone(z.$3),
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(width: 4),
                    // Interactive graph area with single unified DragTarget
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, graphBox) {
                          final usableW = graphBox.maxWidth;
                          final usableH = graphBox.maxHeight;
                          final baseTotalW = math.max(
                            usableW,
                            blocks.length * 42.0,
                          );
                          final blockWidths = [
                            for (final b in blocks)
                              math.max(
                                38.0,
                                totalSec > 0
                                    ? (b.durationSeconds / totalSec) *
                                          baseTotalW
                                    : 60.0,
                              ),
                          ];
                          final contentW = blockWidths.fold<double>(
                            0.0,
                            (sum, w) => sum + w,
                          );
                          final canvasW = math.max(usableW, contentW);

                          return DragTarget<Object>(
                            key: _graphAreaKey,
                            onWillAcceptWithDetails: (details) =>
                                details.data is PaletteBlockType ||
                                details.data is int,
                            onMove: (details) {
                              final slot = _computeInsertIndex(
                                details.offset,
                                blockWidths,
                              );
                              if (_hoverInsertIndex.value != slot) {
                                _hoverInsertIndex.value = slot;
                              }
                            },
                            onLeave: (_) {
                              _hoverInsertIndex.value = null;
                            },
                            onAcceptWithDetails: (details) {
                              final slot = _computeInsertIndex(
                                details.offset,
                                blockWidths,
                              );
                              _hoverInsertIndex.value = null;
                              final data = details.data;
                              if (data is PaletteBlockType) {
                                viewModel.addFromPalette(data, insertAt: slot);
                              } else if (data is int) {
                                final target = slot > data ? slot - 1 : slot;
                                viewModel.moveBlock(data, target);
                              }
                            },
                            builder: (context, candidateData, rejectedData) {
                              return Stack(
                                children: [
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: _ZoneGridPainter(maxFtp: maxFtp),
                                    ),
                                  ),
                                  if (blocks.isEmpty)
                                    const _EmptyTimelinePlaceholder()
                                  else
                                    Positioned.fill(
                                      child: SingleChildScrollView(
                                        controller: _scrollController,
                                        scrollDirection: Axis.horizontal,
                                        child: SizedBox(
                                          width: canvasW,
                                          height: usableH,
                                          child: Stack(
                                            children: [
                                              Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                children: [
                                                  for (
                                                    var i = 0;
                                                    i < blocks.length;
                                                    i++
                                                  )
                                                    _TimelineBlockWidget(
                                                      index: i,
                                                      block: blocks[i],
                                                      ftpW: viewModel.ftpW,
                                                      maxFtp: maxFtp,
                                                      width: blockWidths[i],
                                                      height: usableH,
                                                      selected:
                                                          viewModel
                                                              .selectedIndex ==
                                                          i,
                                                      onTap: () => viewModel
                                                          .selectBlock(i),
                                                    ),
                                                ],
                                              ),
                                              // Overlay drop indicator (never shifts Row width!)
                                              if (hoverSlot != null)
                                                Positioned(
                                                  left:
                                                      _indicatorXForSlot(
                                                        hoverSlot,
                                                        blockWidths,
                                                        canvasW,
                                                      ) -
                                                      1.5,
                                                  top: 0,
                                                  bottom: 0,
                                                  child: IgnorePointer(
                                                    child: Container(
                                                      width: 3,
                                                      decoration: BoxDecoration(
                                                        color:
                                                            QueimaiTheme.primary,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(2),
                                                        boxShadow: [
                                                          BoxShadow(
                                                            color: QueimaiTheme
                                                                .primary
                                                                .withValues(
                                                                  alpha: 0.65,
                                                                ),
                                                            blurRadius: 8,
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 30),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: _buildTimeTicks(totalSec),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildTimeTicks(int totalSec) {
    final effective = totalSec > 0 ? totalSec : 3600;
    const count = 4;
    return List.generate(count + 1, (i) {
      final sec = ((effective / count) * i).round();
      return Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            Treino.formatDuration(sec),
            style: const TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
        ),
      );
    });
  }
}

class _ZoneGridPainter extends CustomPainter {
  const _ZoneGridPainter({required this.maxFtp});

  final double maxFtp;

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1.0;

    for (final frac in const [0.50, 0.66, 0.82, 0.96, 1.10, 1.25]) {
      final norm = (frac / maxFtp).clamp(0.04, 0.98);
      final y = size.height * (1.0 - norm);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }

    // Highlight 100% FTP line subtly
    final ftpY = size.height * (1.0 - (1.0 / maxFtp).clamp(0.05, 0.98));
    canvas.drawLine(
      Offset(0, ftpY),
      Offset(size.width, ftpY),
      Paint()
        ..color = QueimaiTheme.primary.withValues(alpha: 0.25)
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _ZoneGridPainter oldDelegate) =>
      oldDelegate.maxFtp != maxFtp;
}

class _EmptyTimelinePlaceholder extends StatelessWidget {
  const _EmptyTimelinePlaceholder();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: const [
                _DashedBox(width: 34, height: 52),
                SizedBox(width: 6),
                _DashedBox(width: 28, height: 34),
                SizedBox(width: 6),
                _DashedBox(width: 34, height: 74),
                SizedBox(width: 6),
                _DashedBox(width: 56, height: 48),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Toque ou arraste blocos Z1–Z6 aqui para montar seu treino',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: QueimaiTheme.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedBox extends StatelessWidget {
  const _DashedBox({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: QueimaiTheme.primary.withValues(alpha: 0.45),
          width: 1.4,
        ),
        color: QueimaiTheme.primary.withValues(alpha: 0.06),
      ),
    );
  }
}

class _TimelineBlockWidget extends StatelessWidget {
  const _TimelineBlockWidget({
    required this.index,
    required this.block,
    required this.ftpW,
    required this.maxFtp,
    required this.width,
    required this.height,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final WorkoutBlock block;
  final int ftpW;
  final double maxFtp;
  final double width;
  final double height;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final zone = block.zoneForFtp(ftpW);
    final color = block.isFreeRide
        ? const Color(0xFF64748B)
        : QueimaiTheme.colorForPowerZone(zone);

    final blockVisual = GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1.5),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _SingleBlockPainter(
                    startFtp: block.startFtpFraction,
                    endFtp: block.endFtpFraction,
                    maxFtp: maxFtp,
                    color: color,
                    selected: selected,
                  ),
                ),
              ),
              if (block.targetCadenceRpm != null && width >= 44)
                Positioned(
                  left: 3,
                  right: 3,
                  bottom: 4,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${block.targetCadenceRpm} rpm',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    return LongPressDraggable<int>(
      data: index,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(10),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 10),
            ],
          ),
          child: Text(
            '${block.label} (${Treino.formatDuration(block.durationSeconds)})',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: blockVisual),
      child: blockVisual,
    );
  }
}

class _SingleBlockPainter extends CustomPainter {
  const _SingleBlockPainter({
    required this.startFtp,
    required this.endFtp,
    required this.maxFtp,
    required this.color,
    required this.selected,
  });

  final double startFtp;
  final double endFtp;
  final double maxFtp;
  final Color color;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final y0 = size.height * (1.0 - (startFtp / maxFtp).clamp(0.08, 0.96));
    final y1 = size.height * (1.0 - (endFtp / maxFtp).clamp(0.08, 0.96));

    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, y0)
      ..lineTo(size.width, y1)
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(
      path,
      Paint()..color = color.withValues(alpha: selected ? 0.95 : 0.72),
    );

    canvas.drawLine(
      Offset(0, y0),
      Offset(size.width, y1),
      Paint()
        ..color = selected ? Colors.white : color
        ..strokeWidth = selected ? 2.6 : 1.8,
    );

    if (selected) {
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SingleBlockPainter old) {
    return old.startFtp != startFtp ||
        old.endFtp != endFtp ||
        old.maxFtp != maxFtp ||
        old.color != color ||
        old.selected != selected;
  }
}

class _PaletteEntry {
  const _PaletteEntry({
    required this.label,
    required this.color,
    this.type,
    this.icon,
    this.isCadenceShortcut = false,
  });

  final String label;
  final Color color;
  final PaletteBlockType? type;
  final IconData? icon;
  final bool isCadenceShortcut;
}

const List<_PaletteEntry> _kPaletteEntries = [
  _PaletteEntry(
    label: 'Z1',
    color: Color(0xFF94A3B8),
    type: PaletteBlockType.z1,
  ),
  _PaletteEntry(
    label: 'Z2',
    color: Color(0xFF38BDF8),
    type: PaletteBlockType.z2,
  ),
  _PaletteEntry(
    label: 'Z3',
    color: Color(0xFF22C55E),
    type: PaletteBlockType.z3,
  ),
  _PaletteEntry(
    label: 'Z4',
    color: Color(0xFFFACC15),
    type: PaletteBlockType.z4,
  ),
  _PaletteEntry(
    label: 'Z5',
    color: Color(0xFFFF6B2C),
    type: PaletteBlockType.z5,
  ),
  _PaletteEntry(
    label: 'Z6',
    color: Color(0xFFEF4444),
    type: PaletteBlockType.z6,
  ),
  _PaletteEntry(
    label: 'Aquec.',
    color: QueimaiTheme.surfaceElevated,
    type: PaletteBlockType.warmup,
    icon: Icons.trending_up_rounded,
  ),
  _PaletteEntry(
    label: 'Desaq.',
    color: QueimaiTheme.surfaceElevated,
    type: PaletteBlockType.cooldown,
    icon: Icons.trending_down_rounded,
  ),
  _PaletteEntry(
    label: 'Interv.',
    color: QueimaiTheme.surfaceElevated,
    type: PaletteBlockType.intervals,
    icon: Icons.bar_chart_rounded,
  ),
  _PaletteEntry(
    label: 'Livre',
    color: QueimaiTheme.surfaceElevated,
    type: PaletteBlockType.freeRide,
    icon: Icons.directions_bike_rounded,
  ),
  _PaletteEntry(
    label: 'Cadência',
    color: QueimaiTheme.surfaceElevated,
    icon: Icons.speed_rounded,
    isCadenceShortcut: true,
  ),
];

/// Right vertical rail palette for tablet / landscape (Zwift layout!).
class _VerticalPaletteRail extends StatelessWidget {
  const _VerticalPaletteRail({required this.viewModel});

  final CriarTreinoViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: QueimaiTheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: QueimaiTheme.border),
            ),
            child: ListView.separated(
              itemCount: _kPaletteEntries.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                return _PaletteChipButton(
                  entry: _kPaletteEntries[index],
                  viewModel: viewModel,
                  vertical: true,
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        _TrashDropTarget(viewModel: viewModel),
      ],
    );
  }
}

/// Horizontal scrollable palette strip for mobile portrait.
class _HorizontalPaletteStrip extends StatelessWidget {
  const _HorizontalPaletteStrip({required this.viewModel});

  final CriarTreinoViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 2, bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'TOQUE OU ARRASTE P/ CIMA · DESLIZE P/ LADO →',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 54,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: const EdgeInsets.only(right: 12),
            itemCount: _kPaletteEntries.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, index) {
              return _PaletteChipButton(
                entry: _kPaletteEntries[index],
                viewModel: viewModel,
                vertical: false,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PaletteChipButton extends StatelessWidget {
  const _PaletteChipButton({
    required this.entry,
    required this.viewModel,
    required this.vertical,
  });

  final _PaletteEntry entry;
  final CriarTreinoViewModel viewModel;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final isZone = entry.icon == null;
    final textColor = (entry.label == 'Z4') ? Colors.black87 : Colors.white;

    final tile = Material(
      color: entry.color,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: () {
          if (entry.isCadenceShortcut) {
            viewModel.toggleSelectedCadence();
          } else if (entry.type != null) {
            viewModel.addFromPalette(entry.type!);
          }
        },
        borderRadius: BorderRadius.circular(11),
        child: Container(
          width: vertical ? double.infinity : (isZone ? 54 : 74),
          height: vertical ? (isZone ? 34 : 44) : 52,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: isZone ? null : Border.all(color: QueimaiTheme.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (entry.icon != null) ...[
                Icon(entry.icon, size: 17, color: QueimaiTheme.textPrimary),
                const SizedBox(height: 2),
              ],
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  entry.label,
                  style: TextStyle(
                    color: isZone ? textColor : QueimaiTheme.textPrimary,
                    fontSize: isZone ? 13 : 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (entry.type == null) return tile;

    return Draggable<PaletteBlockType>(
      data: entry.type,
      // Distinguish scroll axis from drag-to-canvas axis:
      // - Mobile horizontal strip: horizontal swipe scrolls smoothly, vertical drag (up) grabs the block.
      // - Tablet vertical rail: vertical swipe scrolls smoothly, horizontal drag (left) grabs the block.
      affinity: vertical ? Axis.horizontal : Axis.vertical,
      onDragStarted: HapticFeedback.selectionClick,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: entry.color,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: Colors.white, width: 1.5),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10)],
          ),
          child: Text(
            entry.label,
            style: TextStyle(
              color: isZone ? textColor : Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.45, child: tile),
      child: tile,
    );
  }
}

class _TrashDropTarget extends StatelessWidget {
  const _TrashDropTarget({required this.viewModel});

  final CriarTreinoViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return DragTarget<int>(
      onAcceptWithDetails: (details) => viewModel.deleteBlock(details.data),
      builder: (context, candidates, _) {
        final active = candidates.isNotEmpty;
        return InkWell(
          onTap: viewModel.selectedBlock != null
              ? viewModel.deleteSelectedBlock
              : null,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 52,
            width: double.infinity,
            decoration: BoxDecoration(
              color: active
                  ? QueimaiTheme.danger.withValues(alpha: 0.3)
                  : QueimaiTheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active ? QueimaiTheme.danger : QueimaiTheme.border,
                width: active ? 2 : 1,
              ),
            ),
            child: Icon(
              Icons.delete_outline_rounded,
              color: active
                  ? QueimaiTheme.danger
                  : (viewModel.selectedBlock != null
                        ? QueimaiTheme.textPrimary
                        : QueimaiTheme.textSecondary),
              size: 24,
            ),
          ),
        );
      },
    );
  }
}

class _EmptySelectionHint extends StatelessWidget {
  const _EmptySelectionHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: QueimaiTheme.border),
      ),
      child: const Text(
        'Adicione um bloco (Z1–Z6, Aquecimento, Intervalos...) e toque nele no gráfico para ajustar duração, potência e cadência alvo.',
        style: TextStyle(
          color: QueimaiTheme.textSecondary,
          fontSize: 12.5,
          height: 1.35,
        ),
      ),
    );
  }
}

/// Inline editor for the currently selected timeline block:
/// Duration, Power (steady or ramp start/end), Cadence cue (RPM), and Reorder/Duplicate/Delete.
class _SelectedBlockEditorCard extends StatelessWidget {
  const _SelectedBlockEditorCard({required this.viewModel});

  final CriarTreinoViewModel viewModel;

  static const _cadencePresets = [65, 80, 90, 100, 110];

  Future<void> _openDurationPicker(
    BuildContext context,
    WorkoutBlock block,
  ) async {
    final chosenSeconds = await showDialog<int>(
      context: context,
      builder: (_) => _NativeDurationPickerDialog(
        initialSeconds: block.durationSeconds,
        blockLabel: block.label,
      ),
    );
    if (chosenSeconds != null) {
      viewModel.setSelectedDuration(chosenSeconds);
    }
  }

  @override
  Widget build(BuildContext context) {
    final block = viewModel.selectedBlock!;
    final idx = viewModel.selectedIndex!;
    final zone = block.zoneForFtp(viewModel.ftpW);
    final zoneColor = block.isFreeRide
        ? const Color(0xFF64748B)
        : QueimaiTheme.colorForPowerZone(zone);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: zoneColor.withValues(alpha: 0.55), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Block header + reorder/duplicate/delete actions
            Row(
              children: [
                StatusChip(
                  label: block.isFreeRide
                      ? 'LIVRE'
                      : '${zone.code} · ${idx + 1}/${viewModel.blocks.length}',
                  color: zoneColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    block.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Mover para esquerda',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: idx > 0 ? viewModel.moveSelectedLeft : null,
                  icon: const Icon(Icons.chevron_left_rounded, size: 20),
                ),
                IconButton(
                  tooltip: 'Mover para direita',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: idx < viewModel.blocks.length - 1
                      ? viewModel.moveSelectedRight
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded, size: 20),
                ),
                IconButton(
                  tooltip: 'Duplicar bloco',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: viewModel.duplicateSelectedBlock,
                  icon: const Icon(Icons.copy_rounded, size: 17),
                ),
                IconButton(
                  tooltip: 'Excluir bloco',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: viewModel.deleteSelectedBlock,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: QueimaiTheme.danger,
                  ),
                ),
              ],
            ),
            const Divider(height: 18),

            // 1. Duration controls (tappable timer + quick steps + Tempo personalizado)
            Row(
              children: [
                const Text(
                  'DURAÇÃO',
                  style: TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
                const Spacer(),
                Material(
                  color: QueimaiTheme.background,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: () => _openDurationPicker(context, block),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: QueimaiTheme.primary.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.timer_outlined,
                            size: 16,
                            color: QueimaiTheme.primarySoft,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            Treino.formatDuration(block.durationSeconds),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              fontFeatures: QueimaiTheme.tabularFigures,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.edit_rounded,
                            size: 13,
                            color: QueimaiTheme.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _stepChip('-1m', () => viewModel.adjustSelectedDuration(-60)),
                _stepChip('-30s', () => viewModel.adjustSelectedDuration(-30)),
                _stepChip('+30s', () => viewModel.adjustSelectedDuration(30)),
                _stepChip('+1m', () => viewModel.adjustSelectedDuration(60)),
                _stepChip('+5m', () => viewModel.adjustSelectedDuration(300)),
              ],
            ),

            // 2. Power controls (steady or ramp start -> end)
            if (!block.isFreeRide) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    block.isRamp ? 'POTÊNCIA (RAMPA)' : 'POTÊNCIA ALVO',
                    style: const TextStyle(
                      color: QueimaiTheme.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const Spacer(),
                  ChoiceChip(
                    label: const Text(
                      'Rampa',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    selected: block.isRamp,
                    selectedColor: QueimaiTheme.primary.withValues(alpha: 0.25),
                    onSelected: (_) => viewModel.toggleSelectedRamp(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (!block.isRamp) ...[
                _PowerAdjustRow(
                  label: 'Alvo',
                  valueText:
                      '${viewModel.formatPower(block.startFtpFraction)} (${(block.startFtpFraction * 100).round()}%)',
                  accentColor: zoneColor,
                  onMinus: () => viewModel.nudgeSelectedStartPower(sign: -1),
                  onPlus: () => viewModel.nudgeSelectedStartPower(sign: 1),
                ),
                Slider(
                  value: block.startFtpFraction.clamp(0.35, 1.60),
                  min: 0.35,
                  max: 1.60,
                  divisions: 125,
                  activeColor: zoneColor,
                  onChanged: viewModel.setSelectedStartPowerFraction,
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: _PowerAdjustRow(
                        label: 'Início',
                        valueText: viewModel.formatPower(
                          block.startFtpFraction,
                        ),
                        accentColor: QueimaiTheme.colorForPowerZone(
                          ZonasCalc.powerZone(
                            powerW:
                                (block.startFtpFraction * viewModel.ftpW)
                                    .round(),
                            ftpW: viewModel.ftpW,
                          ),
                        ),
                        onMinus: () =>
                            viewModel.nudgeSelectedStartPower(sign: -1),
                        onPlus: () =>
                            viewModel.nudgeSelectedStartPower(sign: 1),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _PowerAdjustRow(
                        label: 'Fim',
                        valueText: viewModel.formatPower(block.endFtpFraction),
                        accentColor: QueimaiTheme.colorForPowerZone(
                          ZonasCalc.powerZone(
                            powerW:
                                (block.endFtpFraction * viewModel.ftpW).round(),
                            ftpW: viewModel.ftpW,
                          ),
                        ),
                        onMinus: () =>
                            viewModel.nudgeSelectedEndPower(sign: -1),
                        onPlus: () => viewModel.nudgeSelectedEndPower(sign: 1),
                      ),
                    ),
                  ],
                ),
              ],
            ],

            // 3. Cadence intention (RPM)
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'CADÊNCIA ALVO (OPCIONAL)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: QueimaiTheme.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (block.targetCadenceRpm != null)
                  InkWell(
                    onTap: () => viewModel.setSelectedCadence(null),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: QueimaiTheme.danger.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: QueimaiTheme.danger,
                          ),
                          SizedBox(width: 3),
                          Text(
                            'Remover',
                            style: TextStyle(
                              color: QueimaiTheme.danger,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () => viewModel.setSelectedCadence(90),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text(
                      'Definir RPM',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
            if (block.targetCadenceRpm != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton.outlined(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => viewModel.nudgeSelectedCadence(-5),
                    icon: const Icon(Icons.remove_rounded, size: 18),
                    tooltip: '-5 rpm',
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: QueimaiTheme.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: QueimaiTheme.primary.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      '${block.targetCadenceRpm} rpm',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => viewModel.nudgeSelectedCadence(5),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    tooltip: '+5 rpm',
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _cadencePresets.map((rpm) {
                  final selected = block.targetCadenceRpm == rpm;
                  return ChoiceChip(
                    label: Text(
                      '$rpm rpm',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    selected: selected,
                    selectedColor: QueimaiTheme.primary.withValues(alpha: 0.25),
                    onSelected: (_) => viewModel.setSelectedCadence(rpm),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stepChip(String label, VoidCallback onTap) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          fontFeatures: QueimaiTheme.tabularFigures,
        ),
      ),
    );
  }
}

class _PowerAdjustRow extends StatelessWidget {
  const _PowerAdjustRow({
    required this.label,
    required this.valueText,
    required this.accentColor,
    required this.onMinus,
    required this.onPlus,
  });

  final String label;
  final String valueText;
  final Color accentColor;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: QueimaiTheme.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: onMinus,
            icon: const Icon(Icons.remove_rounded, size: 18),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    valueText,
                    style: TextStyle(
                      color: accentColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      fontFeatures: QueimaiTheme.tabularFigures,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: onPlus,
            icon: const Icon(Icons.add_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

class _SummaryFooterBar extends StatelessWidget {
  const _SummaryFooterBar({
    required this.viewModel,
    required this.onSave,
    this.compact = false,
  });

  final CriarTreinoViewModel viewModel;
  final VoidCallback onSave;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 14,
        vertical: compact ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: QueimaiTheme.border),
      ),
      child: Row(
        children: [
          OutlinedButton(
            onPressed: viewModel.toggleDisplayWatts,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: Text(
              viewModel.displayWatts ? 'WATTS' : '% FTP',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '${Treino.formatDuration(viewModel.totalDurationSeconds)} · TSS ${viewModel.estimatedTss} · ~${viewModel.estimatedKcal.round()} kcal',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.icon(
            onPressed: viewModel.canSave ? onSave : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(
              compact ? 'Salvar' : 'Salvar treino',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}


/// Native-style Cupertino wheel dialog for picking exact minutes and seconds
/// with a hard minimum lock at 15 seconds (`00:15`).
class _NativeDurationPickerDialog extends StatefulWidget {
  const _NativeDurationPickerDialog({
    required this.initialSeconds,
    required this.blockLabel,
  });

  final int initialSeconds;
  final String blockLabel;

  static const int minSeconds = 15;
  static const int maxMinutes = 120;

  @override
  State<_NativeDurationPickerDialog> createState() =>
      _NativeDurationPickerDialogState();
}

class _NativeDurationPickerDialogState
    extends State<_NativeDurationPickerDialog> {
  late final ValueNotifier<int> _totalSeconds;
  late final FixedExtentScrollController _minController;
  late final FixedExtentScrollController _secController;
  bool _programmaticScroll = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialSeconds.clamp(
      _NativeDurationPickerDialog.minSeconds,
      _NativeDurationPickerDialog.maxMinutes * 60,
    );
    _totalSeconds = ValueNotifier<int>(initial);
    _minController = FixedExtentScrollController(initialItem: initial ~/ 60);
    _secController = FixedExtentScrollController(initialItem: initial % 60);
  }

  @override
  void dispose() {
    _totalSeconds.dispose();
    _minController.dispose();
    _secController.dispose();
    super.dispose();
  }

  void _applySeconds(int rawSeconds, {bool animateWheels = false}) {
    final clamped = rawSeconds.clamp(
      _NativeDurationPickerDialog.minSeconds,
      _NativeDurationPickerDialog.maxMinutes * 60,
    );
    _totalSeconds.value = clamped;

    if (!animateWheels) return;
    final targetMin = clamped ~/ 60;
    final targetSec = clamped % 60;
    _programmaticScroll = true;
    if (_minController.hasClients && _minController.selectedItem != targetMin) {
      _minController.animateToItem(
        targetMin,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
      );
    }
    if (_secController.hasClients && _secController.selectedItem != targetSec) {
      _secController.animateToItem(
        targetSec,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
      );
    }
    Future<void>.delayed(const Duration(milliseconds: 200), () {
      _programmaticScroll = false;
    });
  }

  void _onMinutesChanged(int minutes) {
    if (_programmaticScroll) return;
    var sec = _totalSeconds.value % 60;
    if (minutes == _NativeDurationPickerDialog.maxMinutes) {
      sec = 0;
    } else if (minutes == 0 && sec < _NativeDurationPickerDialog.minSeconds) {
      sec = _NativeDurationPickerDialog.minSeconds;
    }
    _totalSeconds.value = minutes * 60 + sec;
    if (_secController.hasClients && _secController.selectedItem != sec) {
      _programmaticScroll = true;
      _secController.animateToItem(
        sec,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
      );
      Future<void>.delayed(const Duration(milliseconds: 180), () {
        _programmaticScroll = false;
      });
    }
  }

  void _onSecondsChanged(int seconds) {
    if (_programmaticScroll) return;
    final mins = _totalSeconds.value ~/ 60;
    if (mins == _NativeDurationPickerDialog.maxMinutes && seconds > 0) {
      _applySeconds(
        _NativeDurationPickerDialog.maxMinutes * 60,
        animateWheels: true,
      );
      return;
    }
    if (mins == 0 && seconds < _NativeDurationPickerDialog.minSeconds) {
      _applySeconds(
        _NativeDurationPickerDialog.minSeconds,
        animateWheels: true,
      );
      return;
    }
    _totalSeconds.value = mins * 60 + seconds;
  }

  static const _quickPresets = [
    (15, '00:15'),
    (30, '00:30'),
    (60, '01:00'),
    (120, '02:00'),
    (300, '05:00'),
    (600, '10:00'),
  ];

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: QueimaiTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: QueimaiTheme.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: ValueListenableBuilder<int>(
            valueListenable: _totalSeconds,
            builder: (context, totalSec, _) {
              final mins = totalSec ~/ 60;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.timer_outlined,
                        size: 20,
                        color: QueimaiTheme.primarySoft,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.blockLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        Treino.formatDuration(totalSec),
                        style: const TextStyle(
                          color: QueimaiTheme.primarySoft,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          fontFeatures: QueimaiTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Mínimo: 00:15 (15 segundos)',
                    style: TextStyle(
                      color: QueimaiTheme.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  CupertinoTheme(
                    data: const CupertinoThemeData(
                      brightness: Brightness.dark,
                      textTheme: CupertinoTextThemeData(
                        pickerTextStyle: TextStyle(
                          color: QueimaiTheme.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          fontFeatures: QueimaiTheme.tabularFigures,
                        ),
                      ),
                    ),
                    child: Container(
                      height: 164,
                      decoration: BoxDecoration(
                        color: QueimaiTheme.background,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: QueimaiTheme.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: CupertinoPicker(
                              scrollController: _minController,
                              itemExtent: 38,
                              useMagnifier: true,
                              magnification: 1.08,
                              onSelectedItemChanged: _onMinutesChanged,
                              children: List.generate(
                                _NativeDurationPickerDialog.maxMinutes + 1,
                                (i) => Center(
                                  child: Text('${i.toString().padLeft(2, '0')} min'),
                                ),
                              ),
                            ),
                          ),
                          const Text(
                            ':',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: QueimaiTheme.primarySoft,
                            ),
                          ),
                          Expanded(
                            child: CupertinoPicker(
                              scrollController: _secController,
                              itemExtent: 38,
                              useMagnifier: true,
                              magnification: 1.08,
                              onSelectedItemChanged: _onSecondsChanged,
                              children: List.generate(60, (i) {
                                final locked =
                                    mins == 0 &&
                                    i < _NativeDurationPickerDialog.minSeconds;
                                return Center(
                                  child: Text(
                                    '${i.toString().padLeft(2, '0')} s',
                                    style: TextStyle(
                                      color: locked
                                          ? QueimaiTheme.textSecondary
                                                .withValues(alpha: 0.28)
                                          : QueimaiTheme.textPrimary,
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: _quickPresets.map((p) {
                      return ChoiceChip(
                        label: Text(
                          p.$2,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        selected: totalSec == p.$1,
                        selectedColor:
                            QueimaiTheme.primary.withValues(alpha: 0.25),
                        onSelected: (_) =>
                            _applySeconds(p.$1, animateWheels: true),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          child: const Text('Cancelar'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.of(context).pop(totalSec),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          child: const Text('Aplicar'),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
