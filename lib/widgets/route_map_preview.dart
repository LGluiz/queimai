import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/theme/queimai_theme.dart';

/// Shared clean, label-free map tile configuration (zero street names, zero
/// POI clutter, native dark-navy & light road contours across 4 subdomains).
abstract final class QueimaiMapTiles {
  /// Dark midnight cockpit palette (`#0E1117` land, `#283349` local streets,
  /// `#394968` highways, `#08101E` water, `#101D1C` parks) with all labels off.
  static const String darkCleanUrlTemplate =
      'https://mt{s}.google.com/vt/lyrs=m&x={x}&y={y}&z={z}&apistyle='
      's.e%3Al%7Cp.v%3Aoff%2C'
      's.e%3Ag%7Cp.c%3A%23ff0e1117%2C'
      's.t%3A3%7Cs.e%3Ag.f%7Cp.c%3A%23ff283349%2C'
      's.t%3A3%7Cs.e%3Ag.s%7Cp.c%3A%23ff161d2b%2C'
      's.t%3A49%7Cs.e%3Ag.f%7Cp.c%3A%23ff394968%2C'
      's.t%3A6%7Cs.e%3Ag%7Cp.c%3A%23ff08101e%2C'
      's.t%3A40%7Cs.e%3Ag%7Cp.c%3A%23ff101d1c';

  /// Crisp minimalist light street map with all labels hidden.
  static const String lightCleanUrlTemplate =
      'https://mt{s}.google.com/vt/lyrs=m&x={x}&y={y}&z={z}&apistyle='
      's.e%3Al%7Cp.v%3Aoff';

  static const List<String> subdomains = ['0', '1', '2', '3'];
  static const String userAgentPackageName = 'com.guilla.queimai';
  static const Color darkBackgroundColor = Color(0xFF0E1117);
  static const Color lightBackgroundColor = Color(0xFFE5E7EB);
}

/// Non-interactive lightweight real-world city mini-map for route cards,
/// thumbnails, accordions, split-view details, and route picker dialogs.
///
/// Uses dark-navy OpenStreetMap tiles (`keepBuffer: 0, panBuffer: 0` so only
/// visible tiles load and share cache with the live ride map) behind a vivid
/// Queimai route trace, while passing all taps and scrolls cleanly to parent
/// cards and carousels.
class RouteMapPreview extends StatelessWidget {
  const RouteMapPreview({
    super.key,
    required this.route,
    this.padding = 14,
    this.showMarkers = true,
    this.strokeWidth = 3.5,
    this.showAttribution = false,
  });

  final RouteTrack route;
  final double padding;
  final bool showMarkers;
  final double strokeWidth;
  final bool showAttribution;

  bool get _isWidgetTestBinding =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  Widget build(BuildContext context) {
    final pts = route.points;
    if (pts.isEmpty) {
      return const ColoredBox(color: QueimaiTheme.surface);
    }

    final latLngs = <LatLng>[
      for (final p in pts) LatLng(p.lat, p.lon),
    ];

    var minLat = double.infinity;
    var maxLat = double.negativeInfinity;
    var minLon = double.infinity;
    var maxLon = double.negativeInfinity;
    for (final p in latLngs) {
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

    final bounds = LatLngBounds(
      LatLng(minLat, minLon),
      LatLng(maxLat, maxLon),
    );

    final isClosedLoop = latLngs.length >= 2 &&
        (latLngs.first.latitude - latLngs.last.latitude).abs() < 0.00025 &&
        (latLngs.first.longitude - latLngs.last.longitude).abs() < 0.00025;

    return IgnorePointer(
      child: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              key: ValueKey<String>('${route.id}_${route.points.length}'),
              options: MapOptions(
                initialCenter: bounds.center,
                initialZoom: 14.0,
                initialCameraFit: CameraFit.bounds(
                  bounds: bounds,
                  padding: EdgeInsets.all(padding),
                  maxZoom: 17.5,
                ),
                minZoom: 4.0,
                maxZoom: 19.0,
                backgroundColor: QueimaiMapTiles.darkBackgroundColor,
                backgroundGridOptions: null,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.none,
                ),
              ),
              children: [
                if (!_isWidgetTestBinding)
                  TileLayer(
                    urlTemplate: QueimaiMapTiles.darkCleanUrlTemplate,
                    subdomains: QueimaiMapTiles.subdomains,
                    userAgentPackageName: QueimaiMapTiles.userAgentPackageName,
                    tileProvider: NetworkTileProvider(silenceExceptions: true),
                    maxNativeZoom: 19,
                    keepBuffer: 0,
                    panBuffer: 0,
                    evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
                    errorTileCallback: (_, _, _) {},
                  ),
                if (latLngs.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: latLngs,
                        gradientColors: const [
                          Color(0xFFFF5A1F),
                          Color(0xFFFF9A3C),
                        ],
                        strokeWidth: strokeWidth,
                        borderColor: Colors.black.withValues(alpha: 0.72),
                        borderStrokeWidth: strokeWidth >= 3.0 ? 2.2 : 1.4,
                      ),
                    ],
                  ),
                if (showMarkers)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: latLngs.first,
                        width: 12,
                        height: 12,
                        child: Container(
                          decoration: BoxDecoration(
                            color: QueimaiTheme.success,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.8),
                          ),
                        ),
                      ),
                      if (!isClosedLoop && latLngs.length >= 2)
                        Marker(
                          point: latLngs.last,
                          width: 12,
                          height: 12,
                          child: Container(
                            decoration: BoxDecoration(
                              color: QueimaiTheme.background,
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: Colors.white, width: 2.0),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          if (showAttribution)
            Positioned(
              left: 8,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: QueimaiTheme.background.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: const Text(
                  '© OpenStreetMap',
                  style: TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
