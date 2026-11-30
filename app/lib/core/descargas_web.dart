import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

/// Arma un blob y dispara un enlace de descarga: no necesita servidor.
Future<bool> descargarArchivo(
  String nombre,
  Uint8List bytes,
  String tipo,
) async {
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: tipo),
  );
  final url = web.URL.createObjectURL(blob);
  final enlace = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = nombre;
  enlace.click();
  web.URL.revokeObjectURL(url);
  return true;
}
