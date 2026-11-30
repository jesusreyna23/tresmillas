import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_application_1/flutter/services/api_config.dart';
import 'puestol.dart';

class PuestosPage extends StatefulWidget {
  const PuestosPage({super.key});

  @override
  State<PuestosPage> createState() => _PuestosPageState();
}

class _PuestosPageState extends State<PuestosPage> {
  List<dynamic> _puestos = [];
  List<dynamic> _filtered = [];
  bool _isLoading = true;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchPuestos();
    _searchCtrl.addListener(_onSearchChanged);
  }

  // -------------------------------------------------------------
  // Obtener puestos desde la API Backend (con fallback de seguridad)
  // -------------------------------------------------------------
  Future<void> _fetchPuestos() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // 1. Intentar obtener los puestos desde la API de nuestro servidor MySQL
      final response = await http
          .get(Uri.parse(ApiConfig.puestosUrl))
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is List && mounted) {
          setState(() {
            _puestos = data;
            _filtered = data;
            _isLoading = false;
          });
          return;
        }
      }
    } catch (_) {
      // En caso de que el backend esté offline, usamos datos de respaldo locales
    }

    // 2. Si falló la API backend, cargar fallback
    _loadFallbackData();
  }

  void _loadFallbackData() {
    final fallbackList = [
      {
        "nombre": "Tacos El Güero",
        "categoria": "Taquería Mexicana",
        "direccion": "Plaza Principal #12, Centro",
        "telefono": "4871234567",
        "rating": 4.8,
        "distancia": "0.5 km",
        "url": "https://maps.google.com/?q=Tacos+El+Guero+Rioverde"
      },
      {
        "nombre": "Hamburguesas & Snacks La Estación",
        "categoria": "Comida Rápida",
        "direccion": "Av. Constitución #104",
        "telefono": "4879876543",
        "rating": 4.7,
        "distancia": "1.1 km",
        "url": "https://maps.google.com/?q=Hamburguesas+La+Estacion+Rioverde"
      },
      {
        "nombre": "Pizzería San Ángel",
        "categoria": "Pizzería Italiana",
        "direccion": "Calle Morelos #302",
        "telefono": "4875551234",
        "rating": 4.9,
        "distancia": "1.4 km",
        "url": "https://maps.google.com/?q=Pizzeria+San+Angel+Rioverde"
      },
      {
        "nombre": "Café y Postres La Esquina",
        "categoria": "Cafetería",
        "direccion": "Hidalgo #45",
        "telefono": "4874447890",
        "rating": 4.6,
        "distancia": "0.3 km",
        "url": "https://maps.google.com/?q=Cafe+La+Esquina+Rioverde"
      },
      {
        "nombre": "Tortas y Lonches Don Pepe",
        "categoria": "Tortas y Lonches",
        "direccion": "Madero #88",
        "telefono": "4873332145",
        "rating": 4.8,
        "distancia": "0.7 km",
        "url": "https://maps.google.com/?q=Tortas+Don+Pepe+Rioverde"
      },
    ];

    if (mounted) {
      setState(() {
        _puestos = fallbackList;
        _filtered = fallbackList;
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged() {
    final query = _searchCtrl.text.toLowerCase().trim();
    setState(() {
      if (query.isEmpty) {
        _filtered = _puestos;
      } else {
        _filtered = _puestos.where((p) {
          final name = (p["nombre"] ?? p["name"] ?? "").toString().toLowerCase();
          final category = (p["categoria"] ??
                  ((p["categories"] != null && (p["categories"] as List).isNotEmpty)
                      ? p["categories"][0]["name"]
                      : ""))
              .toString()
              .toLowerCase();
          final address = (p["direccion"] ??
                  (p["location"] != null && p["location"]["address"] != null
                      ? p["location"]["address"]
                      : ""))
              .toString()
              .toLowerCase();

          return name.contains(query) || category.contains(query) || address.contains(query);
        }).toList();
      }
    });
  }

  // -------------------------------------------------------------
  // Diálogo para Agregar Nuevo Puesto a la API
  // -------------------------------------------------------------
  void _mostrarDialogoAgregarPuesto() {
    final formKey = GlobalKey<FormState>();
    final nombreCtrl = TextEditingController();
    final categoriaCtrl = TextEditingController(text: "Taquería Mexicana");
    final direccionCtrl = TextEditingController(text: "Rioverde, S.L.P.");
    final telefonoCtrl = TextEditingController();
    bool isSubmitting = false;

    final List<String> categoriasRapidas = [
      "Taquería Mexicana",
      "Comida Rápida",
      "Pizzería Italiana",
      "Cafetería",
      "Tortas y Lonches",
      "Antojitos Mexicanos",
      "Mariscos",
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: EdgeInsets.only(
                top: 20,
                left: 20,
                right: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Encabezado
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.add_business_rounded,
                                  color: Color(0xFF10B981),
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Text(
                                "Agregar Nuevo Puesto",
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, color: Color(0xFF94A3B8)),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Campo: Nombre
                      const Text(
                        "Nombre del puesto *",
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF334155)),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: nombreCtrl,
                        decoration: InputDecoration(
                          hintText: "Ej. Tacos El Paisa",
                          prefixIcon: const Icon(Icons.store_rounded, color: Color(0xFF10B981), size: 20),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return "Ingresa el nombre del puesto";
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),

                      // Categoría con chips de selección rápida
                      const Text(
                        "Categoría *",
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF334155)),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: categoriaCtrl,
                        decoration: InputDecoration(
                          hintText: "Ej. Taquería, Cafetería, etc.",
                          prefixIcon: const Icon(Icons.category_rounded, color: Color(0xFF10B981), size: 20),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return "Ingresa la categoría";
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 8),

                      // Chips de sugerencia
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: categoriasRapidas.map((cat) {
                            final isSelected = categoriaCtrl.text == cat;
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(cat),
                                labelStyle: TextStyle(
                                  fontSize: 11,
                                  color: isSelected ? Colors.white : const Color(0xFF475569),
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                ),
                                selected: isSelected,
                                selectedColor: const Color(0xFF10B981),
                                backgroundColor: const Color(0xFFF1F5F9),
                                onSelected: (_) {
                                  setModalState(() {
                                    categoriaCtrl.text = cat;
                                  });
                                },
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Campo: Dirección
                      const Text(
                        "Dirección / Ubicación",
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF334155)),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: direccionCtrl,
                        decoration: InputDecoration(
                          hintText: "Ej. Calle Morelos #105, Centro",
                          prefixIcon: const Icon(Icons.location_on_rounded, color: Color(0xFF10B981), size: 20),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Campo: Teléfono
                      const Text(
                        "Teléfono (opcional)",
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF334155)),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: telefonoCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          hintText: "Ej. 4871234567",
                          prefixIcon: const Icon(Icons.phone_rounded, color: Color(0xFF10B981), size: 20),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Botón Enviar
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  if (!formKey.currentState!.validate()) return;

                                  final scaffoldMessenger = ScaffoldMessenger.of(context);
                                  final navigator = Navigator.of(ctx);

                                  setModalState(() {
                                    isSubmitting = true;
                                  });

                                  try {
                                    final response = await http
                                        .post(
                                          Uri.parse(ApiConfig.puestosUrl),
                                          headers: {"Content-Type": "application/json"},
                                          body: json.encode({
                                            "nombre": nombreCtrl.text.trim(),
                                            "categoria": categoriaCtrl.text.trim(),
                                            "direccion": direccionCtrl.text.trim(),
                                            "telefono": telefonoCtrl.text.trim(),
                                            "rating": 5.0,
                                            "distancia": "0.4 km",
                                          }),
                                        )
                                        .timeout(const Duration(seconds: 8));

                                    if (response.statusCode == 201 || response.statusCode == 200) {
                                      navigator.pop();
                                      scaffoldMessenger.showSnackBar(
                                        const SnackBar(
                                          content: Text("¡Puesto agregado con éxito! 🎉"),
                                          backgroundColor: Color(0xFF10B981),
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                      if (mounted) {
                                        _fetchPuestos();
                                      }
                                    } else {
                                      final err = json.decode(response.body);
                                      final msg = err["message"] ?? "Error al registrar el puesto";
                                      scaffoldMessenger.showSnackBar(
                                        SnackBar(
                                          content: Text(msg),
                                          backgroundColor: Colors.redAccent,
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    scaffoldMessenger.showSnackBar(
                                      const SnackBar(
                                        content: Text("No se pudo conectar con el servidor backend"),
                                        backgroundColor: Colors.orange,
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  } finally {
                                    setModalState(() {
                                      isSubmitting = false;
                                    });
                                  }
                                },
                          child: isSubmitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Text(
                                  "Guardar Puesto",
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF10B981);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text("Puestos de Comida"),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline_rounded, color: primaryColor, size: 28),
            tooltip: "Agregar Puesto",
            onPressed: _mostrarDialogoAgregarPuesto,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _mostrarDialogoAgregarPuesto,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_business_rounded),
        label: const Text("Agregar Puesto", style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: "Buscar por nombre, categoría o calle...",
                hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF94A3B8)),
                prefixIcon: const Icon(Icons.search, color: primaryColor, size: 22),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () => _searchCtrl.clear(),
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _fetchPuestos,
                    color: primaryColor,
                    child: PuestosWidget(
                      puestos: _filtered,
                      onRefresh: _fetchPuestos,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
