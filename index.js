// Cargar variables de entorno desde .env si existe (Node.js 20+)
try {
  if (typeof process.loadEnvFile === "function") {
    process.loadEnvFile();
  }
} catch (_) {}

const express = require("express");
const cors = require("cors");
const bcrypt = require("bcryptjs");
const os = require("os");
const db = require("./db/conection");
const { MercadoPagoConfig, Payment, Preference } = require("mercadopago");

const app = express();
app.use(cors());
app.use(express.json());

// -------------------------------------------------------------
// Configuración de Mercado Pago
// -------------------------------------------------------------
// Puedes definir estas credenciales en variables de entorno del sistema o archivo .env:
// MERCADOPAGO_ACCESS_TOKEN: Tu Access Token de prueba (TEST-...) o producción (APP_USR-...)
// MERCADOPAGO_PUBLIC_KEY:   Tu Public Key de prueba (TEST-...) o producción (APP_USR-...)
const MP_ACCESS_TOKEN = process.env.MERCADOPAGO_ACCESS_TOKEN || "TEST-7279318536838380-112914-placeholder";
const MP_PUBLIC_KEY = process.env.MERCADOPAGO_PUBLIC_KEY || "TEST-placeholder";

const mpClient = new MercadoPagoConfig({
  accessToken: MP_ACCESS_TOKEN,
  options: { timeout: 10000 }
});

const mpPayment = new Payment(mpClient);
const mpPreference = new Preference(mpClient);

// Helper: Detectar franquicia de tarjeta por sus dígitos
function detectarMetodoPago(numeroTarjeta) {
  const clean = String(numeroTarjeta || "").replace(/\s+/g, "");
  if (/^4/.test(clean)) return "visa";
  if (/^(5[1-5]|2[2-7])/.test(clean)) return "master";
  if (/^3[47]/.test(clean)) return "amex";
  if (/^6(011|5)/.test(clean)) return "discover";
  if (/^3(?:0[0-5]|[68])/.test(clean)) return "diners";
  return "credit_card";
}

// Helper: Mensajes amigables en español para motivos de rechazo de Mercado Pago
function traducirErrorMercadoPago(statusDetail) {
  const mensajes = {
    cc_rejected_bad_filled_card_number: "Número de tarjeta incorrecto.",
    cc_rejected_bad_filled_date: "Fecha de vencimiento incorrecta.",
    cc_rejected_bad_filled_security_code: "Código de seguridad (CVV) incorrecto.",
    cc_rejected_bad_filled_other: "Revisa los datos de la tarjeta.",
    cc_rejected_insufficient_amount: "La tarjeta no tiene fondos suficientes.",
    cc_rejected_call_for_authorize: "Debes autorizar el pago con tu banco emisor.",
    cc_rejected_card_disabled: "La tarjeta está inactiva o bloqueada por el banco.",
    cc_rejected_duplicated_payment: "Transacción duplicada. Espera un momento antes de reintentar.",
    cc_rejected_high_risk: "El pago fue rechazado por motivos de seguridad preventiva.",
    cc_rejected_max_attempts: "Has superado el límite de intentos con esta tarjeta.",
    cc_rejected_other_reason: "El banco no autorizó la operación.",
    pending_contingency: "El pago está en proceso de acreditación por Mercado Pago.",
    pending_review_manual: "El pago está en revisión manual de seguridad."
  };
  return mensajes[statusDetail] || `No se pudo procesar el pago (${statusDetail || "error desconocido"}).`;
}

// Expresión regular para validar formato de email
const emailRegex = /^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$/;

// -------------------------------------------------------------
// Helper: Obtener las IPs locales de la máquina
// -------------------------------------------------------------
function getLocalIps() {
  const interfaces = os.networkInterfaces();
  const ips = [];
  for (const name of Object.keys(interfaces)) {
    for (const net of interfaces[name]) {
      if (net.family === "IPv4" && !net.internal) {
        ips.push(net.address);
      }
    }
  }
  return ips;
}

