import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_application_1/components/bottonbar.dart';
import 'package:flutter_application_1/components/maps.dart';
import 'package:flutter_application_1/components/perfil.dart';
import 'package:flutter_application_1/components/puestos.dart';
import 'package:flutter_application_1/flutter/services/api_config.dart';
import 'package:flutter_application_1/flutter/widgets/sectionpage.dart';

class Index extends StatefulWidget {
  const Index({super.key});

  @override
  State<Index> createState() => _IndexState();
}

class _IndexState extends State<Index> {
  int _selectedIndex = 0;
  String _userName = "Explorador";
  int _unreadNotif = 0;
  late Future<Map<String, List<Map<String, dynamic>>>> futureSecciones;

  @override
  void initState() {
    super.initState();
    _cargarUsuario();
    _cargarUnreadNotif();
    futureSecciones = fetchSecciones();
  }

  Future<void> _cargarUnreadNotif() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString("token") ?? prefs.getString("userId") ?? "1";
      final res = await http
          .get(Uri.parse("${ApiConfig.notificacionesUrl}/$uid"))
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

  Future<void> _cargarUsuario() async {
    final prefs = await SharedPreferences.getInstance();
    final nombre = prefs.getString("nombre");
    if (nombre != null && nombre.isNotEmpty && mounted) {
      setState(() {
        _userName = nombre.split(" ")[0]; // Primer nombre
      });
    }
  }

  Future<Map<String, List<Map<String, dynamic>>>> fetchSecciones() async {
    try {
      final response = await http
          .get(Uri.parse(ApiConfig.lugaresUrl))
          .timeout(ApiConfig.requestTimeout);

      if (response.statusCode == 200) {
        final List data = json.decode(response.body);
        final Map<String, List<Map<String, dynamic>>> secciones = {};
        for (var lugar in data) {
          final seccion = lugar["seccion"]?.toString() ?? "Recomendados";
          secciones.putIfAbsent(seccion, () => []);
          secciones[seccion]!.add(Map<String, dynamic>.from(lugar));
        }
        return secciones;
      }
    } catch (_) {
      // Si la API no responde o la base de datos está offline, mostramos datos de muestra para no bloquear la app
    }
    return _getFallbackSecciones();
  }

