import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/flutter/services/api_config.dart';

class PerfilWidget extends StatefulWidget {
  final String? nombre;
  final String? fotoUrl;

  const PerfilWidget({super.key, this.nombre, this.fotoUrl});

  @override
  State<PerfilWidget> createState() => _PerfilWidgetState();
}

class _PerfilWidgetState extends State<PerfilWidget> {
  String _userId = "1";
  String _nombre = "Usuario";
  String _email = "usuario@correo.com";
  String _fotoActual = "https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?w=150&auto=format&fit=crop&q=80";
  int _unreadNotif = 0;

  @override
  void initState() {
    super.initState();
    _cargarDatosUsuario();
  }

  Future<void> _cargarDatosUsuario() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString("token") ?? prefs.getString("userId") ?? "1";
    final savedFoto = prefs.getString("foto_url");

    if (mounted) {
      setState(() {
        _userId = uid;
        _nombre = widget.nombre ?? prefs.getString("nombre") ?? "Usuario";
        _email = prefs.getString("email") ?? "usuario@correo.com";
        if (widget.fotoUrl != null && widget.fotoUrl!.isNotEmpty) {
          _fotoActual = widget.fotoUrl!;
        } else if (savedFoto != null && savedFoto.isNotEmpty) {
          _fotoActual = savedFoto;
        }
      });
    }