// -------------------------------------------------------------
// Endpoint de Salud / Diagnóstico de Conexión
// -------------------------------------------------------------
app.get(["/", "/health"], async (req, res) => {
  try {
    const [result] = await db.query("SELECT 1 + 1 AS db_check");
    res.json({
      status: "ok",
      server: "3 MILLAS API",
      timestamp: new Date().toISOString(),
      database: {
        connected: result[0].db_check === 2,
        name: db.dbConfig?.database || "link_inovatec",
        host: db.dbConfig?.host || "localhost",
      },
      availableIps: getLocalIps(),
    });
  } catch (err) {
    res.status(500).json({
      status: "error",
      message: "Fallo en la conexión con la base de datos",
      error: err.message,
    });
  }
});

// -------------------------------------------------------------
// Registro de usuarios
// -------------------------------------------------------------
app.post("/registro", async (req, res) => {
  try {
    const { email, password, nombre } = req.body;

    // Validación de campos obligatorios
    if (!email || !password || !nombre) {
      return res.status(400).json({
        status: "error",
        message: "Todos los campos son obligatorios (nombre, email, password)",
      });
    }

    const cleanEmail = email.trim().toLowerCase();
    const cleanNombre = nombre.trim();

    if (!emailRegex.test(cleanEmail)) {
      return res.status(400).json({
        status: "error",
        message: "El formato de correo electrónico no es válido",
      });
    }

    if (password.length < 8) {
      return res.status(400).json({
        status: "error",
        message: "La contraseña debe tener al menos 8 caracteres",
      });
    }

    // Verificar si el correo ya existe
    const [existentes] = await db.query(
      "SELECT id FROM usuarios WHERE LOWER(email) = ?",
      [cleanEmail]
    );

    if (existentes.length > 0) {
      return res.status(409).json({
        status: "error",
        message: "Este correo electrónico ya se encuentra registrado",
      });
    }

    // Hashear contraseña
    const hash = await bcrypt.hash(password, 10);

    // Insertar usuario
    const [result] = await db.query(
      "INSERT INTO usuarios (email, password, nombre) VALUES (?, ?, ?)",
      [cleanEmail, hash, cleanNombre]
    );

    res.status(201).json({
      status: "ok",
      message: "Usuario registrado con éxito ✅",
      userId: result.insertId,
      nombre: cleanNombre,
      email: cleanEmail,
    });
  } catch (err) {
    console.error("Error en /registro:", err);
    res.status(500).json({
      status: "error",
      message: "Error interno del servidor al registrar usuario",
    });
  }
});

// -------------------------------------------------------------
// Login seguro
// -------------------------------------------------------------
app.post("/login", async (req, res) => {
  try {
    const { email, password } = req.body;

    if (!email || !password) {
      return res.status(400).json({
        status: "error",
        message: "Debes ingresar tu correo y contraseña",
      });
    }

    const cleanEmail = email.trim().toLowerCase();
    const [rows] = await db.query(
      "SELECT * FROM usuarios WHERE LOWER(email) = ?",
      [cleanEmail]
    );

    if (rows.length === 0) {
      return res.status(401).json({
        status: "error",
        message: "Credenciales inválidas (usuario no encontrado)",
      });
    }

    const user = rows[0];
    const passwordMatch = await bcrypt.compare(password, user.password);

    if (!passwordMatch) {
      return res.status(401).json({
        status: "error",
        message: "Credenciales inválidas (contraseña incorrecta)",
      });
    }

    res.json({
      status: "ok",
      message: "Login exitoso ✅",
      userId: user.id,
      nombre: user.nombre,
      email: user.email,
    });
  } catch (err) {
    console.error("Error en /login:", err);
    res.status(500).json({
      status: "error",
      message: "Error interno del servidor al iniciar sesión",
    });
  }
});

// -------------------------------------------------------------
// Actualizar ubicación
// -------------------------------------------------------------
app.post("/location", async (req, res) => {
  try {
    const { userId, lat, lng } = req.body;
    if (!userId || lat === undefined || lng === undefined) {
      return res.status(400).json({
        status: "error",
        message: "Datos de ubicación incompletos (userId, lat, lng requeridos)",
      });
    }

    await db.query(
      "UPDATE usuarios SET lat=?, lng=? WHERE id=?",
      [lat, lng, userId]
    );

    res.json({ status: "ok", message: "Ubicación actualizada ✅" });
  } catch (err) {
    console.error("Error en /location:", err);
    res.status(500).json({
      status: "error",
      message: "Error al actualizar ubicación",
    });
  }
});

