import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_application_1/flutter/services/api_config.dart';
import 'package:flutter_application_1/components/cartera.dart';
import 'package:flutter_application_1/components/index.dart';
import 'package:flutter_application_1/components/login.dart';
import 'package:flutter_application_1/components/maps.dart';
import 'package:flutter_application_1/components/mi_tienda.dart';
import 'package:flutter_application_1/components/notificaciones.dart';
import 'package:flutter_application_1/components/perfil.dart';
import 'package:flutter_application_1/components/perfil_funciones.dart';
import 'package:flutter_application_1/components/puestos.dart';
import 'package:flutter_application_1/components/registro.dart';
import 'package:shared_preferences/shared_preferences.dart';

void _warmUpBackend() {
  // Despierta el servidor en Render en segundo plano sin bloquear la UI
  http
      .get(Uri.parse(ApiConfig.healthUrl))
      .timeout(ApiConfig.requestTimeout)
      .then((_) {}, onError: (_) {});
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _warmUpBackend();
  final prefs = await SharedPreferences.getInstance();
  final token = prefs.getString('token');

  runApp(MyApp(token: token));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.token});
  final String? token;

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF10B981); // Emerald / Verde moderno
    const secondaryColor = Color(0xFF059669);

    return MaterialApp(
      title: '3 MILLAS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryColor,
          primary: primaryColor,
          secondary: secondaryColor,
          surface: Colors.white,
          background: const Color(0xFFF9FAFB),
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF1E293B),
          elevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
          iconTheme: IconThemeData(color: Color(0xFF1E293B)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: primaryColor, width: 2),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFEF4444)),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 0,
            backgroundColor: primaryColor,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      initialRoute: (token?.trim().isNotEmpty ?? false) ? "/index" : "/login",
      routes: {
        "/login": (context) => const LoginPage(),
        "/registro": (context) => const RegistroPage(),
        "/index": (context) => const Index(),
        "/perfil": (context) => const PerfilWidget(),
        "/mapa": (context) => const YelpPuestosPage(),
        "/puestos": (context) => const PuestosPage(),
        "/cartera": (context) => const CarteraPage(),
        "/mi-tienda": (context) => const MiTiendaPage(),
        "/notificaciones": (context) => const NotificacionesPage(),
        "/seguridad": (context) => const SeguridadPage(),
        "/ayuda": (context) => const CentroAyudaPage(),
        "/configuracion": (context) => const ConfiguracionPage(),
      },
    );
  }
}
