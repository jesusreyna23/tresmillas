// Cargar variables de entorno desde .env si existe (Node.js 20+)
try {
  if (typeof process.loadEnvFile === "function") {
    process.loadEnvFile();
  }
} catch (_) {}

const express = require("express");
const cors = require("cors");
const bcrypt = require("bcryptjs");
const crypto = require("crypto");
const os = require("os");
const db = require("./db/conection");
const { MercadoPagoConfig, Payment, Preference } = require("mercadopago");

// -------------------------------------------------------------
// Configuración de Firebase Admin SDK (opcional hasta configurar credenciales)
// -------------------------------------------------------------
let firebaseAdmin = null;
let firebaseAdminReady = false;
function normalizePrivateKey(rawKey) {
  if (!rawKey) return "";
  let key = String(rawKey).trim();
  if (
    (key.startsWith('"') && key.endsWith('"')) ||
    (key.startsWith("'") && key.endsWith("'"))
  ) {
    key = key.slice(1, -1).trim();
  }
  key = key.replace(/\r\n/g, "\n").replace(/\r/g, "\n");
  key = key.replace(/\\+n/g, "\n");

  // Reconstruct valid 64-char PEM lines if spaces/newlines were mangled (e.g. Render env UI)
  const beginMarker = "-----BEGIN PRIVATE KEY-----";
  const endMarker = "-----END PRIVATE KEY-----";
  if (key.includes(beginMarker) && key.includes(endMarker)) {
    const startIdx = key.indexOf(beginMarker) + beginMarker.length;
    const endIdx = key.indexOf(endMarker);
    const body = key.slice(startIdx, endIdx).replace(/\s+/g, "");
    if (body.length > 0) {
      const lines = body.match(/.{1,64}/g) || [body];
      return `${beginMarker}\n${lines.join("\n")}\n${endMarker}\n`;
    }
  }
  return key;
}

try {
  firebaseAdmin = require("firebase-admin");
  if (!firebaseAdmin.apps.length) {
    if (process.env.FIREBASE_SERVICE_ACCOUNT_JSON) {
      const serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT_JSON);
      if (serviceAccount && serviceAccount.private_key) {
        serviceAccount.private_key = normalizePrivateKey(serviceAccount.private_key);
      }
      firebaseAdmin.initializeApp({
        credential: firebaseAdmin.credential.cert(serviceAccount),
      });
      firebaseAdminReady = true;
    } else if (
      process.env.FIREBASE_PROJECT_ID &&
      process.env.FIREBASE_CLIENT_EMAIL &&
      process.env.FIREBASE_PRIVATE_KEY
    ) {
      firebaseAdmin.initializeApp({
        credential: firebaseAdmin.credential.cert({
          projectId: process.env.FIREBASE_PROJECT_ID,
          clientEmail: process.env.FIREBASE_CLIENT_EMAIL,
          privateKey: normalizePrivateKey(process.env.FIREBASE_PRIVATE_KEY),
        }),
      });
      firebaseAdminReady = true;
    } else if (process.env.GOOGLE_APPLICATION_CREDENTIALS) {
      firebaseAdmin.initializeApp({
        credential: firebaseAdmin.credential.applicationDefault(),
      });
      firebaseAdminReady = true;
    }
  } else {
    firebaseAdminReady = true;
  }
  if (firebaseAdminReady) {
    console.log("Firebase Admin SDK inicializado correctamente ✅");
  } else {
    console.warn("Aviso: Firebase Admin SDK sin credenciales. Configura FIREBASE_SERVICE_ACCOUNT_JSON o FIREBASE_PROJECT_ID/FIREBASE_CLIENT_EMAIL/FIREBASE_PRIVATE_KEY.");
  }
} catch (err) {
  console.warn("Aviso: firebase-admin no disponible aún:", err.message);
}

const app = express();
app.set("trust proxy", 1);
app.use(
  cors({
    origin: process.env.CORS_ORIGIN ? process.env.CORS_ORIGIN.split(",").map((s) => s.trim()) : "*",
    methods: ["GET", "POST", "PUT", "DELETE", "OPTIONS"],
    allowedHeaders: ["Content-Type", "Authorization"],
  })
);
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

// Helper: Detectar franquicia de tarjeta por sus dígitos (incluye BINs de prueba MP como 5031)
function detectarMetodoPago(numeroTarjeta) {
  const clean = String(numeroTarjeta || "").replace(/\s+/g, "");
  if (/^4/.test(clean)) return "visa";
  if (/^(5[0-5]|2[2-7])/.test(clean)) return "master";
  if (/^3[47]/.test(clean)) return "amex";
  if (/^6(011|5)/.test(clean)) return "discover";
  if (/^3(?:0[0-5]|[68])/.test(clean)) return "diners";
  return "credit_card";
}