// -------------------------------------------------------------
// API DE PUESTOS: AGREGAR PUESTO (POST /puestos)
// -------------------------------------------------------------
app.post(["/puestos", "/api/puestos"], async (req, res) => {
  try {
    const {
      nombre,
      categoria,
      direccion,
      telefono,
      imagen,
      rating,
      distancia,
      lat,
      lng,
      horario,
      url,
      seccion
    } = req.body;

    // Validaciones básicas
    if (!nombre || typeof nombre !== "string" || nombre.trim().length === 0) {
      return res.status(400).json({
        status: "error",
        message: "El nombre del puesto es obligatorio",
      });
    }

    if (!categoria || typeof categoria !== "string" || categoria.trim().length === 0) {
      return res.status(400).json({
        status: "error",
        message: "La categoría del puesto es obligatoria (ej. Taquería, Hamburguesas, Cafetería)",
      });
    }

    const cleanNombre = nombre.trim();
    const cleanCategoria = categoria.trim();
    const cleanDireccion = (direccion && direccion.trim()) || "Rioverde, S.L.P.";
    const cleanTelefono = (telefono && telefono.trim()) || "";
    const cleanImagen = (imagen && imagen.trim()) || "https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=500";
    const parsedRating = Number(rating) && Number(rating) >= 1 && Number(rating) <= 5 ? Number(rating) : 5.0;
    const cleanDistancia = (distancia && distancia.trim()) || "0.5 km";
    const cleanHorario = (horario && horario.trim()) || "09:00 - 22:00";
    const cleanUrl = (url && url.trim()) || `https://maps.google.com/?q=${encodeURIComponent(cleanNombre + " " + cleanDireccion)}`;
    const cleanSeccion = (seccion && seccion.trim()) || "Puestos";

    const insertSql = `
      INSERT INTO puestos (
        nombre, categoria, direccion, telefono, imagen, rating, distancia, lat, lng, horario, url, seccion
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `;

    const [result] = await db.query(insertSql, [
      cleanNombre,
      cleanCategoria,
      cleanDireccion,
      cleanTelefono,
      cleanImagen,
      parsedRating,
      cleanDistancia,
      lat !== undefined ? lat : null,
      lng !== undefined ? lng : null,
      cleanHorario,
      cleanUrl,
      cleanSeccion
    ]);

    const nuevoPuesto = {
      id: result.insertId,
      nombre: cleanNombre,
      categoria: cleanCategoria,
      direccion: cleanDireccion,
      telefono: cleanTelefono,
      imagen: cleanImagen,
      rating: parsedRating,
      distancia: cleanDistancia,
      lat: lat !== undefined ? lat : null,
      lng: lng !== undefined ? lng : null,
      horario: cleanHorario,
      url: cleanUrl,
      seccion: cleanSeccion,
    };

    res.status(201).json({
      status: "ok",
      message: "Puesto registrado con éxito ✅",
      puesto: nuevoPuesto,
    });
  } catch (err) {
    console.error("Error al agregar puesto:", err);
    res.status(500).json({
      status: "error",
      message: "Error interno del servidor al agregar el puesto",
      error: err.message,
    });
  }
});

// -------------------------------------------------------------
// API DE PUESTOS: LISTAR PUESTOS (GET /puestos)
// -------------------------------------------------------------
app.get(["/puestos", "/api/puestos"], async (req, res) => {
  try {
    const { q, categoria } = req.query;
    let sql = "SELECT * FROM puestos";
    const params = [];
    const conditions = [];

    if (q) {
      conditions.push("(LOWER(nombre) LIKE ? OR LOWER(categoria) LIKE ? OR LOWER(direccion) LIKE ?)");
      const term = `%${q.toLowerCase().trim()}%`;
      params.push(term, term, term);
    }

    if (categoria) {
      conditions.push("LOWER(categoria) = ?");
      params.push(categoria.toLowerCase().trim());
    }

    if (conditions.length > 0) {
      sql += " WHERE " + conditions.join(" AND ");
    }

    sql += " ORDER BY id DESC";

    const [rows] = await db.query(sql, params);
    res.json(rows);
  } catch (err) {
    console.error("Error en GET /puestos:", err);
    res.status(500).json({
      status: "error",
      message: "Error al obtener puestos",
    });
  }
});