  Map<String, List<Map<String, dynamic>>> _getFallbackSecciones() {
    return {
      "Destacados de Hoy 🔥": [
        {
          "nombre": "Tacos El Pastorcito",
          "categoria": "Tacos & Carnes",
          "rating": 4.9,
          "distancia": "0.8 km",
          "imagen": "https://images.unsplash.com/photo-1551504734-5ee1c4a1479b?w=500&auto=format&fit=crop&q=60",
          "url": "https://google.com/maps",
          "seccion": "Destacados de Hoy 🔥"
        },
        {
          "nombre": "Burger Station 3M",
          "categoria": "Hamburguesas Artesanales",
          "rating": 4.8,
          "distancia": "1.2 km",
          "imagen": "https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500&auto=format&fit=crop&q=60",
          "url": "https://google.com/maps",
          "seccion": "Destacados de Hoy 🔥"
        },
        {
          "nombre": "Pizzería Bella Napoli",
          "categoria": "Pizza al Horno",
          "rating": 4.7,
          "distancia": "2.0 km",
          "imagen": "https://images.unsplash.com/photo-1513104890138-7c749659a591?w=500&auto=format&fit=crop&q=60",
          "url": "https://google.com/maps",
          "seccion": "Destacados de Hoy 🔥"
        },
      ],
      "Cerca de ti 📍": [
        {
          "nombre": "Gorditas Doña Mary",
          "categoria": "Comida Mexicana",
          "rating": 4.9,
          "distancia": "0.3 km",
          "imagen": "https://images.unsplash.com/photo-1565299585323-38d6b0865b47?w=500&auto=format&fit=crop&q=60",
          "url": "https://google.com/maps",
          "seccion": "Cerca de ti 📍"
        },
        {
          "nombre": "Café Central Rioverde",
          "categoria": "Cafetería & Panadería",
          "rating": 4.6,
          "distancia": "0.5 km",
          "imagen": "https://images.unsplash.com/photo-1501339847302-ac426a4a7cbb?w=500&auto=format&fit=crop&q=60",
          "url": "https://google.com/maps",
          "seccion": "Cerca de ti 📍"
        },
      ],
    };
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    if (!await canLaunchUrl(uri)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el enlace del lugar')),
        );
      }
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _buildCard(Map<String, dynamic> r) {
    const primaryColor = Color(0xFF10B981);
    final String imagen = r["imagen"]?.toString() ?? "";
    final String nombre = r["nombre"]?.toString() ?? "Lugar";
    final String categoria = r["categoria"]?.toString() ?? "";
    final dynamic rating = r["rating"] ?? 5.0;
    final String distancia = r["distancia"]?.toString() ?? "";
    final String url = r["url"]?.toString() ?? "";

    return InkWell(
      onTap: () {
        if (url.isNotEmpty) _openUrl(url);
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 200,
        margin: const EdgeInsets.only(right: 14, bottom: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(color: const Color(0xFFF1F5F9)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Imagen con badge de rating
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                  child: imagen.isNotEmpty
                      ? Image.network(
                          imagen,
                          height: 125,
                          width: 200,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) => Container(
                            height: 125,
                            width: 200,
                            color: const Color(0xFFF1F5F9),
                            child: const Icon(
                              Icons.restaurant_rounded,
                              size: 40,
                              color: primaryColor,
                            ),
                          ),
                        )
                      : Container(
                          height: 125,
                          width: 200,
                          color: const Color(0xFFF1F5F9),
                          child: const Icon(
                            Icons.restaurant_rounded,
                            size: 40,
                            color: primaryColor,
                          ),
                        ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star_rounded, color: Colors.amber, size: 14),
                        const SizedBox(width: 3),
                        Text(
                          "$rating",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nombre,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    categoria,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.near_me_rounded,
                        color: primaryColor,
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        distancia,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: primaryColor,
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
  }

  Widget _buildHomeView() {
    const primaryColor = Color(0xFF10B981);

    return RefreshIndicator(
      onRefresh: () async {
        setState(() {
          futureSecciones = fetchSecciones();
        });
      },
      color: primaryColor,
      child: FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
        future: futureSecciones,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
              ),
            );
          }

          final secciones = snapshot.data ?? {};

          return ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            children: [
              // Barra de Saludo y Búsqueda
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "¡Hola, $_userName! 👋",
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 3),
                              const Text(
                                "¿Qué te gustaría comer hoy?",
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF59E0B).withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.notifications_outlined,
                                  color: Color(0xFFF59E0B),
                                  size: 20,
                                ),
                              ),
                              if (_unreadNotif > 0)
                                Positioned(
                                  top: -3,
                                  right: -3,
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFEF4444),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Text(
                                      _unreadNotif > 9 ? "9+" : "$_unreadNotif",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          onPressed: () async {
                            await Navigator.pushNamed(context, "/notificaciones");
                            _cargarUnreadNotif();
                          },
                        ),
                        IconButton(
                          icon: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: primaryColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.account_balance_wallet_rounded,
                              color: primaryColor,
                              size: 20,
                            ),
                          ),
                          onPressed: () => Navigator.pushNamed(context, "/cartera"),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => setState(() => _selectedIndex = 3),
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: primaryColor, width: 2),
                            ),
                            child: const CircleAvatar(
                              radius: 20,
                              backgroundImage: NetworkImage(
                                "https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?w=150&auto=format&fit=crop&q=80",
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Input decorativo de búsqueda que lleva a la pestaña de Puestos
                    GestureDetector(
                      onTap: () => setState(() => _selectedIndex = 1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.02),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.search_rounded, color: Color(0xFF94A3B8), size: 22),
                            SizedBox(width: 10),
                            Text(
                              "Buscar restaurantes, tacos, café...",
                              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // Secciones Dinámicas
              ...secciones.entries.map((entry) {
                final titulo = entry.key;
                final lugares = entry.value;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            titulo,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => SectionPage(
                                    title: titulo,
                                    items: lugares,
                                    openUrl: _openUrl,
                                  ),
                                ),
                              );
                            },
                            child: const Text(
                              'Ver todo',
                              style: TextStyle(
                                color: primaryColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 220,
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        scrollDirection: Axis.horizontal,
                        itemCount: lugares.length,
                        itemBuilder: (context, index) => _buildCard(lugares[index]),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                );
              }),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Lista de pantallas para cada tab del BottomBar
    final List<Widget> pages = [
      _buildHomeView(),
      const PuestosPage(),
      const YelpPuestosPage(),
      const PerfilWidget(),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: IndexedStack(
          index: _selectedIndex,
          children: pages,
        ),
      ),
      bottomNavigationBar: BottombarComp(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
      ),
    );
  }
}