// Helper: Consultar payment_method_id exacto en Mercado Pago por BIN (primeros 6-8 dígitos)
async function resolverMetodoPagoMP(cleanNum, fallback) {
  if (!cleanNum || cleanNum.length < 6 || MP_ACCESS_TOKEN.includes("placeholder")) {
    return fallback;
  }
  try {
    const bin = cleanNum.slice(0, 6);
    const usePublicKey = MP_PUBLIC_KEY && !MP_PUBLIC_KEY.includes("placeholder");
    const url = usePublicKey
      ? `https://api.mercadopago.com/v1/payment_methods/search?bin=${encodeURIComponent(bin)}&public_key=${encodeURIComponent(MP_PUBLIC_KEY)}`
      : `https://api.mercadopago.com/v1/payment_methods/search?bin=${encodeURIComponent(bin)}`;
    const headers = usePublicKey ? {} : { Authorization: `Bearer ${MP_ACCESS_TOKEN}` };
    const r = await fetch(url, { headers });
    if (r.ok) {
      const data = await r.json();
      const first = Array.isArray(data.results) ? data.results[0] : null;
      if (first && first.id) return first.id;
    }
  } catch (_) {}
  return fallback;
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
const emailRegex = /^[\w.-]+@([\w-]+\.)+[\w-]{2,}$/;

// -------------------------------------------------------------
// Seguridad de Sesión con Tokens Firmados (JWT HS256)
// -------------------------------------------------------------
const AUTH_TOKEN_SECRET =
  process.env.JWT_SECRET ||
  process.env.SESSION_SECRET ||
  "3millas_jwt_secret_2026_cambiar_en_produccion";
const AUTH_TOKEN_TTL_SECONDS =
  Number(process.env.JWT_EXPIRES_SECONDS) || 7 * 24 * 60 * 60; // 7 días

function base64UrlEncode(input) {
  const buf = Buffer.isBuffer(input) ? input : Buffer.from(String(input), "utf8");
  return buf
    .toString("base64")
    .replace(/=/g, "")
    .replace(/\+/g, "-")
    .replace(/\//g, "_");
}

function base64UrlDecode(str) {
  let b64 = String(str).replace(/-/g, "+").replace(/_/g, "/");
  while (b64.length % 4 !== 0) b64 += "=";
  return Buffer.from(b64, "base64").toString("utf8");
}

function signAuthToken({ userId, email, nombre }) {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: "HS256", typ: "JWT" }));
  const payload = base64UrlEncode(
    JSON.stringify({
      userId: Number(userId),
      email,
      nombre,
      iat: now,
      exp: now + AUTH_TOKEN_TTL_SECONDS,
    })
  );
  const data = `${header}.${payload}`;
  const signature = base64UrlEncode(
    crypto.createHmac("sha256", AUTH_TOKEN_SECRET).update(data).digest()
  );
  return `${data}.${signature}`;
}

function verifyAuthToken(token) {
  if (!token || typeof token !== "string") return null;
  const parts = token.trim().split(".");
  if (parts.length !== 3) return null;

  const [headerB64, payloadB64, sigB64] = parts;
  const data = `${headerB64}.${payloadB64}`;
  const expectedSig = base64UrlEncode(
    crypto.createHmac("sha256", AUTH_TOKEN_SECRET).update(data).digest()
  );

  const sigBuf = Buffer.from(sigB64);
  const expectedBuf = Buffer.from(expectedSig);
  if (sigBuf.length !== expectedBuf.length || !crypto.timingSafeEqual(sigBuf, expectedBuf)) {
    return null;
  }

  try {
    const payload = JSON.parse(base64UrlDecode(payloadB64));
    const now = Math.floor(Date.now() / 1000);
    if (!payload.userId || !payload.exp || payload.exp <= now) {
      return null;
    }
    return payload;
  } catch (_) {
    return null;
  }
}

function extractBearerToken(req) {
  const authHeader = req.headers.authorization || "";
  if (authHeader.startsWith("Bearer ")) {
    return authHeader.slice(7).trim();
  }
  if (req.headers["x-auth-token"]) {
    return String(req.headers["x-auth-token"]).trim();
  }
  return null;
}

async function findOrCreateFirebaseUser({ uid, email, nombre }) {
  const cleanEmail = String(email || "").trim().toLowerCase();
  const fallbackNombre = cleanEmail ? cleanEmail.split("@")[0] : "Usuario";
  const cleanNombre = String(nombre || "").trim() || fallbackNombre;

  const [byUid] = await db.query(
    "SELECT id, firebase_uid, email, nombre FROM usuarios WHERE firebase_uid = ? LIMIT 1",
    [uid]
  );
  if (byUid.length > 0) {
    const existing = byUid[0];
    if (nombre && String(nombre).trim() && (!existing.nombre || existing.nombre === fallbackNombre)) {
      await db.query("UPDATE usuarios SET nombre = ? WHERE id = ?", [cleanNombre, existing.id]);
      existing.nombre = cleanNombre;
    }
    return existing;
  }

  if (cleanEmail) {
    const [byEmail] = await db.query(
      "SELECT id, firebase_uid, email, nombre FROM usuarios WHERE LOWER(email) = ? LIMIT 1",
      [cleanEmail]
    );
    if (byEmail.length > 0) {
      const existing = byEmail[0];
      await db.query("UPDATE usuarios SET firebase_uid = ? WHERE id = ?", [uid, existing.id]);
      existing.firebase_uid = uid;
      return existing;
    }
  }

  const [result] = await db.query(
    "INSERT INTO usuarios (firebase_uid, email, password, nombre) VALUES (?, ?, '', ?)",
    [uid, cleanEmail || `${uid}@firebase.local`, cleanNombre]
  );

  return {
    id: result.insertId,
    firebase_uid: uid,
    email: cleanEmail || `${uid}@firebase.local`,
    nombre: cleanNombre,
  };
}

