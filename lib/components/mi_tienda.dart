import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/flutter/services/api_config.dart';

class MiTiendaPage extends StatefulWidget {
  const MiTiendaPage({super.key});

  @override
  State<MiTiendaPage> createState() => _MiTiendaPageState();
}

class _MiTiendaPageState extends State<MiTiendaPage> {
  String _userId = "1";
  bool _isLoading = true;
  bool _isLoadingProducts = false;
  List<Map<String, dynamic>> _misTiendas = [];
  Map<String, dynamic>? _tiendaSeleccionada;
  List<Map<String, dynamic>> _productos = [];

  @override
  void initState() {
    super.initState();
    _cargarMisTiendas();
  }

  Future<void> _cargarMisTiendas() async {
    setState(() => _isLoading = true);
    final prefs = await SharedPreferences.getInstance();
    _userId = prefs.getString("token") ?? prefs.getString("userId") ?? "1";

    try {
      final res = await http
          .get(Uri.parse("${ApiConfig.usuariosUrl}/$_userId/tiendas"))
          .timeout(ApiConfig.requestTimeout);

      if (res.statusCode == 200) {
        final List data = json.decode(res.body);
        if (mounted) {
          setState(() {
            _misTiendas = List<Map<String, dynamic>>.from(data);
            if (_misTiendas.isNotEmpty) {
              _tiendaSeleccionada ??= _misTiendas.first;
              // Re-vincular con el objeto actualizado si ya había una seleccionada
              final selId = _tiendaSeleccionada?["id"];
              final match = _misTiendas.where((t) => t["id"] == selId).toList();
              _tiendaSeleccionada = match.isNotEmpty ? match.first : _misTiendas.first;
            } else {
              _tiendaSeleccionada = null;
              _productos = [];
            }
            _isLoading = false;
          });
          if (_tiendaSeleccionada != null) {
            await _cargarProductos(_tiendaSeleccionada!["id"]);
          }
          return;
        }
      }
    } catch (_) {}

    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _cargarProductos(dynamic tiendaId) async {
    setState(() => _isLoadingProducts = true);
    try {
      final res = await http
          .get(Uri.parse("${ApiConfig.tiendasUrl}/$tiendaId/productos"))
          .timeout(ApiConfig.requestTimeout);
      if (res.statusCode == 200) {
        final List data = json.decode(res.body);
        if (mounted) {
          setState(() {
            _productos = List<Map<String, dynamic>>.from(data);
            _isLoadingProducts = false;
          });
          return;
        }
      }
    } catch (_) {}

    if (mounted) setState(() => _isLoadingProducts = false);
  }

  void _mostrarDialogoRegistrarTienda() {
    final formKey = GlobalKey<FormState>();
    final nombreCtrl = TextEditingController();
    final categoriaCtrl = TextEditingController(text: "Abarrotes y Tienda");
    final direccionCtrl = TextEditingController(text: "Rioverde, S.L.P.");
    final telefonoCtrl = TextEditingController();
    final horarioCtrl = TextEditingController(text: "09:00 - 21:00");
    bool guardando = false;

    final categorias = [
      "Abarrotes y Tienda",
      "Taquería Mexicana",
      "Comida Rápida",
      "Cafetería",
      "Panadería",
      "Ropa y Accesorios",
      "Electrónica",
      "Servicios",
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text("Registrar Nueva Tienda"),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nombreCtrl,
                    decoration: const InputDecoration(
                      labelText: "Nombre de la tienda *",
                      prefixIcon: Icon(Icons.storefront_rounded),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? "El nombre es obligatorio" : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: categorias.contains(categoriaCtrl.text) ? categoriaCtrl.text : categorias.first,
                    decoration: const InputDecoration(
                      labelText: "Categoría",
                      prefixIcon: Icon(Icons.category_outlined),
                    ),
                    items: categorias.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                    onChanged: (val) {
                      if (val != null) categoriaCtrl.text = val;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: direccionCtrl,
                    decoration: const InputDecoration(
                      labelText: "Dirección",
                      prefixIcon: Icon(Icons.location_on_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: telefonoCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: "Teléfono de contacto",
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: horarioCtrl,
                    decoration: const InputDecoration(
                      labelText: "Horario",
                      prefixIcon: Icon(Icons.access_time_rounded),
                    ),
                  ),
                ],
              ),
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

                      try {
                        final res = await http
                            .post(
                              Uri.parse(ApiConfig.puestosUrl),
                              headers: {"Content-Type": "application/json"},
                              body: json.encode({
                                "usuario_id": int.tryParse(_userId) ?? _userId,
                                "nombre": nombreCtrl.text.trim(),
                                "categoria": categoriaCtrl.text.trim(),
                                "direccion": direccionCtrl.text.trim(),
                                "telefono": telefonoCtrl.text.trim(),
                                "horario": horarioCtrl.text.trim(),
                                "seccion": "Tiendas",
                              }),
                            )
                            .timeout(ApiConfig.requestTimeout);

                        if (res.statusCode == 201 || res.statusCode == 200) {
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _cargarMisTiendas();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text("¡Tienda registrada con éxito! Ahora agrega tus productos."),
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
                            content: Text("Error al registrar la tienda"),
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
                  : const Text("Registrar Tienda"),
            ),
          ],
        ),
      ),
    );
  }

