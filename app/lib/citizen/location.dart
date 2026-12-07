import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class LocationResult {
  const LocationResult.found(LatLng this.point) : error = null;
  const LocationResult.failed(String this.error) : point = null;
  final LatLng? point;
  final String? error;
}

const _manual = 'Puedes buscar por nombre, zona o municipio.';

Future<LocationResult> Function() currentLocation = _geolocate;

Future<LocationResult> _geolocate() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return const LocationResult.failed(
        'La ubicación del dispositivo está desactivada. $_manual',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return const LocationResult.failed(
        'No diste permiso para usar tu ubicación. $_manual',
      );
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return LocationResult.found(LatLng(p.latitude, p.longitude));
  } catch (_) {
    return const LocationResult.failed(
      'No se pudo obtener tu ubicación. $_manual',
    );
  }
}
