import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/flutter/services/api_config.dart';

// -------------------------------------------------------------
// 1. Seguridad de la Cuenta (Cambio de Contraseña)
// -------------------------------------------------------------
class SeguridadPage extends StatefulWidget {
  const SeguridadPage({super.key});

  @override
  State<SeguridadPage> createState() => _SeguridadPageState();
}

class _SeguridadPageState extends State<SeguridadPage> {
  final _formKey = GlobalKey<FormState>();
  final _actualCtrl = TextEditingController();
  final _nuevaCtrl = TextEditingController();
  final _confirmarCtrl = TextEditingController();
  bool _isSaving = false;
  bool _obscureActual = true;
  bool _obscureNueva = true;
  String _email = "";

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  Future<void> _loadInfo() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _email = prefs.getString("email") ?? "usuario@correo.com";
      });
    }
  }

  Future<void> _cambiarPassword() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getString("token") ?? prefs.getString("userId") ?? "1";

      final res = await http
          .put(
            Uri.parse("${ApiConfig.usuariosUrl}/$userId/password"),
            headers: {"Content-Type": "application/json"},
            body: json.encode({
              "currentPassword": _actualCtrl.text,
              "newPassword": _nuevaCtrl.text,
            }),
          )
          .timeout(ApiConfig.requestTimeout);

      final data = json.decode(res.body);
      if (mounted) {
        if (res.statusCode == 200 && data["status"] == "ok") {
          _actualCtrl.clear();
          _nuevaCtrl.clear();
          _confirmarCtrl.clear();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data["message"] ?? "Contraseña actualizada"),
              backgroundColor: const Color(0xFF10B981),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data["message"] ?? "Error al actualizar contraseña"),
              backgroundColor: const Color(0xFFEF4444),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("No se pudo conectar con el servidor"),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(title: const Text("Seguridad de la Cuenta")),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF3B82F6).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.verified_user_rounded, color: Color(0xFF3B82F6)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Cuenta protegida",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _email,
                        style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            "Cambiar contraseña",
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 12),
          Form(
            key: _formKey,
            child: Column(
              children: [
                TextFormField(
                  controller: _actualCtrl,
                  obscureText: _obscureActual,
                  decoration: InputDecoration(
                    labelText: "Contraseña actual",
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      icon: Icon(_obscureActual ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscureActual = !_obscureActual),
                    ),
                  ),
                  validator: (v) => (v == null || v.isEmpty) ? "Ingresa tu contraseña actual" : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _nuevaCtrl,
                  obscureText: _obscureNueva,
                  decoration: InputDecoration(
                    labelText: "Nueva contraseña",
                    prefixIcon: const Icon(Icons.vpn_key_outlined),
                    suffixIcon: IconButton(
                      icon: Icon(_obscureNueva ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscureNueva = !_obscureNueva),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.length < 6) return "Mínimo 6 caracteres";
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _confirmarCtrl,
                  obscureText: _obscureNueva,
                  decoration: const InputDecoration(
                    labelText: "Confirmar nueva contraseña",
                    prefixIcon: Icon(Icons.check_circle_outline_rounded),
                  ),
                  validator: (v) {
                    if (v != _nuevaCtrl.text) return "Las contraseñas no coinciden";
                    return null;
                  },
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _cambiarPassword,
                    child: _isSaving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Text("Actualizar contraseña"),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// 2. Centro de Ayuda
// -------------------------------------------------------------
class CentroAyudaPage extends StatelessWidget {
  const CentroAyudaPage({super.key});

  @override
  Widget build(BuildContext context) {
    final faqs = [
      {
        "q": "¿Cómo registro mi tienda y agrego productos?",
        "a": "Ve a tu Perfil y selecciona 'Mi Tienda y Productos'. Llena los datos de tu negocio y luego presiona '+ Agregar Producto' para publicar artículos con su precio.",
      },
      {
        "q": "¿Cómo funcionan las notificaciones de compra y venta?",
        "a": "Cuando compras un producto, recibes una notificación de COMPRA con el resumen de tu pedido. El dueño de la tienda recibe una notificación de VENTA con el monto acreditado.",
      },
      {
        "q": "¿Cómo recargo saldo en mi Cartera?",
        "a": "Entra a 'Métodos de pago / Cartera' desde tu Perfil o desde el ícono de cartera en Inicio, y usa tu tarjeta o Mercado Pago para recargar.",
      },
      {
        "q": "¿Puedo editar mi nombre o foto de perfil?",
        "a": "Sí, toca tu tarjeta de usuario o el ícono de editar en la sección de Perfil para actualizar tu nombre y foto.",
      },
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(title: const Text("Centro de Ayuda")),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Row(
              children: [
                Icon(Icons.support_agent_rounded, color: Colors.white, size: 38),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "¿En qué podemos ayudarte?",
                        style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 4),
                      Text(
                        "Encuentra respuestas rápidas sobre tiendas, compras y tu cuenta.",
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            "Preguntas Frecuentes",
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 10),
          ...faqs.map(
            (f) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFF1F5F9)),
              ),
              child: ExpansionTile(
                title: Text(
                  f["q"]!,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text(
                      f["a"]!,
                      style: const TextStyle(fontSize: 13, color: Color(0xFF475569), height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// 3. Configuración de la App
// -------------------------------------------------------------
class ConfiguracionPage extends StatefulWidget {
  const ConfiguracionPage({super.key});

  @override
  State<ConfiguracionPage> createState() => _ConfiguracionPageState();
}

class _ConfiguracionPageState extends State<ConfiguracionPage> {
  bool _notifCompras = true;
  bool _notifVentas = true;
  bool _ubicacionAuto = true;

  @override
  void initState() {
    super.initState();
    _cargarPrefs();
  }

  Future<void> _cargarPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _notifCompras = prefs.getBool("cfg_notif_compras") ?? true;
        _notifVentas = prefs.getBool("cfg_notif_ventas") ?? true;
        _ubicacionAuto = prefs.getBool("cfg_ubicacion_auto") ?? true;
      });
    }
  }

  Future<void> _guardarBool(String key, bool val) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, val);
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF10B981);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(title: const Text("Configuración")),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF1F5F9)),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  activeColor: primaryColor,
                  title: const Text("Alertas de compras", style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text("Recibir notificación al realizar una compra"),
                  value: _notifCompras,
                  onChanged: (v) {
                    setState(() => _notifCompras = v);
                    _guardarBool("cfg_notif_compras", v);
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  activeColor: primaryColor,
                  title: const Text("Alertas de ventas", style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text("Notificarme cuando alguien compre en mi tienda"),
                  value: _notifVentas,
                  onChanged: (v) {
                    setState(() => _notifVentas = v);
                    _guardarBool("cfg_notif_ventas", v);
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  activeColor: primaryColor,
                  title: const Text("Ubicación automática", style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text("Mostrar puestos cercanos a tu ubicación"),
                  value: _ubicacionAuto,
                  onChanged: (v) {
                    setState(() => _ubicacionAuto = v);
                    _guardarBool("cfg_ubicacion_auto", v);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF1F5F9)),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("Versión de 3 MILLAS", style: TextStyle(fontWeight: FontWeight.w600)),
                Text("v1.2.0", style: TextStyle(color: Color(0xFF64748B))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
