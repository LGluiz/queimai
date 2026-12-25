import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/widgets/route_map_canvas.dart';
import 'package:queimai/widgets/route_map_preview.dart';

/// Visual map layer mode used while actively riding a route.
enum LiveMapStyle {
  /// OpenStreetMap rendered through a dark-navy hue-preserving filter (zero API key).
  darkStreets,

  /// Standard light OpenStreetMap street layer with full city details & landmarks.
  osmStreets,

  /// Pure offline vector route canvas (zero network usage).
  vectorOnly,
}

/// Camera tracking mode for [LiveRouteMapView].
enum LiveMapCameraMode {
  /// Automatically centers on the rider's live GPS position along the route.
  followRider,

  /// Frames the entire route circuit within the viewport.
  fitRoute,

  /// User manually dragged the map; auto-follow pauses until tapped again.
  freePan,
}

extension LiveMapStyleUi on LiveMapStyle {
  String get label => switch (this) {
        LiveMapStyle.darkStreets => 'Mapa escuro',
        LiveMapStyle.osmStreets => 'Ruas OSM',
        LiveMapStyle.vectorOnly => 'Traçado',
      };

  IconData get icon => switch (this) {
        LiveMapStyle.darkStreets => Icons.dark_mode_rounded,
        LiveMapStyle.osmStreets => Icons.map_rounded,
        LiveMapStyle.vectorOnly => Icons.timeline_rounded,
      };

  LiveMapStyle get next => switch (this) {
        LiveMapStyle.darkStreets => LiveMapStyle.osmStreets,
        LiveMapStyle.osmStreets => LiveMapStyle.vectorOnly,
        LiveMapStyle.vectorOnly => LiveMapStyle.darkStreets,
      };
}

/// Lightweight real-world street map powered by `flutter_map` + OpenStreetMap
/// (zero Google Maps dependency and zero API keys), overlaid with the rider's
/// live route progress, 60 FPS interpolated directional puck, smooth camera
/// transitions, and 1-tap camera/layer controls.
/// Falls back seamlessly to [RouteMapCanvas] in vector mode or when offline.
class LiveRouteMapView extends StatefulWidget {
  const LiveRouteMapView({
    super.key,
    required this.route,
    required this.position,
    required this.loopRoute,
    required this.mapStyle,
    required this.cameraMode,
    required this.onChangeMapStyle,
    required this.onChangeCameraMode,
    this.compact = false,
    this.isExpanded = false,
    this.onExpandMap,
  });

  final RouteTrack route;
  final RoutePosition position;
  final bool loopRoute;
  final LiveMapStyle mapStyle;
  final LiveMapCameraMode cameraMode;
  final ValueChanged<LiveMapStyle> onChangeMapStyle;
  final ValueChanged<LiveMapCameraMode> onChangeCameraMode;
  final bool compact;
  final bool isExpanded;
  final VoidCallback? onExpandMap;

  @override
  State<LiveRouteMapView> createState() => _LiveRouteMapViewState();
}