// -------------------------------------------------------------
// API DE PUESTOS: OBTENER PUESTO POR ID (GET /puestos/:id)
// -------------------------------------------------------------
app.get(["/puestos/:id", "/api/puestos/:id"], async (req, res) => {
  try {
    const { id } = req.params;
    const [rows] = await db.query("SELECT * FROM puestos WHERE id = ?", [id]);

    if (rows.length === 0) {
      return res.status(404).json({
        status: "error",
        message: "Puesto no encontrado",
      });
    }

    res.json(rows[0]);
  } catch (err) {
    console.error("Error en GET /puestos/:id:", err);
    res.status(500).json({
      status: "error",
      message: "Error al obtener el puesto",
    });
  }
});

// -------------------------------------------------------------
// API DE PUESTOS: ACTUALIZAR PUESTO (PUT /puestos/:id)
// -------------------------------------------------------------
app.put(["/puestos/:id", "/api/puestos/:id"], async (req, res) => {
  try {
    const { id } = req.params;
    const {
      nombre,
      categoria,
      direccion,
      telefono,
      imagen,
      rating,
      distancia,
      horario,
      url,
      seccion
    } = req.body;

    const [existentes] = await db.query("SELECT id FROM puestos WHERE id = ?", [id]);
    if (existentes.length === 0) {
      return res.status(404).json({
        status: "error",
        message: "Puesto no encontrado para actualizar",
      });
    }

    const updates = [];
    const params = [];

    if (nombre) { updates.push("nombre = ?"); params.push(nombre.trim()); }
    if (categoria) { updates.push("categoria = ?"); params.push(categoria.trim()); }
    if (direccion) { updates.push("direccion = ?"); params.push(direccion.trim()); }
    if (telefono !== undefined) { updates.push("telefono = ?"); params.push(telefono.trim()); }
    if (imagen) { updates.push("imagen = ?"); params.push(imagen.trim()); }
    if (rating !== undefined) { updates.push("rating = ?"); params.push(Number(rating)); }
    if (distancia) { updates.push("distancia = ?"); params.push(distancia.trim()); }
    if (horario) { updates.push("horario = ?"); params.push(horario.trim()); }
    if (url) { updates.push("url = ?"); params.push(url.trim()); }
    if (seccion) { updates.push("seccion = ?"); params.push(seccion.trim()); }

    if (updates.length === 0) {
      return res.status(400).json({
        status: "error",
        message: "No se proporcionaron campos para actualizar",
      });
    }

    params.push(id);
    await db.query(`UPDATE puestos SET ${updates.join(", ")} WHERE id = ?`, params);

    const [actualizado] = await db.query("SELECT * FROM puestos WHERE id = ?", [id]);
    res.json({
      status: "ok",
      message: "Puesto actualizado con éxito ✅",
      puesto: actualizado[0],
    });
  } catch (err) {
    console.error("Error en PUT /puestos/:id:", err);
    res.status(500).json({
      status: "error",
      message: "Error al actualizar puesto",
    });
  }
});

// -------------------------------------------------------------
// API DE PUESTOS: ELIMINAR PUESTO (DELETE /puestos/:id)
// -------------------------------------------------------------
app.delete(["/puestos/:id", "/api/puestos/:id"], async (req, res) => {
  try {
    const { id } = req.params;
    const [result] = await db.query("DELETE FROM puestos WHERE id = ?", [id]);

    if (result.affectedRows === 0) {
      return res.status(404).json({
        status: "error",
        message: "Puesto no encontrado para eliminar",
      });
    }

    res.json({
      status: "ok",
      message: "Puesto eliminado correctamente ✅",
    });
  } catch (err) {
    console.error("Error en DELETE /puestos/:id:", err);
    res.status(500).json({
      status: "error",
      message: "Error al eliminar puesto",
    });
  }
});

// -------------------------------------------------------------
// Obtener lugares (con compatibilidad de formato para la app)
// -------------------------------------------------------------
app.get("/lugares", async (req, res) => {
  try {
    const [rows] = await db.query("SELECT * FROM lugares");
    res.json(rows);
  } catch (err) {
    console.error("Error en /lugares:", err);
    res.status(500).json({
      status: "error",
      message: "Error al obtener lugares",
    });
  }
});

