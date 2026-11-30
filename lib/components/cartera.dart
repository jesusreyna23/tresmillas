import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../flutter/services/api_config.dart';

class CarteraPage extends StatefulWidget {
  const CarteraPage({super.key});

  @override
  State<CarteraPage> createState() => _CarteraPageState();
}

class _CarteraPageState extends State<CarteraPage> {
  double _saldo = 450.00;
  String _userId = "1";
  String _nombre = "Usuario";
  String _email = "cliente@3millas.mx";
  bool _isLoading = false;

  final List<Map<String, dynamic>> _tarjetas = [
    {
      "tipo": "Visa",
      "numero": "**** **** **** 4242",
      "numeroLimpio": "4242424242424242",
      "titular": "JESUS REYES",
      "vence": "08/28",
      "mes": "08",
      "ano": "28",
      "cvv": "123",
      "color": [Color(0xFF1E3A8A), Color(0xFF3B82F6)],
      "predeterminada": true,
    },
    {
      "tipo": "Mastercard",
      "numero": "**** **** **** 8812",
      "numeroLimpio": "5500005555558812",
      "titular": "JESUS REYES",
      "vence": "11/27",
      "mes": "11",
      "ano": "27",
      "cvv": "456",
      "color": [Color(0xFF78350F), Color(0xFFD97706)],
      "predeterminada": false,
    },
  ];

  final List<Map<String, dynamic>> _movimientos = [
    {
      "concepto": "Tacos El Pastorcito",
      "fecha": "Hoy, 14:30",
      "monto": -125.00,
      "tipo": "compra",
      "icono": Icons.restaurant,
      "color": Color(0xFFEF4444),
    },
    {
      "concepto": "Recarga de Cartera",
      "fecha": "Ayer, 10:15",
      "monto": 300.00,
      "tipo": "recarga",
      "icono": Icons.add_card_rounded,
      "color": Color(0xFF10B981),
    },
    {
      "concepto": "Burger Station 3M",
      "fecha": "22 Nov, 20:00",
      "monto": -190.00,
      "tipo": "compra",
      "icono": Icons.lunch_dining_rounded,
      "color": Color(0xFFEF4444),
    },
  ];

  @override
  void initState() {
    super.initState();
    _cargarDatosUsuarioYSever();
  }

  Future<void> _cargarDatosUsuarioYSever() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString("token") ?? prefs.getString("userId");
    final nombre = prefs.getString("nombre");
    final email = prefs.getString("email");

    if (mounted) {
      setState(() {
        if (token != null && token.isNotEmpty) _userId = token;
        if (nombre != null && nombre.isNotEmpty) _nombre = nombre;
        if (email != null && email.isNotEmpty) _email = email;
      });
    }