class _LiveRouteMapViewState extends State<LiveRouteMapView>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  final StreamController<void> _tileResetController =
      StreamController<void>.broadcast();
  TileProvider? _tileProvider;

  TileProvider _obtainTileProvider() =>
      _tileProvider ??= QueimaiMapTiles.createTileProvider();

  /// Smoothly interpolates rider distance between 1 Hz telemetry ticks at 60 FPS.
  late final AnimationController _rideAnimController;

  /// Smoothly animates camera center & zoom when toggling Circuito <-> Seguir.
  late final AnimationController _cameraTransitionController;

  late List<LatLng> _routePoints;
  late LatLngBounds _routeBounds;
  bool _mapReady = false;
  double _currentZoom = 16.0;

  double _fromTotalDistM = 0.0;
  double _toTotalDistM = 0.0;
  double _smoothedHeadingRad = 0.0;

  LatLng _camStartCenter = const LatLng(-20.9027, -46.9870);
  LatLng _camTargetCenter = const LatLng(-20.9027, -46.9870);
  double _camStartZoom = 15.5;
  double _camTargetZoom = 16.0;
  bool _cameraTransitionToRider = false;

  bool get _isWidgetTestBinding =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  double get _preferredFollowZoom => 18.0;

  EdgeInsets get _fitPadding => EdgeInsets.fromLTRB(
        widget.compact ? 22 : 34,
        widget.compact ? 40 : 48,
        widget.compact ? 22 : 34,
        widget.compact ? 40 : 48,
      );

  double _continuousDistanceFor(RoutePosition pos) {
    if (!widget.loopRoute || widget.route.totalDistanceM <= 0) {
      return pos.distanceM;
    }
    return ((pos.lapNumber - 1) * widget.route.totalDistanceM) + pos.distanceM;
  }

  double get _animatedTotalDistanceM {
    final t = _rideAnimController.value;
    return _fromTotalDistM + (_toTotalDistM - _fromTotalDistM) * t;
  }

  RoutePosition get _animatedPosition {
    if (_fromTotalDistM == _toTotalDistM) return widget.position;
    return widget.route.positionAt(
      _animatedTotalDistanceM,
      loop: widget.loopRoute,
    );
  }

  @override
  void initState() {
    super.initState();
    _rebuildRouteGeometry();
    _currentZoom = _preferredFollowZoom;

    final initialDist = _continuousDistanceFor(widget.position);
    _fromTotalDistM = initialDist;
    _toTotalDistM = initialDist;
    _smoothedHeadingRad = widget.position.headingRadians;

    _rideAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
      value: 1.0,
    )..addListener(_onRideFrame);

    _cameraTransitionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
      value: 1.0,
    )..addListener(_onCameraTransitionFrame);
  }

  @override
  void didUpdateWidget(covariant LiveRouteMapView oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.route.id != widget.route.id ||
        oldWidget.route.points.length != widget.route.points.length) {
      _rebuildRouteGeometry();
      _currentZoom = _preferredFollowZoom;
      final resetDist = _continuousDistanceFor(widget.position);
      _fromTotalDistM = resetDist;
      _toTotalDistM = resetDist;
      _smoothedHeadingRad = widget.position.headingRadians;
      _rideAnimController.value = 1.0;
    } else {
      final newTotalDist = _continuousDistanceFor(widget.position);
      final delta = newTotalDist - _toTotalDistM;
      if (delta.abs() > 0.05) {
        if (delta < -5.0 || delta > 350.0) {
          // Session reset or large jump: snap directly without sluggish glide.
          _fromTotalDistM = newTotalDist;
          _toTotalDistM = newTotalDist;
          _smoothedHeadingRad = widget.position.headingRadians;
          _rideAnimController.value = 1.0;
        } else {
          // Continuous 60 FPS interpolation from current visual position to next
          // 1-second tick so the rider and camera glide smoothly along curves.
          _fromTotalDistM = _animatedTotalDistanceM;
          _toTotalDistM = newTotalDist;
          _rideAnimController.duration = const Duration(milliseconds: 1000);
          _rideAnimController.forward(from: 0.0);
        }
      }
    }

    if (widget.mapStyle == LiveMapStyle.vectorOnly) {
      _mapReady = false;
      _tileProvider = null;
      _cameraTransitionController.stop();
      return;
    }

    if (!_mapReady) return;

    if (oldWidget.isExpanded != widget.isExpanded) {
      _scheduleFullReset();
    } else if (oldWidget.cameraMode != widget.cameraMode) {
      _animateCameraToCurrentMode();
    } else if (!_rideAnimController.isAnimating &&
        !_cameraTransitionController.isAnimating &&
        widget.cameraMode == LiveMapCameraMode.followRider) {
      final pos = _animatedPosition;
      _mapController.move(LatLng(pos.lat, pos.lon), _currentZoom);
    }
  }

  @override
  void dispose() {
    _rideAnimController.removeListener(_onRideFrame);
    _rideAnimController.dispose();
    _cameraTransitionController.removeListener(_onCameraTransitionFrame);
    _cameraTransitionController.dispose();
    _tileResetController.close();
    _mapController.dispose();
    super.dispose();
  }

  void _scheduleFullReset() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_mapReady || widget.mapStyle == LiveMapStyle.vectorOnly) {
        return;
      }
      _snapCameraOnReady();
      if (!_tileResetController.isClosed) {
        _tileResetController.add(null);
      }
    });
  }

  void _onRideFrame() {
    final pos = _animatedPosition;
    // Smooth shortest-angle heading rotation around curves & roundabouts
    final diff = math.atan2(
      math.sin(pos.headingRadians - _smoothedHeadingRad),
      math.cos(pos.headingRadians - _smoothedHeadingRad),
    );
    _smoothedHeadingRad += diff * 0.22;

    if (_mapReady &&
        widget.mapStyle != LiveMapStyle.vectorOnly &&
        widget.cameraMode == LiveMapCameraMode.followRider &&
        !_cameraTransitionController.isAnimating) {
      _mapController.move(LatLng(pos.lat, pos.lon), _currentZoom);
    }
  }

  void _onCameraTransitionFrame() {
    if (!_mapReady || widget.mapStyle == LiveMapStyle.vectorOnly) return;

    final curvedT = Curves.easeInOutCubic.transform(
      _cameraTransitionController.value,
    );
    final targetCenter = _cameraTransitionToRider
        ? LatLng(_animatedPosition.lat, _animatedPosition.lon)
        : _camTargetCenter;

    final lat = _camStartCenter.latitude +
        (targetCenter.latitude - _camStartCenter.latitude) * curvedT;
    final lon = _camStartCenter.longitude +
        (targetCenter.longitude - _camStartCenter.longitude) * curvedT;
    final zoom = _camStartZoom + (_camTargetZoom - _camStartZoom) * curvedT;

    _currentZoom = zoom;
    _mapController.move(LatLng(lat, lon), zoom);
  }

  void _animateCameraToCurrentMode() {
    if (!_mapReady || widget.mapStyle == LiveMapStyle.vectorOnly) return;

    final currentCam = _mapController.camera;
    _camStartCenter = currentCam.center;
    _camStartZoom = currentCam.zoom;

    switch (widget.cameraMode) {
      case LiveMapCameraMode.followRider:
        _cameraTransitionToRider = true;
        final pos = _animatedPosition;
        _camTargetCenter = LatLng(pos.lat, pos.lon);
        _camTargetZoom = _preferredFollowZoom;
        _cameraTransitionController.forward(from: 0.0);
      case LiveMapCameraMode.fitRoute:
        _cameraTransitionToRider = false;
        final fitted = CameraFit.bounds(
          bounds: _routeBounds,
          padding: _fitPadding,
          maxZoom: 17.5,
        ).fit(currentCam);
        _camTargetCenter = fitted.center;
        _camTargetZoom = fitted.zoom;
        _cameraTransitionController.forward(from: 0.0);
      case LiveMapCameraMode.freePan:
        _cameraTransitionController.stop();
    }
  }

  void _snapCameraOnReady() {
    if (!_mapReady || widget.mapStyle == LiveMapStyle.vectorOnly) return;
    switch (widget.cameraMode) {
      case LiveMapCameraMode.followRider:
        final pos = _animatedPosition;
        _currentZoom = _preferredFollowZoom;
        _mapController.move(LatLng(pos.lat, pos.lon), _currentZoom);
      case LiveMapCameraMode.fitRoute:
        _mapController.fitCamera(
          CameraFit.bounds(
            bounds: _routeBounds,
            padding: _fitPadding,
            maxZoom: 17.5,
          ),
        );
        _currentZoom = _mapController.camera.zoom;
      case LiveMapCameraMode.freePan:
        break;
    }
  }

  void _rebuildRouteGeometry() {
    final pts = widget.route.points;
    if (pts.isEmpty) {
      _routePoints = const [LatLng(-20.9027, -46.9870)];
      _routeBounds = LatLngBounds(_routePoints.first, _routePoints.first);
      return;
    }

    _routePoints = [
      for (final p in pts) LatLng(p.lat, p.lon),
    ];

    var minLat = double.infinity;
    var maxLat = double.negativeInfinity;
    var minLon = double.infinity;
    var maxLon = double.negativeInfinity;
    for (final p in _routePoints) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLon) minLon = p.longitude;
      if (p.longitude > maxLon) maxLon = p.longitude;
    }

    if ((maxLat - minLat).abs() < 1e-5) {
      minLat -= 0.001;
      maxLat += 0.001;
    }
    if ((maxLon - minLon).abs() < 1e-5) {
      minLon -= 0.001;
      maxLon += 0.001;
    }

    _routeBounds = LatLngBounds(
      LatLng(minLat, minLon),
      LatLng(maxLat, maxLon),
    );
  }

  List<LatLng> _buildRiddenPoints(RoutePosition pos) {
    if (pos.progress <= 0 || _routePoints.length < 2) {
      return const [];
    }
    final lastIdx = pos.segmentIndex.clamp(
      0,
      _routePoints.length - 1,
    );
    return <LatLng>[
      ..._routePoints.sublist(0, lastIdx + 1),
      LatLng(pos.lat, pos.lon),
    ];
  }

  bool get _isClosedLoop {
    if (_routePoints.length < 2) return false;
    final first = _routePoints.first;
    final last = _routePoints.last;
    return (first.latitude - last.latitude).abs() < 0.00025 &&
        (first.longitude - last.longitude).abs() < 0.00025;
  }

  void _handleMapEvent(MapEvent event) {
    _currentZoom = event.camera.zoom;
    if (event is MapEventMoveStart &&
        event.source == MapEventSource.onDrag &&
        widget.cameraMode != LiveMapCameraMode.freePan) {
      _cameraTransitionController.stop();
      widget.onChangeCameraMode(LiveMapCameraMode.freePan);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isVector = widget.mapStyle == LiveMapStyle.vectorOnly;
    final isDarkTiles = widget.mapStyle == LiveMapStyle.darkStreets;
    final safePadding = widget.isExpanded
        ? MediaQuery.paddingOf(context)
        : EdgeInsets.zero;

    return Stack(
      children: [
        Positioned.fill(
          child: isVector
              ? AnimatedBuilder(
                  animation: _rideAnimController,
                  builder: (context, _) {
                    return RouteMapCanvas(
                      route: widget.route,
                      position: _animatedPosition,
                      padding: widget.compact ? 16 : 20,
                    );
                  },
                )
              : _buildRealStreetMap(context, isDarkTiles: isDarkTiles),
        ),
        if (!isVector)
          Positioned(
            left: 10 + safePadding.left,
            bottom: 8 + safePadding.bottom,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: QueimaiTheme.background.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '© OpenStreetMap',
                  style: TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          right: 10 + safePadding.right,
          bottom: 8 + safePadding.bottom,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isVector) ...[
                _MapOverlayPill(
                  icon: widget.cameraMode == LiveMapCameraMode.followRider
                      ? Icons.fit_screen_rounded
                      : Icons.my_location_rounded,
                  label: widget.cameraMode == LiveMapCameraMode.followRider
                      ? 'Circuito'
                      : 'Seguir',
                  highlighted:
                      widget.cameraMode == LiveMapCameraMode.followRider,
                  compact: widget.compact,
                  onTap: () {
                    final next =
                        widget.cameraMode == LiveMapCameraMode.followRider
                            ? LiveMapCameraMode.fitRoute
                            : LiveMapCameraMode.followRider;
                    widget.onChangeCameraMode(next);
                  },
                ),
                const SizedBox(width: 6),
              ],
              _MapOverlayPill(
                icon: widget.mapStyle.icon,
                label: widget.mapStyle.label,
                highlighted: false,
                compact: widget.compact,
                onTap: () => widget.onChangeMapStyle(widget.mapStyle.next),
              ),
              if (widget.onExpandMap != null) ...[
                const SizedBox(width: 6),
                _MapOverlayIconButton(
                  icon: widget.isExpanded
                      ? Icons.close_fullscreen_rounded
                      : Icons.open_in_full_rounded,
                  tooltip:
                      widget.isExpanded ? 'Recolher mapa' : 'Expandir mapa',
                  compact: widget.compact,
                  onTap: widget.onExpandMap!,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRealStreetMap(
    BuildContext context, {
    required bool isDarkTiles,
  }) {
    final startPoint = _routePoints.first;
    final endPoint = _routePoints.last;
    final initialPos = _animatedPosition;

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: LatLng(initialPos.lat, initialPos.lon),
        initialZoom: _preferredFollowZoom,
        initialCameraFit: widget.cameraMode == LiveMapCameraMode.fitRoute
            ? CameraFit.bounds(
                bounds: _routeBounds,
                padding: _fitPadding,
                maxZoom: 17.5,
              )
            : null,
        minZoom: 4.0,
        maxZoom: 19.0,
        backgroundColor: isDarkTiles
            ? QueimaiTheme.surface
            : const Color(0xFFE5E7EB),
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.drag |
              InteractiveFlag.pinchZoom |
              InteractiveFlag.scrollWheelZoom |
              InteractiveFlag.doubleTapZoom,
        ),
        onMapReady: () {
          _mapReady = true;
          _snapCameraOnReady();
          if (widget.isExpanded) {
            _scheduleFullReset();
          }
        },
        onMapEvent: _handleMapEvent,
      ),
      children: [
        if (!_isWidgetTestBinding)
          ColorFiltered(
            colorFilter: isDarkTiles
                ? QueimaiMapTiles.darkNavyOsmFilter
                : QueimaiMapTiles.identityFilter,
            child: TileLayer(
              urlTemplate: QueimaiMapTiles.osmUrlTemplate,
              userAgentPackageName: QueimaiMapTiles.userAgentPackageName,
              tileProvider: _obtainTileProvider(),
              maxNativeZoom: QueimaiMapTiles.maxNativeZoom,
              keepBuffer: 2,
              panBuffer: 1,
              reset: _tileResetController.stream,
              evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
              errorTileCallback: (_, _, _) {},
            ),
          ),
        // Static base track polyline (never needs to rebuild at 60 FPS)
        if (_routePoints.length >= 2)
          PolylineLayer(
            polylines: [
              Polyline(
                points: _routePoints,
                color: isDarkTiles
                    ? const Color(0xFF64748B)
                    : const Color(0xFF334155),
                strokeWidth: 4.5,
                borderColor: Colors.black.withValues(alpha: 0.65),
                borderStrokeWidth: 2.5,
              ),
            ],
          ),
        // Live 60 FPS animated ridden trail
        AnimatedBuilder(
          animation: _rideAnimController,
          builder: (context, _) {
            final pos = _animatedPosition;
            final riddenPoints = _buildRiddenPoints(pos);
            if (riddenPoints.length < 2) return const SizedBox.shrink();
            return PolylineLayer(
              polylines: [
                Polyline(
                  points: riddenPoints,
                  gradientColors: const [
                    Color(0xFFFF5A1F),
                    Color(0xFFFF9A3C),
                  ],
                  strokeWidth: 5.5,
                  borderColor: QueimaiTheme.primary.withValues(alpha: 0.35),
                  borderStrokeWidth: 5.0,
                ),
              ],
            );
          },
        ),
        // Static start/finish markers + 60 FPS animated rider puck
        AnimatedBuilder(
          animation: _rideAnimController,
          builder: (context, _) {
            final pos = _animatedPosition;
            final riderPoint = LatLng(pos.lat, pos.lon);
            return MarkerLayer(
              markers: [
                Marker(
                  point: startPoint,
                  width: 14,
                  height: 14,
                  child: Container(
                    decoration: BoxDecoration(
                      color: QueimaiTheme.success,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  ),
                ),
                if (!_isClosedLoop)
                  Marker(
                    point: endPoint,
                    width: 14,
                    height: 14,
                    child: Container(
                      decoration: BoxDecoration(
                        color: QueimaiTheme.background,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                      ),
                    ),
                  ),
                Marker(
                  point: riderPoint,
                  width: 34,
                  height: 34,
                  child: _RiderDirectionPuck(
                    headingRadians: _smoothedHeadingRad,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _RiderDirectionPuck extends StatelessWidget {
  const _RiderDirectionPuck({required this.headingRadians});

  final double headingRadians;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: QueimaiTheme.primary.withValues(alpha: 0.28),
            shape: BoxShape.circle,
          ),
        ),
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: QueimaiTheme.primary,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Transform.rotate(
              angle: headingRadians,
              child: CustomPaint(
                size: const Size(10, 10),
                painter: _DirectionArrowPainter(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DirectionArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final arrow = Path()
      ..moveTo(cx + 4.2, cy)
      ..lineTo(cx - 2.6, cy - 3.2)
      ..lineTo(cx - 1.2, cy)
      ..lineTo(cx - 2.6, cy + 3.2)
      ..close();
    canvas.drawPath(arrow, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _DirectionArrowPainter oldDelegate) => false;
}

class _MapOverlayPill extends StatelessWidget {
  const _MapOverlayPill({
    required this.icon,
    required this.label,
    required this.highlighted,
    required this.compact,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool highlighted;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = highlighted
        ? QueimaiTheme.primary
        : QueimaiTheme.background.withValues(alpha: 0.84);
    final fg = highlighted ? Colors.white : QueimaiTheme.textPrimary;
    final borderColor = highlighted
        ? QueimaiTheme.primarySoft
        : Colors.white.withValues(alpha: 0.16);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: compact ? 5 : 6,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: compact ? 13 : 14, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: compact ? 11 : 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapOverlayIconButton extends StatelessWidget {
  const _MapOverlayIconButton({
    required this.icon,
    required this.tooltip,
    required this.compact,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: EdgeInsets.all(compact ? 5.5 : 6.5),
            decoration: BoxDecoration(
              color: QueimaiTheme.background.withValues(alpha: 0.84),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              icon,
              size: compact ? 14 : 15,
              color: QueimaiTheme.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
