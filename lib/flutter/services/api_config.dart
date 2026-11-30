class ApiConfig {
  // Ajusta la dirección IP de tu servidor backend según tu entorno:
  // - Para dispositivo físico por Wi-Fi o red local: "http://192.168.68.111:3000" (IP activa en esta máquina)
  // - Para emulador Android estándar: "http://10.0.2.2:3000"
  // - Para Flutter Web / Windows / macOS local: "http://localhost:3000"
  static const String baseUrl = "http://192.168.68.111:3000";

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
}