  void _mostrarDialogoProducto({Map<String, dynamic>? productoEditar}) {
    if (_tiendaSeleccionada == null) return;
    final bool isEdit = productoEditar != null;
    final formKey = GlobalKey<FormState>();
    final nombreCtrl = TextEditingController(text: isEdit ? (productoEditar["nombre"] ?? "") : "");
    final descCtrl = TextEditingController(text: isEdit ? (productoEditar["descripcion"] ?? "") : "");
    final precioCtrl = TextEditingController(
      text: isEdit ? (productoEditar["precio"]?.toString() ?? "") : "",
    );
    bool disponible = isEdit ? (productoEditar["disponible"] == 1 || productoEditar["disponible"] == true) : true;
    bool guardando = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isEdit ? "Editar Producto" : "Agregar Producto"),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nombreCtrl,
                    decoration: const InputDecoration(
                      labelText: "Nombre del producto *",
                      prefixIcon: Icon(Icons.shopping_bag_outlined),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? "Ingresa el nombre" : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: precioCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: "Precio (MXN) *",
                      prefixIcon: Icon(Icons.attach_money_rounded),
                    ),
                    validator: (v) {
                      final p = double.tryParse((v ?? "").replaceAll(",", "."));
                      if (p == null || p <= 0) return "Ingresa un precio válido";
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: "Descripción (opcional)",
                      prefixIcon: Icon(Icons.description_outlined),
                    ),
                  ),
                  if (isEdit) ...[
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: const Color(0xFF10B981),
                      title: const Text("Disponible para venta"),
                      value: disponible,
                      onChanged: (v) => setDialogState(() => disponible = v),
                    ),
                  ],
                ],
              ),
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
                      final precio = double.parse(precioCtrl.text.replaceAll(",", "."));

                      try {
                        final http.Response res;
                        if (isEdit) {
                          res = await http
                              .put(
                                Uri.parse("${ApiConfig.productosUrl}/${productoEditar["id"]}"),
                                headers: {"Content-Type": "application/json"},
                                body: json.encode({
                                  "nombre": nombreCtrl.text.trim(),
                                  "descripcion": descCtrl.text.trim(),
                                  "precio": precio,
                                  "disponible": disponible,
                                }),
                              )
                              .timeout(ApiConfig.requestTimeout);
                        } else {
                          res = await http
                              .post(
                                Uri.parse("${ApiConfig.tiendasUrl}/${_tiendaSeleccionada!["id"]}/productos"),
                                headers: {"Content-Type": "application/json"},
                                body: json.encode({
                                  "usuario_id": int.tryParse(_userId) ?? _userId,
                                  "nombre": nombreCtrl.text.trim(),
                                  "descripcion": descCtrl.text.trim(),
                                  "precio": precio,
                                }),
                              )
                              .timeout(ApiConfig.requestTimeout);
                        }

                        if (res.statusCode == 200 || res.statusCode == 201) {
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _cargarProductos(_tiendaSeleccionada!["id"]);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(isEdit ? "Producto actualizado ✅" : "Producto agregado ✅"),
                                backgroundColor: const Color(0xFF10B981),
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
                            content: Text("Error al guardar el producto"),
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
                  : Text(isEdit ? "Guardar cambios" : "Agregar Producto"),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _eliminarProducto(int productoId) async {
    try {
      final res = await http.delete(Uri.parse("${ApiConfig.productosUrl}/$productoId"));
      if (res.statusCode == 200 && _tiendaSeleccionada != null) {
        await _cargarProductos(_tiendaSeleccionada!["id"]);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Producto eliminado")),
          );
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF10B981);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text("Mi Tienda y Productos"),
        actions: [
          IconButton(
            tooltip: "Registrar otra tienda",
            icon: const Icon(Icons.add_business_rounded, color: primaryColor),
            onPressed: _mostrarDialogoRegistrarTienda,
          ),
        ],
      ),
      floatingActionButton: _tiendaSeleccionada != null
          ? FloatingActionButton.extended(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              onPressed: () => _mostrarDialogoProducto(),
              icon: const Icon(Icons.add_rounded),
              label: const Text("Agregar Producto"),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryColor))
          : _misTiendas.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: primaryColor.withOpacity(0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.storefront_rounded, size: 58, color: primaryColor),
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          "Aún no tienes una tienda registrada",
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          "Registra tu tienda o negocio para publicar productos con precios y recibir notificaciones cada vez que realices una venta.",
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, color: Color(0xFF64748B), height: 1.4),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _mostrarDialogoRegistrarTienda,
                            icon: const Icon(Icons.add_business_rounded),
                            label: const Text("Registrar Mi Tienda"),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _cargarMisTiendas,
                  color: primaryColor,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                    children: [
                      if (_misTiendas.length > 1) ...[
                        DropdownButtonFormField<int>(
                          value: _tiendaSeleccionada?["id"] as int?,
                          decoration: const InputDecoration(
                            labelText: "Selecciona una de tus tiendas",
                            prefixIcon: Icon(Icons.store_rounded),
                          ),
                          items: _misTiendas
                              .map((t) => DropdownMenuItem<int>(
                                    value: t["id"] as int,
                                    child: Text(t["nombre"]?.toString() ?? "Tienda"),
                                  ))
                              .toList(),
                          onChanged: (id) {
                            final match = _misTiendas.firstWhere((t) => t["id"] == id);
                            setState(() => _tiendaSeleccionada = match);
                            _cargarProductos(id);
                          },
                        ),
                        const SizedBox(height: 14),
                      ],
                      // Tarjeta de resumen de la tienda
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF10B981), Color(0xFF059669)],
                          ),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(Icons.store_mall_directory_rounded, color: Colors.white, size: 30),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _tiendaSeleccionada?["nombre"]?.toString() ?? "",
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    "${_tiendaSeleccionada?["categoria"] ?? ""} • ${_tiendaSeleccionada?["direccion"] ?? ""}",
                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            "Productos (${_productos.length})",
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                          ),
                          TextButton.icon(
                            onPressed: () => _mostrarDialogoProducto(),
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text("Nuevo"),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_isLoadingProducts)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator(color: primaryColor)),
                        )
                      else if (_productos.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: const Column(
                            children: [
                              Icon(Icons.inventory_2_outlined, size: 42, color: Color(0xFF94A3B8)),
                              SizedBox(height: 8),
                              Text(
                                "Sin productos registrados",
                                style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                              ),
                              SizedBox(height: 4),
                              Text(
                                "Usa el botón '+ Agregar Producto' para publicar tus productos con precio.",
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                              ),
                            ],
                          ),
                        )
                      else
                        ..._productos.map((prod) {
                          final precio = double.tryParse(prod["precio"]?.toString() ?? "0") ?? 0.0;
                          final bool disponible = prod["disponible"] == 1 || prod["disponible"] == true;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFF1F5F9)),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: primaryColor.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(Icons.local_offer_rounded, color: primaryColor, size: 22),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        prod["nombre"]?.toString() ?? "",
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                      if ((prod["descripcion"] ?? "").toString().isNotEmpty)
                                        Text(
                                          prod["descripcion"].toString(),
                                          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Text(
                                            "\$${precio.toStringAsFixed(2)} MXN",
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                              color: primaryColor,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          if (!disponible)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFEE2E2),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: const Text(
                                                "Pausado",
                                                style: TextStyle(fontSize: 10, color: Color(0xFFDC2626)),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, color: Color(0xFF64748B)),
                                  onPressed: () => _mostrarDialogoProducto(productoEditar: prod),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444)),
                                  onPressed: () => _eliminarProducto(prod["id"] as int),
                                ),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
    );
  }
}