// -------------------------------------------------------------
// Agregar lugar (POST /lugares)
// -------------------------------------------------------------
app.post("/lugares", async (req, res) => {
  try {
    const { nombre, imagen, rating, distancia, categoria, url, seccion } = req.body;
    if (!nombre || !categoria) {
      return res.status(400).json({
        status: "error",
        message: "El nombre y la categoría son obligatorios",
      });
    }

    const [result] = await db.query(
      "INSERT INTO lugares (nombre, imagen, rating, distancia, categoria, url, seccion) VALUES (?, ?, ?, ?, ?, ?, ?)",
      [
        nombre,
        imagen || "https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=500",
        rating || 5.0,
        distancia || "0.5 km",
        categoria,
        url || `https://maps.google.com/?q=${encodeURIComponent(nombre)}`,
        seccion || "Comida",
      ]
    );

    res.status(201).json({
      status: "ok",
      message: "Lugar agregado con éxito ✅",
      lugarId: result.insertId,
    });
  } catch (err) {
    console.error("Error en POST /lugares:", err);
    res.status(500).json({
      status: "error",
      message: "Error al agregar lugar",
    });
  }
});

// =============================================================
// MERCADO PAGO - ENDPOINTS DE PAGO CON TARJETA Y PREFERENCIAS
// =============================================================

// -------------------------------------------------------------
// 1. Configuración y Estado de Mercado Pago
// -------------------------------------------------------------
app.get("/api/pagos/config", (req, res) => {
  const isConfigured = !MP_ACCESS_TOKEN.includes("placeholder");
  res.json({
    status: "ok",
    configurado: isConfigured,
    publicKey: isConfigured ? MP_PUBLIC_KEY : "TEST-MODO-PRUEBA",
    modo: MP_ACCESS_TOKEN.startsWith("TEST-") ? "sandbox" : "produccion",
    moneda: "MXN",
    pais: "México",
    aviso: isConfigured
      ? "Mercado Pago activo y conectado."
      : "Usando entorno de desarrollo/pruebas. Para procesar transacciones reales en Mercado Pago, configura MERCADOPAGO_ACCESS_TOKEN."
  });
});

