class ApiConfig {
  // Apunta por defecto al backend desplegado en Render.
  // Se puede sobrescribir al compilar con --dart-define=API_URL=...
  static const String _rawBaseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://tresmillas.onrender.com',
  );
  static const String baseUrl = _rawBaseUrl;

  // Timeout amplio para tolerar cold starts del plan gratuito de Render (30-50s)
  static const Duration requestTimeout = Duration(seconds: 45);

  static const String healthUrl = "$baseUrl/health";
  static const String loginUrl = "$baseUrl/login";
  static const String registroUrl = "$baseUrl/registro";
  static const String lugaresUrl = "$baseUrl/lugares";
  static const String puestosUrl = "$baseUrl/puestos";
  static const String locationUrl = "$baseUrl/location";

  // Endpoints de Mercado Pago y Cartera
  static const String procesarPagoTarjetaUrl = "$baseUrl/api/pagos/procesar-tarjeta";
  static const String crearPreferenciaUrl = "$baseUrl/api/pagos/crear-preferencia";
  static const String pagosHistorialUrl = "$baseUrl/api/pagos/historial";
  static const String pagosConfigUrl = "$baseUrl/api/pagos/config";
  static const String usuarioSaldoUrl = "$baseUrl/api/usuarios";

  // Endpoints de Perfil, Tiendas, Productos, Compras y Notificaciones
  static const String usuariosUrl = "$baseUrl/api/usuarios";
  static const String tiendasUrl = "$baseUrl/api/tiendas";
  static const String productosUrl = "$baseUrl/api/productos";
  static const String comprasUrl = "$baseUrl/api/compras";
  static const String notificacionesUrl = "$baseUrl/api/notificaciones";
}
