import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_application_1/flutter/services/api_config.dart';

class PuestosWidget extends StatelessWidget {
  final List<dynamic> puestos;
  final VoidCallback? onRefresh;

  const PuestosWidget({super.key, required this.puestos, this.onRefresh});

  Future<void> _openMapOrUrl(BuildContext context, String? url, String query) async {
    final finalUrl = (url != null && url.isNotEmpty)
        ? url
        : "https://maps.google.com/?q=${Uri.encodeComponent(query)}";
    final uri = Uri.parse(finalUrl);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("No se pudo abrir el mapa")),
          );
        }
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("No se pudo abrir el enlace")),
        );
      }
    }
  }

  void _abrirDetalleTienda(
    BuildContext context,
    dynamic puesto,
    String name,
    String address,
    String category,
    String? url,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _TiendaDetalleSheet(
        puesto: Map<String, dynamic>.from(puesto as Map),
        name: name,
        address: address,
        category: category,
        onOpenMap: () => _openMapOrUrl(context, url, "$name $address"),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (puestos.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.search_off_rounded, size: 64, color: Colors.grey[400]),
              const SizedBox(height: 12),
              Text(
                "No se encontraron puestos",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                "Intenta con otra búsqueda o agrega un nuevo puesto con el botón (+)",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: puestos.length,
      itemBuilder: (context, index) {
        final puesto = puestos[index];

        // Nombre
        final name = (puesto["nombre"] ?? puesto["name"] ?? "Puesto Local").toString();

        // Dirección
        String address = "Rioverde, S.L.P.";
        if (puesto["direccion"] != null && puesto["direccion"].toString().isNotEmpty) {
          address = puesto["direccion"].toString();
        } else if (puesto["location"] != null && puesto["location"]["address"] != null) {
          address = puesto["location"]["address"].toString();
        }

        // Categoría
        String category = "Comida y Restaurante";
        if (puesto["categoria"] != null && puesto["categoria"].toString().isNotEmpty) {
          category = puesto["categoria"].toString();
        } else if (puesto["categories"] != null && (puesto["categories"] as List).isNotEmpty) {
          category = puesto["categories"][0]["name"].toString();
        }

        // Teléfono
        final telefono = puesto["telefono"]?.toString() ?? "";

        // Rating
        final rating = puesto["rating"]?.toString() ?? "5.0";

        // Distancia
        final distancia = puesto["distancia"]?.toString() ?? "0.5 km";

        // URL para mapa
        final url = puesto["url"]?.toString();

        return InkWell(
          onTap: () => _abrirDetalleTienda(context, puesto, name, address, category, url),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
              border: Border.all(color: const Color(0xFFF1F5F9)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.store_mall_directory_rounded,
                      color: Color(0xFF10B981),
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.star_rounded, size: 13, color: Color(0xFFD97706)),
                                  const SizedBox(width: 2),
                                  Text(
                                    rating,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF92400E),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF94A3B8)),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                address,
                                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        if (telefono.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              const Icon(Icons.phone_outlined, size: 13, color: Color(0xFF94A3B8)),
                              const SizedBox(width: 4),
                              Text(
                                telefono,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                category,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              distancia,
                              style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 14,
                      color: Color(0xFFCBD5E1),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TiendaDetalleSheet extends StatefulWidget {
  final Map<String, dynamic> puesto;
  final String name;
  final String address;
  final String category;
  final VoidCallback onOpenMap;

  const _TiendaDetalleSheet({
    required this.puesto,
    required this.name,
    required this.address,
    required this.category,
    required this.onOpenMap,
  });

  @override
  State<_TiendaDetalleSheet> createState() => _TiendaDetalleSheetState();
}

class _TiendaDetalleSheetState extends State<_TiendaDetalleSheet> {
  List<Map<String, dynamic>> _productos = [];
  bool _loading = true;
  bool _comprando = false;

  @override
  void initState() {
    super.initState();
    _cargarProductos();
  }

  Future<void> _cargarProductos() async {
    final tiendaId = widget.puesto["id"];
    if (tiendaId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      final res = await http
          .get(Uri.parse("${ApiConfig.tiendasUrl}/$tiendaId/productos"))
          .timeout(ApiConfig.requestTimeout);
      if (res.statusCode == 200) {
        final List data = json.decode(res.body);
        if (mounted) {
          setState(() {
            _productos = List<Map<String, dynamic>>.from(data);
            _loading = false;
          });
          return;
        }
      }
    } catch (_) {}

    if (mounted) setState(() => _loading = false);
  }

  Future<void> _comprarProducto(Map<String, dynamic> prod) async {
    int cantidad = 1;
    final precio = double.tryParse(prod["precio"]?.toString() ?? "0") ?? 0.0;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text("Comprar ${prod["nombre"]}"),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Tienda: ${widget.name}", style: const TextStyle(color: Color(0xFF64748B), fontSize: 13)),
              const SizedBox(height: 8),
              Text(
                "Precio unitario: \$${precio.toStringAsFixed(2)} MXN",
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text("Cantidad:", style: TextStyle(fontWeight: FontWeight.w600)),
                  Row(
                    children: [
                      IconButton(
                        onPressed: cantidad > 1 ? () => setDlgState(() => cantidad--) : null,
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text("$cantidad", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      IconButton(
                        onPressed: () => setDlgState(() => cantidad++),
                        icon: const Icon(Icons.add_circle_outline, color: Color(0xFF10B981)),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text("Total a pagar:", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  Text(
                    "\$${(precio * cantidad).toStringAsFixed(2)} MXN",
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF10B981)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                "Se descontará de tu Cartera y se notificará al vendedor.",
                style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancelar")),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text("Confirmar Compra"),
            ),
          ],
        ),
      ),
    );

    if (confirmar != true) return;

    setState(() => _comprando = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getString("token") ?? prefs.getString("userId") ?? "1";

      final res = await http
          .post(
            Uri.parse(ApiConfig.comprasUrl),
            headers: {"Content-Type": "application/json"},
            body: json.encode({
              "comprador_id": int.tryParse(userId) ?? userId,
              "producto_id": prod["id"],
              "cantidad": cantidad,
              "metodo_pago": "cartera",
            }),
          )
          .timeout(ApiConfig.requestTimeout);

      final data = json.decode(res.body);
      if (mounted) {
        setState(() => _comprando = false);
        if (res.statusCode == 201 && data["status"] == "ok") {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("¡Compra exitosa! Revisa tus notificaciones 🛍️"),
              backgroundColor: const Color(0xFF10B981),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data["message"] ?? "No se pudo completar la compra"),
              backgroundColor: const Color(0xFFEF4444),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _comprando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Error de conexión al procesar la compra"),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF10B981);

    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "${widget.category} • ${widget.address}",
                        style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onOpenMap,
                  icon: const Icon(Icons.map_outlined, size: 18, color: primaryColor),
                  label: const Text("Mapa", style: TextStyle(color: primaryColor)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: primaryColor),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: primaryColor))
                : _productos.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            "Esta tienda aún no ha publicado productos con precio.",
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _productos.length,
                        itemBuilder: (context, index) {
                          final prod = _productos[index];
                          final precio = double.tryParse(prod["precio"]?.toString() ?? "0") ?? 0.0;
                          final disponible = prod["disponible"] == 1 || prod["disponible"] == true;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        prod["nombre"]?.toString() ?? "",
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                      ),
                                      if ((prod["descripcion"] ?? "").toString().isNotEmpty)
                                        Text(
                                          prod["descripcion"].toString(),
                                          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                        ),
                                      const SizedBox(height: 4),
                                      Text(
                                        "\$${precio.toStringAsFixed(2)} MXN",
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: primaryColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                ElevatedButton(
                                  onPressed: (!disponible || _comprando) ? null : () => _comprarProducto(prod),
                                  style: ElevatedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  child: Text(disponible ? "Comprar" : "Agotado", style: const TextStyle(fontSize: 13)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

