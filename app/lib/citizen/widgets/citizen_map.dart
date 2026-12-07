import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../design_system/design_system.dart';
import '../../widgets/centers_map.dart';
import '../models.dart';

class CitizenMap extends StatefulWidget {
  const CitizenMap({
    super.key,
    required this.centers,
    required this.onSelect,
    this.myLocation,
    this.height = 360,
  });
  final List<CitizenCenter> centers;
  final ValueChanged<CitizenCenter> onSelect;
  final LatLng? myLocation;
  final double height;
  @override
  State<CitizenMap> createState() => _CitizenMapState();
}

class _CitizenMapState extends State<CitizenMap> {
  final controller = MapController();
  late final tiles = mapTileProvider();
  bool offline = false;
  bool ready = false;

  List<LatLng> get _points => [
    for (final c in widget.centers)
      if (c.hasLocation) LatLng(c.lat!, c.lng!),
    ?widget.myLocation,
  ];

  CameraFit? get _fit => _points.isEmpty
      ? null
      : CameraFit.coordinates(
          coordinates: _points,
          padding: const EdgeInsets.all(48),
          maxZoom: 15,
        );

  @override
  void didUpdateWidget(CitizenMap old) {
    super.didUpdateWidget(old);
    final before = [
      for (final c in old.centers)
        if (c.hasLocation) LatLng(c.lat!, c.lng!),
      ?old.myLocation,
    ];
    if (!listEquals(before, _points)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ready && _fit != null) controller.fitCamera(_fit!);
      });
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: widget.height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(VpRadius.lg),
            child: FlutterMap(
              mapController: controller,
              options: MapOptions(
                initialCenter: laPaz,
                initialZoom: 12,
                initialCameraFit: _fit,
                onMapReady: () {
                  ready = true;
                  if (_fit != null) controller.fitCamera(_fit!);
                },
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: mapTileUrl,
                  userAgentPackageName: mapUserAgent,
                  tileProvider: tiles,
                  errorTileCallback: (_, _, _) {
                    if (!offline && mounted) setState(() => offline = true);
                  },
                ),
                MarkerLayer(
                  markers: [
                    for (final center in widget.centers.where(
                      (row) => row.hasLocation,
                    ))
                      Marker(
                        point: LatLng(center.lat!, center.lng!),
                        width: VpSize.touch,
                        height: VpSize.touch,
                        alignment: Alignment.topCenter,
                        child: Semantics(
                          button: true,
                          label: center.name,
                          child: GestureDetector(
                            onTap: () => widget.onSelect(center),
                            child: Icon(
                              center.canBook
                                  ? Icons.location_on
                                  : Icons.location_off_outlined,
                              size: 44,
                              color: center.canBook
                                  ? VpColors.mapOpen
                                  : VpColors.mapClosed,
                              shadows: const [
                                Shadow(color: Color(0x55000000), blurRadius: 6),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (widget.myLocation != null)
                      Marker(
                        point: widget.myLocation!,
                        width: 24,
                        height: 24,
                        child: Semantics(
                          label: 'Tu ubicación',
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF1B5E9E),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const OsmAttribution(),
              ],
            ),
          ),
        ),
        const SizedBox(height: VpSpace.xs),
        Wrap(
          spacing: VpSpace.md,
          children: [
            _legend(Icons.location_on, c.brand, 'Vacunación con cita'),
            _legend(
              Icons.location_off_outlined,
              c.textMuted,
              'Sin servicio de vacunación',
            ),
          ],
        ),
        if (offline)
          Padding(
            padding: const EdgeInsets.only(top: VpSpace.xs),
            child: const Notice(
              'Sin conexión: el mapa muestra solo las zonas ya guardadas. '
              'La lista sigue disponible.',
              tone: VpTone.offline,
            ),
          ),
      ],
    );
  }

  Widget _legend(IconData icon, Color color, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: color, size: 18),
      const SizedBox(width: VpSpace.xxs),
      Text(text, style: context.vpText.bodySmall),
    ],
  );
}
