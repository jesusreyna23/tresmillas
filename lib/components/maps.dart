import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class YelpPuestosPage extends StatefulWidget {
  const YelpPuestosPage({super.key});

  @override
  State<YelpPuestosPage> createState() => _YelpPuestosPageState();
}

class _YelpPuestosPageState extends State<YelpPuestosPage> {
  List<dynamic> _puestos = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchYelp();
  }

  Future<void> _fetchYelp() async {
    setState(() => _isLoading = true);

    try {
      final response = await http
          .get(
            Uri.parse(
              "https://api.yelp.com/v3/businesses/search?term=food&latitude=21.93&longitude=-99.99&radius=5000&limit=10",
            ),
            headers: {
              "Authorization": "Bearer TU_API_KEY_YELP",
            },
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          setState(() {
            _puestos = data["businesses"] ?? [];
            _isLoading = false;
          });
        }
      } else {
        _loadFallbackData();
      }
    } catch (e) {
      _loadFallbackData();
    }
  }

  void _loadFallbackData() {
    final fallback = [
      {
        "name": "Restaurante El Campanario",
        "categories": [
          {"title": "Cocina Tradicional"}
        ],
        "location": {"address1": "Calle Porfirio Díaz #214, Centro"},
        "rating": 4.8,
      },
      {
        "name": "Mariscos El Farolito",
        "categories": [
          {"title": "Marisquería y Mariscos"}
        ],
        "location": {"address1": "Boulevard Universitario #501"},
        "rating": 4.6,
      },
      {
        "name": "Asador La Brasa Norteña",
        "categories": [
          {"title": "Cortes y Parrilladas"}
        ],
        "location": {"address1": "Carretera Rioverde - Cd. Fernández #80"},
        "rating": 4.9,
      },
      {
        "name": "Antojitos Doña Lety",
        "categories": [
          {"title": "Gorditas y Enchiladas"}
        ],
        "location": {"address1": "Mercado Cristóbal Colón, Local 18"},
        "rating": 4.7,
      },
    ];

    if (mounted) {
      setState(() {
        _puestos = fallback;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF10B981);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text("Explorar en el Mapa"),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
              ),
            )
          : RefreshIndicator(
              onRefresh: _fetchYelp,
              color: primaryColor,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                itemCount: _puestos.length,
                itemBuilder: (context, index) {
                  final puesto = _puestos[index];
                  final name = puesto["name"] ?? "Negocio";
                  final category = (puesto["categories"] != null && (puesto["categories"] as List).isNotEmpty)
                      ? puesto["categories"][0]["title"]
                      : "Comida";
                  final address = (puesto["location"] != null && puesto["location"]["address1"] != null)
                      ? puesto["location"]["address1"]
                      : "Ubicación disponible";
                  final rating = puesto["rating"] ?? 4.5;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                      border: Border.all(color: const Color(0xFFF1F5F9)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: primaryColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.pin_drop_rounded,
                              color: primaryColor,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  address,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
                                    const Icon(Icons.star_rounded, color: Colors.amber, size: 16),
                                    const SizedBox(width: 3),
                                    Text(
                                      "$rating",
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFFB45309),
                                      ),
                                    ),
                                  ],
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
    );
  }
}