    // Sincronizar datos y notificaciones no leídas con el servidor
    try {
      final res = await http
          .get(Uri.parse("${ApiConfig.usuariosUrl}/$uid"))
          .timeout(ApiConfig.requestTimeout);
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data["status"] == "ok" && data["usuario"] != null && mounted) {
          final u = data["usuario"];
          setState(() {
            _nombre = u["nombre"]?.toString() ?? _nombre;
            if (u["foto_url"] != null && u["foto_url"].toString().isNotEmpty) {
              _fotoActual = u["foto_url"].toString();
            }
          });
          await prefs.setString("nombre", _nombre);
          if (u["foto_url"] != null) {
            await prefs.setString("foto_url", u["foto_url"].toString());
          }
        }
      }
    } catch (_) {}

    await _cargarUnreadNotif();
  }

  Future<void> _cargarUnreadNotif() async {
    try {
      final res = await http
          .get(Uri.parse("${ApiConfig.notificacionesUrl}/$_userId"))
          .timeout(ApiConfig.requestTimeout);
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (mounted) {
          setState(() {
            _unreadNotif = (data["unreadCount"] as num?)?.toInt() ?? 0;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _mostrarEditarPerfil() async {
    final nombreCtrl = TextEditingController(text: _nombre);
    final fotoCtrl = TextEditingController(text: _fotoActual);
    final formKey = GlobalKey<FormState>();
    bool guardando = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text("Editar Perfil"),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nombreCtrl,
                  decoration: const InputDecoration(
                    labelText: "Nombre completo",
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? "Ingresa tu nombre" : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: fotoCtrl,
                  decoration: const InputDecoration(
                    labelText: "URL de foto de perfil (opcional)",
                    prefixIcon: Icon(Icons.image_outlined),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.pop(ctx),
              child: const Text("Cancelar"),
            ),
            ElevatedButton(
              onPressed: guardando
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => guardando = true);
                      final nuevoNombre = nombreCtrl.text.trim();
                      final nuevaFoto = fotoCtrl.text.trim();

                      try {
                        final res = await http
                            .put(
                              Uri.parse("${ApiConfig.usuariosUrl}/$_userId"),
                              headers: {"Content-Type": "application/json"},
                              body: json.encode({
                                "nombre": nuevoNombre,
                                "foto_url": nuevaFoto,
                              }),
                            )
                            .timeout(ApiConfig.requestTimeout);

                        if (res.statusCode == 200) {
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setString("nombre", nuevoNombre);
                          await prefs.setString("foto_url", nuevaFoto);
                          if (mounted) {
                            setState(() {
                              _nombre = nuevoNombre;
                              if (nuevaFoto.isNotEmpty) _fotoActual = nuevaFoto;
                            });
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text("Perfil actualizado correctamente ✅"),
                                backgroundColor: Color(0xFF10B981),
                              ),
                            );
                          }
                          return;
                        }
                      } catch (_) {}

                      setDialogState(() => guardando = false);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text("No se pudo actualizar en el servidor"),
                            backgroundColor: Color(0xFFEF4444),
                          ),
                        );
                      }
                    },
              child: guardando
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Text("Guardar"),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _cerrarSesion() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Cerrar Sesión"),
        content: const Text("¿Estás seguro de que deseas salir de tu cuenta?"),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancelar", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Cerrar Sesión"),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(context, "/login", (route) => false);
      }
    }
  }

  Widget _buildSection(
    String title,
    IconData icon,
    Color iconColor, {
    VoidCallback? onTap,
    Widget? trailingBadge,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1E293B),
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (trailingBadge != null) ...[
              trailingBadge,
              const SizedBox(width: 8),
            ],
            const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF94A3B8)),
          ],
        ),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF10B981);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text("Mi Perfil"),
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          // Tarjeta de Información de Usuario
          InkWell(
            onTap: _mostrarEditarPerfil,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 36,
                        backgroundColor: primaryColor.withOpacity(0.15),
                        backgroundImage: NetworkImage(_fotoActual),
                        onBackgroundImageError: (_, __) {},
                        child: _fotoActual.isEmpty
                            ? const Icon(Icons.person, size: 36, color: primaryColor)
                            : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: primaryColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(Icons.edit, size: 12, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _nombre,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _email,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: primaryColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            "Usuario Activo • Toca para editar",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Grupo: Mi Tienda y Ventas
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              "MI TIENDA Y VENTAS",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF94A3B8),
                letterSpacing: 0.8,
              ),
            ),
          ),
          _buildSection(
            "Registrar tienda y productos",
            Icons.storefront_rounded,
            const Color(0xFF10B981),
            onTap: () => Navigator.pushNamed(context, "/mi-tienda"),
          ),

          const SizedBox(height: 20),

          // Grupo: Cuenta y Seguridad
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              "CUENTA Y SEGURIDAD",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF94A3B8),
                letterSpacing: 0.8,
              ),
            ),
          ),
          _buildSection(
            "Seguridad de la cuenta",
            Icons.lock_outline_rounded,
            const Color(0xFF3B82F6),
            onTap: () => Navigator.pushNamed(context, "/seguridad"),
          ),
          _buildSection(
            "Métodos de pago / Cartera",
            Icons.account_balance_wallet_outlined,
            const Color(0xFF10B981),
            onTap: () => Navigator.pushNamed(context, "/cartera"),
          ),
          _buildSection(
            "Bandeja de mensajes / Notificaciones",
            Icons.notifications_active_outlined,
            const Color(0xFFF59E0B),
            trailingBadge: _unreadNotif > 0
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      "$_unreadNotif",
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  )
                : null,
            onTap: () async {
              await Navigator.pushNamed(context, "/notificaciones");
              _cargarUnreadNotif();
            },
          ),

          const SizedBox(height: 20),

          // Grupo: General
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              "PREFERENCIAS",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF94A3B8),
                letterSpacing: 0.8,
              ),
            ),
          ),
          _buildSection(
            "Centro de ayuda",
            Icons.help_outline_rounded,
            const Color(0xFF8B5CF6),
            onTap: () => Navigator.pushNamed(context, "/ayuda"),
          ),
          _buildSection(
            "Configuración",
            Icons.settings_outlined,
            const Color(0xFF64748B),
            onTap: () => Navigator.pushNamed(context, "/configuracion"),
          ),

          const SizedBox(height: 24),

          // Botón Cerrar Sesión
          OutlinedButton.icon(
            onPressed: _cerrarSesion,
            icon: const Icon(Icons.logout_rounded, color: Color(0xFFEF4444)),
            label: const Text(
              "Cerrar Sesión",
              style: TextStyle(
                color: Color(0xFFEF4444),
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: const BorderSide(color: Color(0xFFFCA5A5)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              backgroundColor: const Color(0xFFFEF2F2),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