async function requireAuth(req, res, next) {
  const token = extractBearerToken(req);
  const decoded = verifyAuthToken(token);
  if (decoded) {
    req.authUser = decoded;
    return next();
  }

  if (token && firebaseAdminReady && firebaseAdmin) {
    try {
      const fbDecoded = await firebaseAdmin.auth().verifyIdToken(token);
      const user = await findOrCreateFirebaseUser({
        uid: fbDecoded.uid,
        email: fbDecoded.email,
        nombre: fbDecoded.name,
      });
      req.authUser = {
        userId: user.id,
        email: user.email,
        nombre: user.nombre,
        firebaseUid: fbDecoded.uid,
      };
      return next();
    } catch (_) {
      // Token inválido o expirado
    }
  }

  return res.status(401).json({
    status: "error",
    valid: false,
    message: "Token de sesión inválido o expirado. Inicia sesión nuevamente.",
  });
}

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

    const token = signAuthToken({
      userId: result.insertId,
      email: cleanEmail,
      nombre: cleanNombre,
    });

    res.status(201).json({
      status: "ok",
      message: "Usuario registrado con éxito ✅",
      token,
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
    if (!user.password) {
      return res.status(401).json({
        status: "error",
        message: "Esta cuenta está vinculada a Firebase. Inicia sesión con Firebase.",
      });
    }

    const passwordMatch = await bcrypt.compare(password, user.password);

    if (!passwordMatch) {
      return res.status(401).json({
        status: "error",
        message: "Credenciales inválidas (contraseña incorrecta)",
      });
    }

    const token = signAuthToken({
      userId: user.id,
      email: user.email,
      nombre: user.nombre,
    });

    res.json({
      status: "ok",
      message: "Login exitoso ✅",
      token,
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
// Autenticación con Firebase (sincronización de ID Token con MySQL)
// -------------------------------------------------------------
app.post(["/api/auth/firebase", "/auth/firebase"], async (req, res) => {
  try {
    if (!firebaseAdminReady || !firebaseAdmin) {
      return res.status(503).json({
        status: "error",
        message: "Firebase Admin no está configurado en el servidor.",
      });
    }

    const bodyToken = req.body?.idToken ? String(req.body.idToken).trim() : null;
    const idToken = bodyToken || extractBearerToken(req);

    if (!idToken) {
      return res.status(400).json({
        status: "error",
        message: "El token de Firebase (idToken) es obligatorio.",
      });
    }

    let decoded;
    try {
      decoded = await firebaseAdmin.auth().verifyIdToken(idToken);
    } catch (verifyErr) {
      return res.status(401).json({
        status: "error",
        message: "Token de Firebase inválido o expirado.",
      });
    }

    const user = await findOrCreateFirebaseUser({
      uid: decoded.uid,
      email: decoded.email || req.body?.email,
      nombre: req.body?.nombre || decoded.name,
    });

    const token = signAuthToken({
      userId: user.id,
      email: user.email,
      nombre: user.nombre,
    });

    res.json({
      status: "ok",
      message: "Sesión iniciada con Firebase ✅",
      token,
      userId: user.id,
      firebaseUid: decoded.uid,
      nombre: user.nombre,
      email: user.email,
    });
  } catch (err) {
    console.error("Error en /api/auth/firebase:", err);
    res.status(500).json({
      status: "error",
      message: "Error interno al autenticar con Firebase",
    });
  }
});

// -------------------------------------------------------------
// Verificación de token de sesión
// -------------------------------------------------------------
app.get(["/api/auth/verify", "/auth/verify"], requireAuth, async (req, res) => {
  try {
    const [rows] = await db.query(
      "SELECT id, nombre, email FROM usuarios WHERE id = ?",
      [req.authUser.userId]
    );

    if (rows.length === 0) {
      return res.status(401).json({
        status: "error",
        valid: false,
        message: "El usuario asociado al token ya no existe o no está registrado.",
      });
    }

    const user = rows[0];
    res.json({
      status: "ok",
      valid: true,
      userId: user.id,
      nombre: user.nombre,
      email: user.email,
    });
  } catch (err) {
    console.error("Error en /api/auth/verify:", err);
    res.status(500).json({
      status: "error",
      valid: false,
      message: "Error al verificar la sesión",
    });
  }
});

// -------------------------------------------------------------
// Cierre de sesión
// -------------------------------------------------------------
app.post(["/api/auth/logout", "/auth/logout"], (_req, res) => {
  res.json({
    status: "ok",
    message: "Sesión cerrada correctamente",
  });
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
      usuario_id,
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

    const parsedUsuarioId = usuario_id !== undefined && usuario_id !== null && String(usuario_id).trim() !== ""
      ? Number(usuario_id)
      : null;

    const insertSql = `
      INSERT INTO puestos (
        usuario_id, nombre, categoria, direccion, telefono, imagen, rating, distancia, lat, lng, horario, url, seccion
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `;

    const [result] = await db.query(insertSql, [
      Number.isFinite(parsedUsuarioId) ? parsedUsuarioId : null,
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
      usuario_id: Number.isFinite(parsedUsuarioId) ? parsedUsuarioId : null,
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
    const { q, categoria, variedad, limit } = req.query;
    const filterCategoria = categoria || variedad;
    let sql = "SELECT * FROM puestos";
    const params = [];
    const conditions = [];

    if (q) {
      conditions.push("(LOWER(nombre) LIKE ? OR LOWER(categoria) LIKE ? OR LOWER(direccion) LIKE ?)");
      const term = `%${q.toLowerCase().trim()}%`;
      params.push(term, term, term);
    }

    if (filterCategoria) {
      conditions.push("LOWER(categoria) = ?");
      params.push(filterCategoria.toLowerCase().trim());
    }

    if (conditions.length > 0) {
      sql += " WHERE " + conditions.join(" AND ");
    }

    sql += " ORDER BY id DESC";

    const parsedLimit = Number(limit);
    if (Number.isInteger(parsedLimit) && parsedLimit > 0) {
      sql += " LIMIT ?";
      params.push(parsedLimit);
    }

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
// API DE PUESTOS: LISTAR VARIEDADES / CATEGORÍAS (GET /puestos/variedades)
// -------------------------------------------------------------
app.get(["/puestos/variedades", "/api/puestos/variedades"], async (req, res) => {
  try {
    const [rows] = await db.query(`
      SELECT categoria, COUNT(*) AS total
      FROM puestos
      WHERE categoria IS NOT NULL AND TRIM(categoria) <> ''
      GROUP BY categoria
      ORDER BY total DESC, categoria ASC
    `);

    res.json({
      status: "ok",
      totalVariedades: rows.length,
      variedades: rows.map((r) => ({
        categoria: r.categoria,
        total: Number(r.total),
      })),
    });
  } catch (err) {
    console.error("Error en GET /puestos/variedades:", err);
    res.status(500).json({
      status: "error",
      message: "Error al obtener las variedades de puestos",
    });
  }
});

// -------------------------------------------------------------
// API DE PUESTOS: AGRUPADOS POR VARIEDAD (GET /puestos/por-variedad)
// -------------------------------------------------------------
app.get(["/puestos/por-variedad", "/api/puestos/por-variedad"], async (req, res) => {
  try {
    const { q, categoria, variedad } = req.query;
    const filterCategoria = categoria || variedad;
    let sql = "SELECT * FROM puestos";
    const params = [];
    const conditions = [];

    if (q) {
      conditions.push("(LOWER(nombre) LIKE ? OR LOWER(categoria) LIKE ? OR LOWER(direccion) LIKE ?)");
      const term = `%${q.toLowerCase().trim()}%`;
      params.push(term, term, term);
    }

    if (filterCategoria) {
      conditions.push("LOWER(categoria) = ?");
      params.push(filterCategoria.toLowerCase().trim());
    }

    if (conditions.length > 0) {
      sql += " WHERE " + conditions.join(" AND ");
    }

    sql += " ORDER BY categoria ASC, rating DESC, id DESC";

    const [rows] = await db.query(sql, params);
    const gruposMap = new Map();
    for (const row of rows) {
      const cat = (row.categoria || "General").trim();
      if (!gruposMap.has(cat)) {
        gruposMap.set(cat, []);
      }
      gruposMap.get(cat).push(row);
    }

    const variedades = Array.from(gruposMap.entries()).map(([cat, puestos]) => ({
      categoria: cat,
      total: puestos.length,
      puestos,
    }));

    res.json({
      status: "ok",
      totalVariedades: variedades.length,
      totalPuestos: rows.length,
      variedades,
    });
  } catch (err) {
    console.error("Error en GET /puestos/por-variedad:", err);
    res.status(500).json({
      status: "error",
      message: "Error al obtener puestos agrupados por variedad",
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
      installments = 1,
      acreditarSaldo = true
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
        paymentMethodId = await resolverMetodoPagoMP(cleanNum, paymentMethodId);
        try {
          const expMonth = parseInt(tarjeta.mes, 10);
          let expYear = parseInt(tarjeta.ano, 10);
          if (expYear < 100) expYear += 2000;

          const usePublicKey = MP_PUBLIC_KEY && !MP_PUBLIC_KEY.includes("placeholder");
          const tokenUrl = usePublicKey
            ? `https://api.mercadopago.com/v1/card_tokens?public_key=${encodeURIComponent(MP_PUBLIC_KEY)}`
            : "https://api.mercadopago.com/v1/card_tokens";
          const tokenHeaders = { "Content-Type": "application/json" };
          if (!usePublicKey) {
            tokenHeaders.Authorization = `Bearer ${MP_ACCESS_TOKEN}`;
          }

          const tokenRes = await fetch(tokenUrl, {
            method: "POST",
            headers: tokenHeaders,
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
            console.warn("Mercado Pago card token error:", tokenData);
            return res.status(400).json({
              status: "error",
              message: tokenData.message || "No se pudo validar la tarjeta en Mercado Pago. Verifica número, vencimiento y CVV.",
              cause: tokenData.cause || null,
            });
          }
        } catch (tokErr) {
          console.warn("No se pudo contactar endpoint de tokenización MP:", tokErr.message);
          return res.status(502).json({
            status: "error",
            message: "No se pudo conectar con Mercado Pago para tokenizar la tarjeta.",
            error: tokErr.message,
          });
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
        const rawMsg = mpErr?.message || "";
        const friendlyMsg = rawMsg.includes("Unauthorized use of live credentials")
          ? "Estás usando credenciales de producción de Mercado Pago con una tarjeta de prueba. Configura tus 'Credenciales de prueba' en MERCADOPAGO_ACCESS_TOKEN y MERCADOPAGO_PUBLIC_KEY."
          : "Mercado Pago no pudo procesar la tarjeta";
        return res.status(502).json({
          status: "error",
          message: friendlyMsg,
          error: rawMsg,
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

    // 2. Si el pago está aprobado, tiene usuarioId y acreditarSaldo !== false, actualizar el saldo en 'usuarios'
    let nuevoSaldo = null;
    if (usuarioId && paymentStatus === "approved" && acreditarSaldo !== false) {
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

    const isApproved = paymentStatus === "approved";
    res.status(200).json({
      status: paymentStatus,
      detail: statusDetail,
      message: isApproved
        ? "¡Pago con tarjeta procesado con éxito! ✅"
        : "Pago recibido y pendiente de acreditación en Mercado Pago.",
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

    const hostBase =
      process.env.APP_URL ||
      process.env.RENDER_EXTERNAL_URL ||
      `${req.protocol}://${req.get("host")}`;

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
// 5. Gestión de Tarjetas Guardadas en Base de Datos (CRUD)
// -------------------------------------------------------------
function detectarTipoTarjetaDisplay(numeroLimpio) {
  if (numeroLimpio.startsWith("5") || numeroLimpio.startsWith("2")) return "Mastercard";
  if (numeroLimpio.startsWith("3")) return "American Express";
  return "Visa";
}

app.get("/api/tarjetas/usuario/:userId", async (req, res) => {
  try {
    const { userId } = req.params;
    const [rows] = await db.query(
      `SELECT id, usuario_id, tipo, numero_enmascarado, numero_limpio, titular, mes, ano, cvv, predeterminada, fecha_creacion
       FROM tarjetas_usuario
       WHERE usuario_id = ?
       ORDER BY predeterminada DESC, id DESC`,
      [userId]
    );
    res.json(rows);
  } catch (err) {
    console.error("Error al listar tarjetas:", err);
    res.status(500).json({ status: "error", message: "Error al consultar tarjetas guardadas" });
  }
});

app.post("/api/tarjetas", async (req, res) => {
  try {
    const { usuario_id, numero, titular, mes, ano, cvv = "123", tipo, predeterminada } = req.body;
    const cleanNum = String(numero || "").replace(/\D/g, "");
    if (!usuario_id || cleanNum.length < 15 || !titular || !mes || !ano) {
      return res.status(400).json({
        status: "error",
        message: "usuario_id, número válido, titular, mes y año son obligatorios",
      });
    }

    const ultimos4 = cleanNum.slice(-4);
    const numeroEnmascarado = `**** **** **** ${ultimos4}`;
    const tipoFinal = (tipo && String(tipo).trim()) || detectarTipoTarjetaDisplay(cleanNum);
    const titularFinal = String(titular).trim().toUpperCase();
    const mesFinal = String(mes).trim().padStart(2, "0");
    const anoFinal = String(ano).trim().slice(-2);
    const cvvFinal = String(cvv || "123").trim();

    const [existing] = await db.query(
      "SELECT COUNT(*) AS total FROM tarjetas_usuario WHERE usuario_id = ?",
      [usuario_id]
    );
    const esPrincipal = Boolean(predeterminada) || Number(existing[0].total) === 0;

    if (esPrincipal) {
      await db.query("UPDATE tarjetas_usuario SET predeterminada = FALSE WHERE usuario_id = ?", [usuario_id]);
    }

    const [result] = await db.query(
      `INSERT INTO tarjetas_usuario
       (usuario_id, tipo, numero_enmascarado, numero_limpio, titular, mes, ano, cvv, predeterminada)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [usuario_id, tipoFinal, numeroEnmascarado, cleanNum, titularFinal, mesFinal, anoFinal, cvvFinal, esPrincipal]
    );

    const [rows] = await db.query("SELECT * FROM tarjetas_usuario WHERE id = ?", [result.insertId]);
    res.status(201).json({ status: "ok", message: "Tarjeta guardada en la base de datos", tarjeta: rows[0] });
  } catch (err) {
    console.error("Error al guardar tarjeta:", err);
    res.status(500).json({ status: "error", message: "Error al guardar la tarjeta" });
  }
});

app.put("/api/tarjetas/:id", async (req, res) => {
  try {
    const { id } = req.params;
    const { usuario_id, numero, titular, mes, ano, cvv, tipo, predeterminada } = req.body;

    const [rows] = await db.query("SELECT * FROM tarjetas_usuario WHERE id = ?", [id]);
    if (rows.length === 0) {
      return res.status(404).json({ status: "error", message: "Tarjeta no encontrada" });
    }
    const actual = rows[0];
    if (usuario_id && Number(actual.usuario_id) !== Number(usuario_id)) {
      return res.status(403).json({ status: "error", message: "No tienes permiso para modificar esta tarjeta" });
    }

    let cleanNum = actual.numero_limpio;
    let numeroEnmascarado = actual.numero_enmascarado;
    let tipoFinal = actual.tipo;

    if (numero) {
      const parsedNum = String(numero).replace(/\D/g, "");
      if (parsedNum.length < 15) {
        return res.status(400).json({ status: "error", message: "Número de tarjeta inválido" });
      }
      cleanNum = parsedNum;
      numeroEnmascarado = `**** **** **** ${cleanNum.slice(-4)}`;
      tipoFinal = (tipo && String(tipo).trim()) || detectarTipoTarjetaDisplay(cleanNum);
    } else if (tipo && String(tipo).trim()) {
      tipoFinal = String(tipo).trim();
    }

    const titularFinal = titular ? String(titular).trim().toUpperCase() : actual.titular;
    const mesFinal = mes ? String(mes).trim().padStart(2, "0") : actual.mes;
    const anoFinal = ano ? String(ano).trim().slice(-2) : actual.ano;
    const cvvFinal = cvv ? String(cvv).trim() : actual.cvv;
    const esPrincipal = predeterminada !== undefined ? Boolean(predeterminada) : Boolean(actual.predeterminada);

    if (esPrincipal) {
      await db.query("UPDATE tarjetas_usuario SET predeterminada = FALSE WHERE usuario_id = ?", [actual.usuario_id]);
    }

    await db.query(
      `UPDATE tarjetas_usuario
       SET tipo = ?, numero_enmascarado = ?, numero_limpio = ?, titular = ?, mes = ?, ano = ?, cvv = ?, predeterminada = ?
       WHERE id = ?`,
      [tipoFinal, numeroEnmascarado, cleanNum, titularFinal, mesFinal, anoFinal, cvvFinal, esPrincipal, id]
    );

    const [updated] = await db.query("SELECT * FROM tarjetas_usuario WHERE id = ?", [id]);
    res.json({ status: "ok", message: "Tarjeta actualizada correctamente", tarjeta: updated[0] });
  } catch (err) {
    console.error("Error al actualizar tarjeta:", err);
    res.status(500).json({ status: "error", message: "Error al actualizar la tarjeta" });
  }
});

app.delete("/api/tarjetas/:id", async (req, res) => {
  try {
    const { id } = req.params;
    const [rows] = await db.query("SELECT * FROM tarjetas_usuario WHERE id = ?", [id]);
    if (rows.length === 0) {
      return res.status(404).json({ status: "error", message: "Tarjeta no encontrada" });
    }
    const actual = rows[0];
    await db.query("DELETE FROM tarjetas_usuario WHERE id = ?", [id]);

    if (actual.predeterminada) {
      const [restantes] = await db.query(
        "SELECT id FROM tarjetas_usuario WHERE usuario_id = ? ORDER BY id DESC LIMIT 1",
        [actual.usuario_id]
      );
      if (restantes.length > 0) {
        await db.query("UPDATE tarjetas_usuario SET predeterminada = TRUE WHERE id = ?", [restantes[0].id]);
      }
    }

    res.json({ status: "ok", message: "Tarjeta eliminada correctamente" });
  } catch (err) {
    console.error("Error al eliminar tarjeta:", err);
    res.status(500).json({ status: "error", message: "Error al eliminar la tarjeta" });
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
// 8. Perfil de Usuario y Seguridad de la Cuenta
// -------------------------------------------------------------
app.get("/api/usuarios/:id", async (req, res) => {
  try {
    const { id } = req.params;
    const [rows] = await db.query(
      "SELECT id, email, nombre, COALESCE(foto_url, '') AS foto_url, COALESCE(saldo, 0.00) AS saldo, fecha_creacion FROM usuarios WHERE id = ?",
      [id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ status: "error", message: "Usuario no encontrado" });
    }
    res.json({ status: "ok", usuario: rows[0] });
  } catch (err) {
    res.status(500).json({ status: "error", message: "Error al obtener perfil", error: err.message });
  }
});

app.put("/api/usuarios/:id", async (req, res) => {
  try {
    const { id } = req.params;
    const { nombre, foto_url } = req.body;

    if (!nombre || typeof nombre !== "string" || nombre.trim().length === 0) {
      return res.status(400).json({ status: "error", message: "El nombre es obligatorio" });
    }

    const cleanNombre = nombre.trim();
    const cleanFoto = (foto_url && String(foto_url).trim()) || "";

    const [result] = await db.query(
      "UPDATE usuarios SET nombre = ?, foto_url = ? WHERE id = ?",
      [cleanNombre, cleanFoto, id]
    );

    if (result.affectedRows === 0) {
      return res.status(404).json({ status: "error", message: "Usuario no encontrado" });
    }

    res.json({
      status: "ok",
      message: "Perfil actualizado correctamente ✅",
      usuario: { id: Number(id), nombre: cleanNombre, foto_url: cleanFoto },
    });
  } catch (err) {
    res.status(500).json({ status: "error", message: "Error al actualizar perfil", error: err.message });
  }
});

app.put("/api/usuarios/:id/password", async (req, res) => {
  try {
    const { id } = req.params;
    const { currentPassword, newPassword } = req.body;

    if (!currentPassword || !newPassword) {
      return res.status(400).json({
        status: "error",
        message: "Debes ingresar la contraseña actual y la nueva contraseña",
      });
    }

    if (String(newPassword).length < 6) {
      return res.status(400).json({
        status: "error",
        message: "La nueva contraseña debe tener al menos 6 caracteres",
      });
    }

    const [rows] = await db.query("SELECT id, password FROM usuarios WHERE id = ?", [id]);
    if (rows.length === 0) {
      return res.status(404).json({ status: "error", message: "Usuario no encontrado" });
    }

    const match = await bcrypt.compare(String(currentPassword), rows[0].password);
    if (!match) {
      return res.status(401).json({
        status: "error",
        message: "La contraseña actual es incorrecta",
      });
    }

    const hashed = await bcrypt.hash(String(newPassword), 10);
    await db.query("UPDATE usuarios SET password = ? WHERE id = ?", [hashed, id]);

    res.json({ status: "ok", message: "Contraseña actualizada correctamente 🔒" });
  } catch (err) {
    res.status(500).json({ status: "error", message: "Error al cambiar contraseña", error: err.message });
  }
});

// -------------------------------------------------------------
// 9. Tiendas del Usuario y Productos con Precios
// -------------------------------------------------------------
app.get("/api/usuarios/:id/tiendas", async (req, res) => {
  try {
    const { id } = req.params;
    const [rows] = await db.query(
      "SELECT * FROM puestos WHERE usuario_id = ? ORDER BY id DESC",
      [id]
    );
    res.json(rows);
  } catch (err) {
    res.status(500).json({ status: "error", message: "Error al obtener tiendas del usuario", error: err.message });
  }
});

app.get("/api/tiendas/:tiendaId/productos", async (req, res) => {
  try {
    const { tiendaId } = req.params;
    const [rows] = await db.query(
      "SELECT * FROM productos WHERE tienda_id = ? ORDER BY id DESC",
      [tiendaId]
    );
    res.json(rows);
  } catch (err) {
    res.status(500).json({ status: "error", message: "Error al obtener productos", error: err.message });
  }
});

app.post("/api/tiendas/:tiendaId/productos", async (req, res) => {
  try {
    const { tiendaId } = req.params;
    const { nombre, descripcion, precio, imagen, usuario_id } = req.body;

    if (!nombre || typeof nombre !== "string" || nombre.trim().length === 0) {
      return res.status(400).json({ status: "error", message: "El nombre del producto es obligatorio" });
    }

    const parsedPrecio = Number(precio);
    if (!Number.isFinite(parsedPrecio) || parsedPrecio <= 0) {
      return res.status(400).json({ status: "error", message: "El precio debe ser un número mayor a 0" });
    }

    const [tiendas] = await db.query("SELECT id, usuario_id FROM puestos WHERE id = ?", [tiendaId]);
    if (tiendas.length === 0) {
      return res.status(404).json({ status: "error", message: "Tienda no encontrada" });
    }

    const ownerId = usuario_id !== undefined && usuario_id !== null
      ? Number(usuario_id)
      : tiendas[0].usuario_id;

    const cleanNombre = nombre.trim();
    const cleanDesc = (descripcion && String(descripcion).trim()) || "";
    const cleanImg = (imagen && String(imagen).trim()) || "";

    const [result] = await db.query(
      "INSERT INTO productos (tienda_id, usuario_id, nombre, descripcion, precio, imagen) VALUES (?, ?, ?, ?, ?, ?)",
      [tiendaId, Number.isFinite(ownerId) ? ownerId : null, cleanNombre, cleanDesc, parsedPrecio, cleanImg]
    );

    res.status(201).json({
      status: "ok",
      message: "Producto agregado con éxito ✅",
      producto: {
        id: result.insertId,
        tienda_id: Number(tiendaId),
        usuario_id: Number.isFinite(ownerId) ? ownerId : null,
        nombre: cleanNombre,
        descripcion: cleanDesc,
        precio: parsedPrecio,
        imagen: cleanImg,
        disponible: 1,
      },
    });
  } catch (err) {
    res.status(500).json({ status: "error", message: "Error al agregar producto", error: err.message });
  }
});

app.put("/api/productos/:id", async (req, res) => {
  try {
    const { id } = req.params;
    const { nombre, descripcion, precio, disponible } = req.body;

    const [rows] = await db.query("SELECT * FROM productos WHERE id = ?", [id]);
    if (rows.length === 0) {
      return res.status(404).json({ status: "error", message: "Producto no encontrado" });
    }

    const actual = rows[0];
    const cleanNombre = nombre !== undefined && String(nombre).trim() ? String(nombre).trim() : actual.nombre;
    const cleanDesc = descripcion !== undefined ? String(descripcion).trim() : actual.descripcion;
    const parsedPrecio = precio !== undefined ? Number(precio) : Number(actual.precio);
    if (!Number.isFinite(parsedPrecio) || parsedPrecio <= 0) {
      return res.status(400).json({ status: "error", message: "El precio debe ser mayor a 0" });
    }
    const isDisponible = disponible !== undefined ? (disponible ? 1 : 0) : actual.disponible;

    await db.query(
      "UPDATE productos SET nombre = ?, descripcion = ?, precio = ?, disponible = ? WHERE id = ?",
      [cleanNombre, cleanDesc, parsedPrecio, isDisponible, id]
    );

    res.json({
      status: "ok",
      message: "Producto actualizado ✅",
      producto: { ...actual, nombre: cleanNombre, descripcion: cleanDesc, precio: parsedPrecio, disponible: isDisponible },
    });
  } catch (err) {
    res.status(500).json({ status: "error", message: "Error al actualizar producto", error: err.message });
  }
});

app.delete("/api/productos/:id", async (req, res) => {
  try {
    const { id } = req.params;
    const [result] = await db.query("DELETE FROM productos WHERE id = ?", [id]);
    if (result.affectedRows === 0) {
      return res.status(404).json({ status: "error", message: "Producto no encontrado" });
    }
    res.json({ status: "ok", message: "Producto eliminado" });
  } catch (err) {
    res.status(500).json({ status: "error", message: "Error al eliminar producto", error: err.message });
  }
});

// -------------------------------------------------------------
// 10. Compras, Ventas y Notificaciones diferenciadas (Comprador / Vendedor)
// -------------------------------------------------------------
app.post("/api/compras", async (req, res) => {
  try {
    const { comprador_id, producto_id, cantidad = 1, metodo_pago = "cartera" } = req.body;

    if (!comprador_id || !producto_id) {
      return res.status(400).json({
        status: "error",
        message: "comprador_id y producto_id son obligatorios",
      });
    }

    const qty = Math.max(1, parseInt(cantidad, 10) || 1);

    const [prodRows] = await db.query(
      `SELECT p.*, t.nombre AS tienda_nombre, t.usuario_id AS tienda_owner_id
       FROM productos p
       INNER JOIN puestos t ON p.tienda_id = t.id
       WHERE p.id = ?`,
      [producto_id]
    );

    if (prodRows.length === 0) {
      return res.status(404).json({ status: "error", message: "Producto no encontrado" });
    }

    const prod = prodRows[0];
    if (!prod.disponible) {
      return res.status(400).json({ status: "error", message: "Este producto no está disponible por el momento" });
    }

    const vendedorId = prod.tienda_owner_id || prod.usuario_id || null;
    if (vendedorId && Number(vendedorId) === Number(comprador_id)) {
      return res.status(400).json({
        status: "error",
        message: "No puedes comprar productos de tu propia tienda",
      });
    }

    const [buyerRows] = await db.query(
      "SELECT id, nombre, COALESCE(saldo, 0.00) AS saldo FROM usuarios WHERE id = ?",
      [comprador_id]
    );
    if (buyerRows.length === 0) {
      return res.status(404).json({ status: "error", message: "Comprador no encontrado" });
    }

    const buyer = buyerRows[0];
    const precioUnit = parseFloat(prod.precio);
    const total = Number((precioUnit * qty).toFixed(2));

    if (metodo_pago === "cartera") {
      if (parseFloat(buyer.saldo) < total) {
        return res.status(400).json({
          status: "error",
          message: `Saldo insuficiente en tu cartera ($${parseFloat(buyer.saldo).toFixed(2)} disponibles). Recarga tu cartera para continuar.`,
        });
      }
      await db.query("UPDATE usuarios SET saldo = COALESCE(saldo, 0) - ? WHERE id = ?", [total, comprador_id]);
      if (vendedorId) {
        await db.query("UPDATE usuarios SET saldo = COALESCE(saldo, 0) + ? WHERE id = ?", [total, vendedorId]);
      }
    } else if (metodo_pago === "tarjeta" && vendedorId) {
      await db.query("UPDATE usuarios SET saldo = COALESCE(saldo, 0) + ? WHERE id = ?", [total, vendedorId]);
    }

    const [orderRes] = await db.query(
      `INSERT INTO ordenes
       (producto_id, tienda_id, comprador_id, vendedor_id, producto_nombre, tienda_nombre, cantidad, precio_unitario, total, metodo_pago, estado)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'completada')`,
      [prod.id, prod.tienda_id, comprador_id, vendedorId, prod.nombre, prod.tienda_nombre, qty, precioUnit, total, metodo_pago]
    );

    const ordenId = orderRes.insertId;

    // Notificación para el COMPRADOR
    const buyerMsg = `Compraste ${qty}x "${prod.nombre}" en ${prod.tienda_nombre} por $${total.toFixed(2)} MXN.`;
    await db.query(
      "INSERT INTO notificaciones (usuario_id, orden_id, tipo, titulo, mensaje, monto) VALUES (?, ?, 'compra', ?, ?, ?)",
      [comprador_id, ordenId, "Compra realizada 🛍️", buyerMsg, total]
    );

    // Notificación para el VENDEDOR (si la tienda tiene dueño registrado)
    if (vendedorId) {
      const sellerMsg = `${buyer.nombre} compró ${qty}x "${prod.nombre}" en tu tienda ${prod.tienda_nombre} por $${total.toFixed(2)} MXN.`;
      await db.query(
        "INSERT INTO notificaciones (usuario_id, orden_id, tipo, titulo, mensaje, monto) VALUES (?, ?, 'venta', ?, ?, ?)",
        [vendedorId, ordenId, "¡Nueva venta recibida! 💰", sellerMsg, total]
      );
    }

    const [updatedBuyer] = await db.query("SELECT COALESCE(saldo, 0.00) AS saldo FROM usuarios WHERE id = ?", [comprador_id]);

    res.status(201).json({
      status: "ok",
      message: "Compra realizada con éxito ✅",
      orden: {
        id: ordenId,
        producto_nombre: prod.nombre,
        tienda_nombre: prod.tienda_nombre,
        cantidad: qty,
        total,
        metodo_pago,
      },
      nuevo_saldo: updatedBuyer.length > 0 ? parseFloat(updatedBuyer[0].saldo) : parseFloat(buyer.saldo),
    });
  } catch (err) {
    console.error("Error al procesar compra:", err);
    res.status(500).json({ status: "error", message: "Error al procesar la compra", error: err.message });
  }
});

app.get("/api/notificaciones/:usuarioId", async (req, res) => {
  try {
    const { usuarioId } = req.params;
    const { tipo } = req.query;

    let sql = "SELECT * FROM notificaciones WHERE usuario_id = ?";
    const params = [usuarioId];

    if (tipo === "compra" || tipo === "venta") {
      sql += " AND tipo = ?";
      params.push(tipo);
    }

    sql += " ORDER BY id DESC LIMIT 50";
    const [rows] = await db.query(sql, params);

    const [countRows] = await db.query(
      "SELECT COUNT(*) AS unread FROM notificaciones WHERE usuario_id = ? AND leida = FALSE",
      [usuarioId]
    );

    res.json({
      status: "ok",
      unreadCount: countRows[0]?.unread || 0,
      notificaciones: rows,
    });
  } catch (err) {
    res.status(500).json({ status: "error", message: "Error al obtener notificaciones", error: err.message });
  }
});

app.put("/api/notificaciones/:id/leer", async (req, res) => {
  try {
    const { id } = req.params;
    await db.query("UPDATE notificaciones SET leida = TRUE WHERE id = ?", [id]);
    res.json({ status: "ok" });
  } catch (err) {
    res.status(500).json({ status: "error", message: "Error al marcar notificación", error: err.message });
  }
});

app.put("/api/notificaciones/usuario/:usuarioId/leer-todas", async (req, res) => {
  try {
    const { usuarioId } = req.params;
    await db.query("UPDATE notificaciones SET leida = TRUE WHERE usuario_id = ?", [usuarioId]);
    res.json({ status: "ok", message: "Todas las notificaciones marcadas como leídas" });
  } catch (err) {
    res.status(500).json({ status: "error", message: "Error al marcar notificaciones", error: err.message });
  }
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