// -------------------------------------------------------------
// 2. Procesar Pago Directo con Tarjeta (Mercado Pago API)
// -------------------------------------------------------------
app.post("/api/pagos/procesar-tarjeta", async (req, res) => {
  try {
    const {
      monto,
      usuarioId,
      descripcion,
      token,
      tarjeta,
      payer,
      installments = 1
    } = req.body;

    const parsedMonto = parseFloat(monto);
    if (isNaN(parsedMonto) || parsedMonto <= 0) {
      return res.status(400).json({
        status: "error",
        message: "El monto a pagar debe ser mayor a 0",
      });
    }

    const payerEmail = (payer && payer.email) ? payer.email.trim() : "cliente@3millas.mx";
    const payerName = (payer && payer.nombre) ? payer.nombre.trim() : "Cliente 3 Millas";
    const desc = descripcion ? descripcion.trim() : "Pago en 3 MILLAS";

    let cardToken = token;
    let paymentMethodId = "credit_card";
    let ultimosCuatro = "4242";
    let titular = payerName;

    if (tarjeta && tarjeta.numero) {
      const cleanNum = tarjeta.numero.replace(/\s+/g, "");
      paymentMethodId = detectarMetodoPago(cleanNum);
      ultimosCuatro = cleanNum.slice(-4);
      titular = tarjeta.titular || payerName;

      // Si no viene token previo pero sí los datos de la tarjeta, tokenizar con Mercado Pago API
      if (!cardToken && !MP_ACCESS_TOKEN.includes("placeholder")) {
        try {
          const expMonth = parseInt(tarjeta.mes, 10);
          let expYear = parseInt(tarjeta.ano, 10);
          if (expYear < 100) expYear += 2000;

          const tokenRes = await fetch("https://api.mercadopago.com/v1/card_tokens", {
            method: "POST",
            headers: {
              "Content-Type": "application/json",
              Authorization: `Bearer ${MP_ACCESS_TOKEN}`,
            },
            body: JSON.stringify({
              card_number: cleanNum,
              expiration_month: expMonth,
              expiration_year: expYear,
              security_code: String(tarjeta.cvv || "123"),
              cardholder: { name: titular },
            }),
          });

          const tokenData = await tokenRes.json();
          if (tokenRes.ok && tokenData.id) {
            cardToken = tokenData.id;
          } else {
            console.warn("Mercado Pago card token warning:", tokenData);
          }
        } catch (tokErr) {
          console.warn("No se pudo contactar endpoint de tokenización MP:", tokErr.message);
        }
      }
    }

    let mpResponse = null;
    let paymentId = `MP-${Date.now()}`;
    let paymentStatus = "approved";
    let statusDetail = "accredited";

    // Intentar cobro oficial con el SDK de Mercado Pago si las credenciales están configuradas
    if (!MP_ACCESS_TOKEN.includes("placeholder") && cardToken) {
      try {
        const paymentBody = {
          transaction_amount: parsedMonto,
          token: cardToken,
          description: desc,
          installments: parseInt(installments, 10) || 1,
          payment_method_id: paymentMethodId,
          payer: {
            email: payerEmail,
            first_name: titular,
          },
        };

        mpResponse = await mpPayment.create({ body: paymentBody });
        paymentId = String(mpResponse.id);
        paymentStatus = mpResponse.status;
        statusDetail = mpResponse.status_detail;

        if (paymentStatus === "rejected") {
          // Registrar intento rechazado
          try {
            await db.query(
              `INSERT INTO pagos_mercadopago (
                usuario_id, mp_payment_id, monto, moneda, metodo_pago, tipo_tarjeta, ultimos_cuatro, titular, estado, detalle_estado, descripcion
              ) VALUES (?, ?, ?, 'MXN', ?, ?, ?, ?, ?, ?, ?)`,
              [
                usuarioId || null,
                paymentId,
                parsedMonto,
                "tarjeta",
                paymentMethodId,
                ultimosCuatro,
                titular,
                "rejected",
                statusDetail,
                desc,
              ]
            );
          } catch (e) {
            console.error("Error al registrar pago rechazado en BD:", e.message);
          }

          return res.status(400).json({
            status: "rejected",
            message: traducirErrorMercadoPago(statusDetail),
            detail: statusDetail,
            paymentId,
          });
        }
      } catch (mpErr) {
        console.error("Error al ejecutar Payment.create en Mercado Pago:", mpErr);
        // Si el token es de prueba o falló por sandbox, se reporta claramente
        return res.status(502).json({
          status: "error",
          message: "Mercado Pago no pudo procesar la tarjeta",
          error: mpErr.message,
        });
      }
    } else if (MP_ACCESS_TOKEN.includes("placeholder")) {
      // Simulación controlada para entorno de pruebas y desarrollo antes de ingresar las llaves reales
      console.log(`[SIMULACIÓN MERCADO PAGO] Pago aprobado por $${parsedMonto} MXN para usuario ${usuarioId || 'invitado'}`);
      paymentId = `SIM-MP-${Date.now()}`;
      paymentStatus = "approved";
      statusDetail = "accredited";
    }

    // 1. Guardar la transacción aprobada en la base de datos
    try {
      await db.query(
        `INSERT INTO pagos_mercadopago (
          usuario_id, mp_payment_id, monto, moneda, metodo_pago, tipo_tarjeta, ultimos_cuatro, titular, estado, detalle_estado, descripcion
        ) VALUES (?, ?, ?, 'MXN', ?, ?, ?, ?, ?, ?, ?)`,
        [
          usuarioId || null,
          paymentId,
          parsedMonto,
          "tarjeta",
          paymentMethodId,
          ultimosCuatro,
          titular,
          paymentStatus,
          statusDetail,
          desc,
        ]
      );
    } catch (dbErr) {
      console.warn("Aviso al guardar en pagos_mercadopago:", dbErr.message);
    }

    // 2. Si el pago está aprobado y tiene usuarioId, actualizar el saldo en 'usuarios'
    let nuevoSaldo = null;
    if (usuarioId && paymentStatus === "approved") {
      try {
        await db.query(
          "UPDATE usuarios SET saldo = COALESCE(saldo, 0) + ? WHERE id = ?",
          [parsedMonto, usuarioId]
        );
        const [uRows] = await db.query(
          "SELECT saldo FROM usuarios WHERE id = ?",
          [usuarioId]
        );
        if (uRows.length > 0) {
          nuevoSaldo = parseFloat(uRows[0].saldo);
        }
      } catch (saldoErr) {
        console.error("Error al actualizar saldo de usuario:", saldoErr.message);
      }
    }

    res.status(200).json({
      status: "approved",
      message: "¡Pago con tarjeta procesado con éxito! ✅",
      paymentId,
      monto: parsedMonto,
      moneda: "MXN",
      metodoPago: paymentMethodId,
      ultimosCuatro,
      nuevoSaldo,
      fecha: new Date().toISOString(),
      aviso: MP_ACCESS_TOKEN.includes("placeholder")
        ? "Transacción completada en modo simulación/prueba. Configura tus credenciales reales de Mercado Pago en MERCADOPAGO_ACCESS_TOKEN para producción."
        : "Transacción oficial procesada con Mercado Pago."
    });
  } catch (err) {
    console.error("Error fatal en /api/pagos/procesar-tarjeta:", err);
    res.status(500).json({
      status: "error",
      message: "Error interno al procesar el pago con tarjeta",
      error: err.message,
    });
  }
});

