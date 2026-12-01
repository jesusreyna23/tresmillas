import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/flutter/services/api_config.dart';

class NotificacionesPage extends StatefulWidget {
  const NotificacionesPage({super.key});

  @override
  State<NotificacionesPage> createState() => _NotificacionesPageState();
}

class _NotificacionesPageState extends State<NotificacionesPage> {
  List<Map<String, dynamic>> _notificaciones = [];
  bool _isLoading = true;
  String _filtro = "todas"; // todas, compra, venta
  String _userId = "1";

  @override
  void initState() {
    super.initState();
    _cargarNotificaciones();
  }

  Future<void> _cargarNotificaciones() async {
    setState(() => _isLoading = true);
    final prefs = await SharedPreferences.getInstance();
    _userId = prefs.getString("token") ?? prefs.getString("userId") ?? "1";

    try {
      final url = _filtro == "todas"
          ? "${ApiConfig.notificacionesUrl}/$_userId"
          : "${ApiConfig.notificacionesUrl}/$_userId?tipo=$_filtro";
      final res = await http.get(Uri.parse(url)).timeout(ApiConfig.requestTimeout);

      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data["notificaciones"] is List && mounted) {
          setState(() {
            _notificaciones = List<Map<String, dynamic>>.from(data["notificaciones"]);
            _isLoading = false;
          });
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _marcarLeida(int id, int index) async {
    setState(() {
      _notificaciones[index]["leida"] = 1;
    });
    try {
      await http.put(Uri.parse("${ApiConfig.notificacionesUrl}/$id/leer"));
    } catch (_) {}
  }

  Future<void> _marcarTodasLeidas() async {
    try {
      final res = await http.put(
        Uri.parse("${ApiConfig.notificacionesUrl}/usuario/$_userId/leer-todas"),
      );
      if (res.statusCode == 200 && mounted) {
        setState(() {
          for (var n in _notificaciones) {
            n["leida"] = 1;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Todas las notificaciones marcadas como leídas")),
        );
      }
    } catch (_) {}
  }

  String _formatFecha(dynamic fecha) {
    if (fecha == null) return "Reciente";
    final str = fecha.toString();
    if (str.length >= 16) {
      return str.substring(0, 16).replaceAll("T", " ");
    }
    return str;
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF10B981);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text("Notificaciones"),
        actions: [
          if (_notificaciones.isNotEmpty)
            IconButton(
              tooltip: "Marcar todas como leídas",
              icon: const Icon(Icons.done_all_rounded, color: primaryColor),
              onPressed: _marcarTodasLeidas,
            ),
        ],
      ),
      body: Column(
        children: [
          // Filtros por rol (Todas, Compras, Ventas)
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                _buildFilterChip("Todas", "todas", Icons.notifications_none_rounded),
                const SizedBox(width: 8),
                _buildFilterChip("Compras", "compra", Icons.shopping_bag_outlined),
                const SizedBox(width: 8),
                _buildFilterChip("Ventas", "venta", Icons.point_of_sale_rounded),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: primaryColor))
                : RefreshIndicator(
                    onRefresh: _cargarNotificaciones,
                    color: primaryColor,
                    child: _notificaciones.isEmpty
                        ? ListView(
                            children: [
                              SizedBox(height: MediaQuery.of(context).size.height * 0.2),
                              Icon(Icons.notifications_off_outlined, size: 64, color: Colors.grey[400]),
                              const SizedBox(height: 12),
                              Center(
                                child: Text(
                                  _filtro == "todas"
                                      ? "No tienes notificaciones aún"
                                      : _filtro == "compra"
                                          ? "No tienes notificaciones de compras"
                                          : "No tienes notificaciones de ventas",
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 32),
                                child: Text(
                                  "Aquí verás avisos cuando realices una compra o cuando alguien compre en tu tienda.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _notificaciones.length,
                            itemBuilder: (context, index) {
                              final item = _notificaciones[index];
                              final tipo = (item["tipo"] ?? "sistema").toString();
                              final bool isVenta = tipo == "venta";
                              final bool isCompra = tipo == "compra";
                              final bool leida = item["leida"] == 1 || item["leida"] == true;
                              final Color accentColor = isVenta
                                  ? const Color(0xFF10B981)
                                  : isCompra
                                      ? const Color(0xFF3B82F6)
                                      : const Color(0xFFF59E0B);

                              return InkWell(
                                onTap: () {
                                  if (!leida && item["id"] != null) {
                                    _marcarLeida(item["id"] as int, index);
                                  }
                                },
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: leida ? Colors.white : accentColor.withOpacity(0.05),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: leida ? const Color(0xFFF1F5F9) : accentColor.withOpacity(0.35),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: accentColor.withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Icon(
                                          isVenta
                                              ? Icons.storefront_rounded
                                              : isCompra
                                                  ? Icons.shopping_bag_rounded
                                                  : Icons.notifications_rounded,
                                          color: accentColor,
                                          size: 22,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: accentColor.withOpacity(0.12),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    isVenta ? "VENTA" : isCompra ? "COMPRA" : "AVISO",
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.bold,
                                                      color: accentColor,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    item["titulo"]?.toString() ?? "",
                                                    style: TextStyle(
                                                      fontSize: 14,
                                                      fontWeight: leida ? FontWeight.w600 : FontWeight.bold,
                                                      color: const Color(0xFF0F172A),
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                if (!leida)
                                                  Container(
                                                    width: 8,
                                                    height: 8,
                                                    decoration: BoxDecoration(
                                                      color: accentColor,
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              item["mensaje"]?.toString() ?? "",
                                              style: const TextStyle(
                                                fontSize: 13,
                                                color: Color(0xFF475569),
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              _formatFecha(item["fecha_creacion"]),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: Color(0xFF94A3B8),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value, IconData icon) {
    final bool selected = _filtro == value;
    const primaryColor = Color(0xFF10B981);

    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() => _filtro = value);
          _cargarNotificaciones();
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? primaryColor : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: selected ? Colors.white : const Color(0xFF64748B)),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