    // Consultar saldo real en el servidor
    try {
      final res = await http
          .get(Uri.parse("${ApiConfig.usuarioSaldoUrl}/$_userId/saldo"))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data["status"] == "ok" && data["usuario"] != null) {
          if (mounted) {
            setState(() {
              _saldo = (data["usuario"]["saldo"] as num).toDouble();
            });
          }
        }
      }
    } catch (_) {
      // Si el backend no responde, mantiene el saldo local sin error
    }

    // Consultar historial de pagos en el servidor
    try {
      final res = await http
          .get(Uri.parse("${ApiConfig.pagosHistorialUrl}/$_userId"))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final List<dynamic> data = json.decode(res.body);
        if (data.isNotEmpty && mounted) {
          final serverMovs = data.map((item) {
            final double m = (item["monto"] as num).toDouble();
            final bool isApproved = item["estado"] == "approved";
            return {
              "concepto": "Mercado Pago: ${item["descripcion"] ?? 'Recarga'}",
              "fecha": item["fecha_creacion"] != null
                  ? item["fecha_creacion"].toString().substring(0, 10)
                  : "Reciente",
              "monto": isApproved ? m : 0.0,
              "tipo": "recarga",
              "icono": Icons.credit_card_rounded,
              "color": isApproved ? const Color(0xFF10B981) : const Color(0xFFEF4444),
            };
          }).toList();

          setState(() {
            _movimientos.insertAll(0, serverMovs);
          });
        }
      }
    } catch (_) {
      // Ignorar fallback si falla el historial
    }
  }

  // -------------------------------------------------------------
  // PROCESAR PAGO CON TARJETA VÍA MERCADO PAGO API
  // -------------------------------------------------------------
  Future<void> _ejecutarPagoTarjeta({
    required double monto,
    required Map<String, dynamic> tarjeta,
    required BuildContext dialogContext,
  }) async {
    setState(() => _isLoading = true);

    try {
      final body = {
        "monto": monto,
        "usuarioId": _userId,
        "descripcion": "Recarga de Cartera 3 MILLAS",
        "tarjeta": {
          "numero": tarjeta["numeroLimpio"] ?? tarjeta["numero"].replaceAll(RegExp(r'\D'), ''),
          "titular": tarjeta["titular"] ?? _nombre,
          "mes": tarjeta["mes"] ?? "12",
          "ano": tarjeta["ano"] ?? "28",
          "cvv": tarjeta["cvv"] ?? "123",
        },
        "payer": {
          "email": _email,
          "nombre": _nombre,
        },
        "installments": 1,
      };

      final response = await http
          .post(
            Uri.parse(ApiConfig.procesarPagoTarjetaUrl),
            headers: {"Content-Type": "application/json"},
            body: json.encode(body),
          )
          .timeout(const Duration(seconds: 15));

      final data = json.decode(response.body);

      if (dialogContext.mounted) {
        Navigator.pop(dialogContext); // Cerrar el modal de recarga
      }

      if (response.statusCode == 200 && data["status"] == "approved") {
        final double nuevoSaldoServidor = data["nuevoSaldo"] != null
            ? (data["nuevoSaldo"] as num).toDouble()
            : (_saldo + monto);

        setState(() {
          _saldo = nuevoSaldoServidor;
          _movimientos.insert(0, {
            "concepto": "Mercado Pago Tarjeta (${tarjeta['tipo']})",
            "fecha": "Hace un momento",
            "monto": monto,
            "tipo": "recarga",
            "icono": Icons.credit_card_rounded,
            "color": const Color(0xFF10B981),
          });
        });

        if (mounted) {
          _mostrarDialogoExito(
            monto: monto,
            paymentId: data["paymentId"]?.toString() ?? "MP-OK",
            metodo: tarjeta["tipo"],
            aviso: data["aviso"],
          );
        }
      } else {
        final errorMsg = data["message"] ?? "El pago con tarjeta no pudo completarse.";
        if (mounted) {
          _mostrarSnackBar(errorMsg, isError: true);
        }
      }
    } catch (e) {
      if (dialogContext.mounted) {
        Navigator.pop(dialogContext);
      }
      if (mounted) {
        _mostrarSnackBar(
          "Error de comunicación al procesar el pago con tarjeta en Mercado Pago.",
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // -------------------------------------------------------------
  // CREAR PREFERENCIA MERCADO PAGO CHECKOUT PRO (WEB / EXTERNO)
  // -------------------------------------------------------------
  Future<void> _abrirCheckoutProMercadoPago(double monto, BuildContext dialogContext) async {
    setState(() => _isLoading = true);
    try {
      final response = await http
          .post(
            Uri.parse(ApiConfig.crearPreferenciaUrl),
            headers: {"Content-Type": "application/json"},
            body: json.encode({
              "monto": monto,
              "titulo": "Recarga Monedero 3 MILLAS",
              "usuarioId": _userId,
              "email": _email,
              "nombre": _nombre,
            }),
          )
          .timeout(const Duration(seconds: 10));

      final data = json.decode(response.body);

      if (dialogContext.mounted) {
        Navigator.pop(dialogContext);
      }

      final checkoutUrl = data["sandbox_init_point"] ?? data["init_point"];
      if (checkoutUrl != null) {
        final uri = Uri.parse(checkoutUrl);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
          if (mounted) {
            _mostrarSnackBar("Abriendo pasarela oficial de Mercado Pago...");
          }
        } else {
          if (mounted) {
            _mostrarSnackBar("No se pudo abrir el enlace de Mercado Pago.", isError: true);
          }
        }
      }
    } catch (e) {
      if (dialogContext.mounted) Navigator.pop(dialogContext);
      if (mounted) {
        _mostrarSnackBar("Error al contactar con Checkout Pro de Mercado Pago.", isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _mostrarSnackBar(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? const Color(0xFFEF4444) : const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _mostrarDialogoExito({
    required double monto,
    required String paymentId,
    required String metodo,
    String? aviso,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 48),
            ),
            const SizedBox(height: 12),
            const Text(
              "¡Pago Aprobado!",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Text(
                "\$${monto.toStringAsFixed(2)} MXN",
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
            const SizedBox(height: 16),
            _infoRow("Pasarela", "Mercado Pago"),
            _infoRow("Método", metodo),
            _infoRow("Folio / ID", paymentId),
            _infoRow("Estado", "Acreditado (approved)"),
            if (aviso != null && aviso.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  aviso,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              minimumSize: const Size(double.infinity, 44),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Entendido"),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 13)),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF0F172A)),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // MODAL DE RECARGA CON SELECCIÓN DE TARJETA MERCADO PAGO
  // -------------------------------------------------------------
  void _mostrarDialogoRecarga() {
    double montoSeleccionado = 100.0;
    final ctrlMonto = TextEditingController(text: "100");
    int tarjetaIndex = 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final tarjetaSeleccionada = _tarjetas.isNotEmpty ? _tarjetas[tarjetaIndex] : null;

          return Container(
            padding: EdgeInsets.only(
              left: 24,
              right: 24,
              top: 24,
              bottom: MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.payment_rounded, color: Color(0xFF009EE3), size: 24),
                          SizedBox(width: 8),
                          Text(
                            "Recargar con Mercado Pago",
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    "Selecciona el monto a ingresar en tu cuenta:",
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [50.0, 100.0, 200.0, 500.0].map((monto) {
                      final isSelected = montoSeleccionado == monto;
                      return ChoiceChip(
                        label: Text("\$${monto.toInt()}"),
                        selected: isSelected,
                        selectedColor: const Color(0xFF10B981),
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : const Color(0xFF334155),
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (val) {
                          setModalState(() {
                            montoSeleccionado = monto;
                            ctrlMonto.text = monto.toInt().toString();
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: ctrlMonto,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: "Monto personalizado",
                      prefixText: "\$ ",
                      prefixIcon: Icon(Icons.attach_money),
                    ),
                    onChanged: (val) {
                      final parsed = double.tryParse(val);
                      if (parsed != null) {
                        setModalState(() => montoSeleccionado = parsed);
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    "Selecciona la tarjeta para el cargo:",
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 8),
                  if (_tarjetas.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: tarjetaIndex,
                          isExpanded: true,
                          items: List.generate(_tarjetas.length, (i) {
                            final t = _tarjetas[i];
                            return DropdownMenuItem<int>(
                              value: i,
                              child: Row(
                                children: [
                                  Icon(
                                    t["tipo"] == "Visa" ? Icons.credit_card : Icons.credit_card_outlined,
                                    color: const Color(0xFF3B82F6),
                                  ),
                                  const SizedBox(width: 10),
                                  Text("${t['tipo']} (${t['numero']})", style: const TextStyle(fontWeight: FontWeight.w500)),
                                ],
                              ),
                            );
                          }),
                          onChanged: (val) {
                            if (val != null) setModalState(() => tarjetaIndex = val);
                          },
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _isLoading
                        ? null
                        : () {
                            final valor = double.tryParse(ctrlMonto.text) ?? montoSeleccionado;
                            if (valor > 0 && tarjetaSeleccionada != null) {
                              _ejecutarPagoTarjeta(
                                monto: valor,
                                tarjeta: tarjetaSeleccionada,
                                dialogContext: ctx,
                              );
                            } else {
                              _mostrarSnackBar("Por favor ingresa un monto válido", isError: true);
                            }
                          },
                    icon: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.lock_outline, color: Colors.white, size: 20),
                    label: Text(
                      _isLoading ? "Procesando pago..." : "Pagar con Tarjeta (Mercado Pago)",
                      style: const TextStyle(fontSize: 15, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF009EE3)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _isLoading
                        ? null
                        : () {
                            final valor = double.tryParse(ctrlMonto.text) ?? montoSeleccionado;
                            if (valor > 0) {
                              _abrirCheckoutProMercadoPago(valor, ctx);
                            }
                          },
                    icon: const Icon(Icons.open_in_new_rounded, color: Color(0xFF009EE3), size: 18),
                    label: const Text(
                      "Pagar con Checkout Pro Mercado Pago",
                      style: TextStyle(color: Color(0xFF009EE3), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // -------------------------------------------------------------
  // DIÁLOGO PARA AGREGAR NUEVA TARJETA
  // -------------------------------------------------------------
  void _mostrarDialogoNuevaTarjeta() {
    final titularCtrl = TextEditingController();
    final numeroCtrl = TextEditingController();
    final venceCtrl = TextEditingController();
    final cvvCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "Agregar Nueva Tarjeta",
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: titularCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: "Nombre del Titular",
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: numeroCtrl,
                keyboardType: TextInputType.number,
                maxLength: 16,
                decoration: const InputDecoration(
                  labelText: "Número de Tarjeta (16 dígitos)",
                  prefixIcon: Icon(Icons.credit_card),
                  counterText: "",
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: venceCtrl,
                      keyboardType: TextInputType.datetime,
                      maxLength: 5,
                      decoration: const InputDecoration(
                        labelText: "Vencimiento (MM/AA)",
                        prefixIcon: Icon(Icons.calendar_today_outlined),
                        counterText: "",
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: TextField(
                      controller: cvvCtrl,
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      maxLength: 4,
                      decoration: const InputDecoration(
                        labelText: "CVV",
                        prefixIcon: Icon(Icons.lock_outline),
                        counterText: "",
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  final numLimpio = numeroCtrl.text.replaceAll(RegExp(r'\D'), '');
                  if (numLimpio.length >= 15 && titularCtrl.text.trim().isNotEmpty) {
                    final ultimos4 = numLimpio.substring(numLimpio.length - 4);
                    String tipo = "Visa";
                    List<Color> colorTarjeta = [const Color(0xFF1E3A8A), const Color(0xFF3B82F6)];

                    if (numLimpio.startsWith('5') || numLimpio.startsWith('2')) {
                      tipo = "Mastercard";
                      colorTarjeta = [const Color(0xFF78350F), const Color(0xFFD97706)];
                    } else if (numLimpio.startsWith('3')) {
                      tipo = "American Express";
                      colorTarjeta = [const Color(0xFF0F766E), const Color(0xFF14B8A6)];
                    }

                    final partesFecha = venceCtrl.text.split('/');
                    final mes = partesFecha.isNotEmpty ? partesFecha[0].trim() : "12";
                    final ano = partesFecha.length > 1 ? partesFecha[1].trim() : "28";

                    setState(() {
                      _tarjetas.add({
                        "tipo": tipo,
                        "numero": "**** **** **** $ultimos4",
                        "numeroLimpio": numLimpio,
                        "titular": titularCtrl.text.trim().toUpperCase(),
                        "vence": venceCtrl.text.isNotEmpty ? venceCtrl.text : "12/28",
                        "mes": mes,
                        "ano": ano,
                        "cvv": cvvCtrl.text.trim(),
                        "color": colorTarjeta,
                        "predeterminada": _tarjetas.isEmpty,
                      });
                    });

                    Navigator.pop(ctx);
                    _mostrarSnackBar("¡Tarjeta guardada con éxito para Mercado Pago! ✅");
                  } else {
                    _mostrarSnackBar("Ingresa un número de tarjeta y titular válidos", isError: true);
                  }
                },
                child: const Text("Guardar Tarjeta", style: TextStyle(fontSize: 16, color: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTarjetaVisual(Map<String, dynamic> tarjeta) {
    final List<Color> gradientColors = tarjeta["color"] as List<Color>;
    final bool isDefault = tarjeta["predeterminada"] ?? false;

    return Container(
      width: 280,
      margin: const EdgeInsets.only(right: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: gradientColors.last.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tarjeta["tipo"],
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  letterSpacing: 1,
                ),
              ),
              if (isDefault)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    "Principal",
                    style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            tarjeta["numero"],
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              letterSpacing: 2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "TITULAR",
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 9, letterSpacing: 1),
                  ),
                  Text(
                    tarjeta["titular"],
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    "VENCE",
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 9, letterSpacing: 1),
                  ),
                  Text(
                    tarjeta["vence"],
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF10B981);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text("Cartera y Pagos Mercado Pago"),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          // Tarjeta de Balance Principal
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "Saldo Disponible",
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF009EE3).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.verified_user_rounded, size: 14, color: Color(0xFF009EE3)),
                          SizedBox(width: 4),
                          Text(
                            "Mercado Pago Protegido",
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF009EE3),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  "\$${_saldo.toStringAsFixed(2)} MXN",
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _mostrarDialogoRecarga,
                        icon: const Icon(Icons.add_card_rounded, size: 20),
                        label: const Text("Recargar Saldo"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: () {
                        _mostrarSnackBar("Retiro disponible a tu cuenta bancaria vía CLABE.");
                      },
                      icon: const Icon(Icons.account_balance_outlined, size: 18, color: Color(0xFF475569)),
                      label: const Text("Transferir", style: TextStyle(color: Color(0xFF475569))),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),

          // Sección de Tarjetas Guardadas
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "Mis Tarjetas de Pago",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              TextButton.icon(
                onPressed: _mostrarDialogoNuevaTarjeta,
                icon: const Icon(Icons.add, size: 18, color: primaryColor),
                label: const Text(
                  "Agregar",
                  style: TextStyle(color: primaryColor, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 175,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _tarjetas.length,
              itemBuilder: (context, index) => _buildTarjetaVisual(_tarjetas[index]),
            ),
          ),
          const SizedBox(height: 24),

          // Otros Métodos de Pago
          const Text(
            "Otros Métodos de Pago",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF1F5F9)),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.payments_outlined, color: Color(0xFF10B981)),
                  ),
                  title: const Text("Pago en Efectivo", style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text("Paga al recibir en el puesto"),
                  trailing: const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981)),
                ),
                const Divider(height: 1, indent: 60),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3B82F6).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.qr_code_2_rounded, color: Color(0xFF3B82F6)),
                  ),
                  title: const Text("Transferencia SPEI / CoDi", style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text("Pago instantáneo sin comisiones"),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF94A3B8)),
                  onTap: () {
                    _mostrarSnackBar("Clave SPEI: 646180157042891234");
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),

          // Historial de Movimientos
          const Text(
            "Movimientos Recientes",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF1F5F9)),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _movimientos.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 64),
              itemBuilder: (context, index) {
                final mov = _movimientos[index];
                final double monto = (mov["monto"] as num).toDouble();
                final bool isPositivo = monto > 0;

                return ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (mov["color"] as Color).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(mov["icono"], color: mov["color"], size: 22),
                  ),
                  title: Text(
                    mov["concepto"],
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  subtitle: Text(
                    mov["fecha"],
                    style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  ),
                  trailing: Text(
                    "${isPositivo ? '+' : ''}\$${monto.abs().toStringAsFixed(2)}",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: isPositivo ? const Color(0xFF10B981) : const Color(0xFF0F172A),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }
}