// -------------------------------------------------------------
// 3. Crear Preferencia de Mercado Pago (Checkout Pro)
// -------------------------------------------------------------
app.post("/api/pagos/crear-preferencia", async (req, res) => {
  try {
    const { titulo, monto, usuarioId, email, nombre } = req.body;
    const precio = parseFloat(monto) || 100.0;

    if (MP_ACCESS_TOKEN.includes("placeholder")) {
      return res.json({
        status: "ok",
        simulado: true,
        id: `pref-sim-${Date.now()}`,
        init_point: "https://www.mercadopago.com.mx",
        sandbox_init_point: "https://sandbox.mercadopago.com.mx",
        message: "Para generar el checkout oficial de Mercado Pago, ingresa tu Access Token en MERCADOPAGO_ACCESS_TOKEN.",
      });
    }

    const hostBase = getLocalIps()[0] ? `http://${getLocalIps()[0]}:${PORT}` : `http://localhost:${PORT}`;

    const preferenceData = {
      body: {
        items: [
          {
            id: `item-${Date.now()}`,
            title: titulo || "Recarga de Saldo - 3 MILLAS",
            unit_price: precio,
            quantity: 1,
            currency_id: "MXN",
          },
        ],
        payer: {
          email: email || "comprador@3millas.mx",
          name: nombre || "Usuario 3 Millas",
        },
        back_urls: {
          success: `${hostBase}/api/pagos/retorno?status=success&monto=${precio}&user=${usuarioId || ""}`,
          failure: `${hostBase}/api/pagos/retorno?status=failure`,
          pending: `${hostBase}/api/pagos/retorno?status=pending`,
        },
        auto_return: "approved",
      },
    };

    const response = await mpPreference.create(preferenceData);

    res.json({
      status: "ok",
      id: response.id,
      init_point: response.init_point,
      sandbox_init_point: response.sandbox_init_point,
    });
  } catch (err) {
    console.error("Error al crear preferencia de Mercado Pago:", err);
    res.status(500).json({
      status: "error",
      message: "Error al generar la preferencia de Mercado Pago",
      error: err.message,
    });
  }
});

// -------------------------------------------------------------
// 4. Historial de Pagos de un Usuario
// -------------------------------------------------------------
app.get("/api/pagos/historial/:userId", async (req, res) => {
  try {
    const { userId } = req.params;
    const [rows] = await db.query(
      "SELECT * FROM pagos_mercadopago WHERE usuario_id = ? ORDER BY id DESC LIMIT 25",
      [userId]
    );
    res.json(rows);
  } catch (err) {
    console.error("Error al consultar historial:", err);
    res.status(500).json({
      status: "error",
      message: "Error al consultar historial de pagos",
    });
  }
});

// -------------------------------------------------------------
// 5. Consultar y Sincronizar Saldo del Usuario
// -------------------------------------------------------------
app.get("/api/usuarios/:id/saldo", async (req, res) => {
  try {
    const { id } = req.params;
    const [rows] = await db.query(
      "SELECT id, nombre, email, COALESCE(saldo, 0.00) AS saldo FROM usuarios WHERE id = ?",
      [id]
    );

    if (rows.length === 0) {
      return res.status(404).json({
        status: "error",
        message: "Usuario no encontrado",
      });
    }

    res.json({
      status: "ok",
      usuario: {
        id: rows[0].id,
        nombre: rows[0].nombre,
        email: rows[0].email,
        saldo: parseFloat(rows[0].saldo),
      },
    });
  } catch (err) {
    console.error("Error al consultar saldo:", err);
    res.status(500).json({
      status: "error",
      message: "Error al consultar el saldo del usuario",
    });
  }
});

