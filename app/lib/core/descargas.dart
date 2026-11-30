/// Entrega un archivo al usuario. En la web lo descarga el navegador; en el
/// resto de plataformas todavía no hay destino, y quien llama decide el
/// respaldo (copiar al portapapeles, avisar, etc.).
export 'descargas_stub.dart'
    if (dart.library.js_interop) 'descargas_web.dart';