// -------------------------------------------------------------
// 6. Webhook / Notificaciones IPN de Mercado Pago
// -------------------------------------------------------------
app.post("/api/pagos/webhook", async (req, res) => {
  try {
    const { type, data } = req.body;
    console.log(`[Mercado Pago Webhook] Tipo: ${type}, ID: ${data?.id}`);

    if (type === "payment" && data?.id && !MP_ACCESS_TOKEN.includes("placeholder")) {
      try {
        const paymentInfo = await mpPayment.get({ id: data.id });
        if (paymentInfo) {
          await db.query(
            "UPDATE pagos_mercadopago SET estado = ?, detalle_estado = ? WHERE mp_payment_id = ?",
            [paymentInfo.status, paymentInfo.status_detail, String(data.id)]
          );
        }
      } catch (fetchErr) {
        console.warn("No se pudo obtener detalle del pago desde MP:", fetchErr.message);
      }
    }

    // Responder siempre 200 a Mercado Pago para confirmar recepción
    res.status(200).send("OK");
  } catch (err) {
    console.error("Error en webhook de Mercado Pago:", err);
    res.status(200).send("OK");
  }
});

// -------------------------------------------------------------
// 7. Retorno de Checkout Pro (Pantalla de Aprobación Web)
// -------------------------------------------------------------
app.get("/api/pagos/retorno", async (req, res) => {
  const { status, monto, user } = req.query;
  const isOk = status === "success" || status === "approved";

  if (isOk && user && monto) {
    try {
      await db.query(
        "UPDATE usuarios SET saldo = COALESCE(saldo, 0) + ? WHERE id = ?",
        [parseFloat(monto), user]
      );
    } catch (e) {
      console.warn("Aviso al acreditar saldo de retorno:", e.message);
    }
  }

  res.send(`
    <!DOCTYPE html>
    <html lang="es">
    <head>
      <meta charset="UTF-8">
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <title>Resultado del Pago - 3 MILLAS</title>
      <style>
        body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; display: flex; align-items: center; justify-content: center; height: 100vh; margin: 0; background: #f8fafc; }
        .card { background: white; padding: 32px; border-radius: 20px; box-shadow: 0 10px 25px rgba(0,0,0,0.05); text-align: center; max-width: 380px; }
        .icon { font-size: 56px; margin-bottom: 16px; }
        h1 { color: #0f172a; font-size: 22px; margin: 0 0 8px 0; }
        p { color: #64748b; font-size: 14px; margin: 0 0 24px 0; }
        .badge { display: inline-block; padding: 6px 14px; border-radius: 20px; font-weight: bold; font-size: 13px; background: ${isOk ? '#ecfdf5' : '#fef2f2'}; color: ${isOk ? '#059669' : '#dc2626'}; }
      </style>
    </head>
    <body>
      <div class="card">
        <div class="icon">${isOk ? '🎉' : '⚠️'}</div>
        <h1>${isOk ? '¡Pago Exitoso!' : 'Pago no completado'}</h1>
        <p>${isOk ? 'Tu transacción ha sido acreditada correctamente con Mercado Pago.' : 'La operación no pudo finalizarse. Vuelve a la app para reintentar.'}</p>
        <div class="badge">${isOk ? 'APROBADO' : 'ESTADO: ' + (status || 'CANCELADO')}</div>
      </div>
    </body>
    </html>
  `);
});

// -------------------------------------------------------------
// Iniciar el Servidor y Probar Conexión
// -------------------------------------------------------------
const PORT = process.env.PORT || 3000;

app.listen(PORT, "0.0.0.0", async () => {
  const ips = getLocalIps();
  console.log("\n========================================================");
  console.log(`🚀 Servidor "3 MILLAS" activo en el puerto ${PORT}`);
  console.log(`➜ Local:      http://localhost:${PORT}`);
  ips.forEach((ip) => {
    console.log(`➜ Red Local:  http://${ip}:${PORT}`);
  });
  console.log("========================================================");

  // Probar la conexión a la base de datos MySQL en el arranque
  if (typeof db.testConnection === "function") {
    await db.testConnection();
  }
  console.log("========================================================\n");
});
