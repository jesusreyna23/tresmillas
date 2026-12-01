const path = require("path");
const fs = require("fs");

// Cargar variables de entorno desde .env buscando en la ruta actual y superior
const envPaths = [
  path.resolve(process.cwd(), ".env"),
  path.resolve(__dirname, "../.env"),
  path.resolve(__dirname, ".env")
];

for (const envPath of envPaths) {
  if (fs.existsSync(envPath)) {
    try {
      if (typeof process.loadEnvFile === "function") {
        process.loadEnvFile(envPath);
        break;
      }
    } catch (_) {}
  }
}

const mysql = require("mysql2/promise");

// Configuración de la base de datos con soporte para .env, Render y Railway
const connectionUrl = process.env.DATABASE_URL || process.env.MYSQL_URL;

const resolvedHost = process.env.DB_HOST || process.env.MYSQLHOST || "localhost";
const resolvedUser = process.env.DB_USER || process.env.MYSQLUSER || "root";
const resolvedPassword =
  process.env.DB_PASSWORD !== undefined
    ? process.env.DB_PASSWORD
    : process.env.MYSQLPASSWORD !== undefined
      ? process.env.MYSQLPASSWORD
      : "JesRey1290";
const resolvedDb = process.env.DB_NAME || process.env.MYSQLDATABASE || "link_inovatec";
const resolvedPort = Number(process.env.DB_PORT || process.env.MYSQLPORT) || 3306;

const useSsl =
  process.env.DB_SSL === "true" ||
  process.env.MYSQL_SSL === "true" ||
  (connectionUrl && (connectionUrl.includes("rlwy.net") || connectionUrl.includes("railway"))) ||
  resolvedHost.includes("rlwy.net") ||
  resolvedHost.includes("railway");

let pool;
let dbConfig;

if (connectionUrl) {
  // Conexión mediante URI completa (ej. MYSQL_URL de Railway o DATABASE_URL)
  dbConfig = {
    uri: connectionUrl,
    waitForConnections: true,
    connectionLimit: Number(process.env.DB_CONNECTION_LIMIT) || 10,
    queueLimit: 0,
    enableKeepAlive: true,
    keepAliveInitialDelay: 0
  };

  if (useSsl) {
    dbConfig.ssl = { rejectUnauthorized: false };
  }

  pool = mysql.createPool(dbConfig);
} else {
  // Conexión mediante variables individuales (.env local o MYSQLHOST/MYSQLPORT/etc. de Railway)
  dbConfig = {
    host: resolvedHost,
    user: resolvedUser,
    password: resolvedPassword,
    database: resolvedDb,
    port: resolvedPort,
    waitForConnections: true,
    connectionLimit: Number(process.env.DB_CONNECTION_LIMIT) || 10,
    queueLimit: 0,
    enableKeepAlive: true,
    keepAliveInitialDelay: 0
  };

  if (useSsl) {
    dbConfig.ssl = { rejectUnauthorized: false };
  }

  pool = mysql.createPool(dbConfig);
}

// Inicializar la tabla 'usuarios' si no existe
async function initUsuariosTable() {
  const createTableSql = `
    CREATE TABLE IF NOT EXISTS usuarios (
      id INT AUTO_INCREMENT PRIMARY KEY,
      email VARCHAR(255) NOT NULL UNIQUE,
      password VARCHAR(255) NOT NULL,
      nombre VARCHAR(150) NOT NULL,
      foto_url VARCHAR(500) DEFAULT '',
      saldo DECIMAL(10,2) DEFAULT 450.00,
      lat DECIMAL(10,8) DEFAULT NULL,
      lng DECIMAL(11,8) DEFAULT NULL,
      fecha_creacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
  `;
  try {
    await pool.query(createTableSql);
    try {
      const [cols] = await pool.query("SHOW COLUMNS FROM usuarios LIKE 'foto_url'");
      if (cols.length === 0) {
        await pool.query("ALTER TABLE usuarios ADD COLUMN foto_url VARCHAR(500) DEFAULT ''");
      }
    } catch (_) {}
    console.log("Tabla 'usuarios' verificada/inicializada correctamente ✅");
  } catch (err) {
    console.error("Aviso al verificar tabla 'usuarios':", err.message);
  }
}

// Inicializar la tabla 'puestos' si no existe y poblarla con datos iniciales
async function initPuestosTable() {
  const createTableSql = `
    CREATE TABLE IF NOT EXISTS puestos (
      id INT AUTO_INCREMENT PRIMARY KEY,
      usuario_id INT DEFAULT NULL,
      nombre VARCHAR(150) NOT NULL,
      categoria VARCHAR(100) NOT NULL,
      direccion VARCHAR(255) DEFAULT 'Rioverde, S.L.P.',
      telefono VARCHAR(50) DEFAULT '',
      imagen VARCHAR(255) DEFAULT '',
      rating DECIMAL(3,1) DEFAULT 5.0,
      distancia VARCHAR(50) DEFAULT '0.5 km',
      lat DECIMAL(10,8) DEFAULT NULL,
      lng DECIMAL(11,8) DEFAULT NULL,
      horario VARCHAR(100) DEFAULT '09:00 - 22:00',
      url VARCHAR(255) DEFAULT '',
      seccion VARCHAR(50) DEFAULT 'Puestos',
      fecha_creacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
  `;

  try {
    await pool.query(createTableSql);
    try {
      const [cols] = await pool.query("SHOW COLUMNS FROM puestos LIKE 'usuario_id'");
      if (cols.length === 0) {
        await pool.query("ALTER TABLE puestos ADD COLUMN usuario_id INT DEFAULT NULL");
      }
    } catch (_) {}

    // Verificar si ya tiene registros; si no, insertar datos iniciales
    const [rows] = await pool.query("SELECT COUNT(*) AS total FROM puestos");
    if (rows[0].total === 0) {
      const defaultPuestos = [
        [
          "Tacos El Güero",
          "Taquería Mexicana",
          "Plaza Principal #12, Centro",
          "4871234567",
          "https://images.unsplash.com/photo-1551504734-5ee1c4a1479b?w=500",
          4.8,
          "0.5 km",
          "https://maps.google.com/?q=Tacos+El+Guero+Rioverde"
        ],
        [
          "Hamburguesas & Snacks La Estación",
          "Comida Rápida",
          "Av. Constitución #104",
          "4879876543",
          "https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500",
          4.7,
          "1.1 km",
          "https://maps.google.com/?q=Hamburguesas+La+Estacion+Rioverde"
        ],
        [
          "Pizzería San Ángel",
          "Pizzería Italiana",
          "Calle Morelos #302",
          "4875551234",
          "https://images.unsplash.com/photo-1513104890138-7c749659a591?w=500",
          4.9,
          "1.4 km",
          "https://maps.google.com/?q=Pizzeria+San+Angel+Rioverde"
        ],
        [
          "Café y Postres La Esquina",
          "Cafetería",
          "Hidalgo #45",
          "4874447890",
          "https://images.unsplash.com/photo-1501339847302-ac426a4a7cbb?w=500",
          4.6,
          "0.3 km",
          "https://maps.google.com/?q=Cafe+La+Esquina+Rioverde"
        ],
        [
          "Tortas y Lonches Don Pepe",
          "Tortas y Lonches",
          "Madero #88",
          "4873332145",
          "https://images.unsplash.com/photo-1565299585323-38d6b0865b47?w=500",
          4.8,
          "0.7 km",
          "https://maps.google.com/?q=Tortas+Don+Pepe+Rioverde"
        ]
      ];

      for (const p of defaultPuestos) {
        await pool.query(
          "INSERT INTO puestos (nombre, categoria, direccion, telefono, imagen, rating, distancia, url) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
          p
        );
      }
      console.log("Tabla 'puestos' inicializada con datos de muestra ✅");
    }
  } catch (err) {
    console.error("Aviso al verificar tabla 'puestos':", err.message);
  }
}

// Inicializar la tabla 'pagos_mercadopago' y columna 'saldo' en usuarios
async function initPagosTable() {
  const createTableSql = `
    CREATE TABLE IF NOT EXISTS pagos_mercadopago (
      id INT AUTO_INCREMENT PRIMARY KEY,
      usuario_id INT DEFAULT NULL,
      mp_payment_id VARCHAR(100) DEFAULT NULL,
      monto DECIMAL(10,2) NOT NULL,
      moneda VARCHAR(10) DEFAULT 'MXN',
      metodo_pago VARCHAR(50) DEFAULT 'credit_card',
      tipo_tarjeta VARCHAR(50) DEFAULT 'credit_card',
      ultimos_cuatro VARCHAR(4) DEFAULT '',
      titular VARCHAR(150) DEFAULT '',
      estado VARCHAR(50) DEFAULT 'pending',
      detalle_estado VARCHAR(100) DEFAULT '',
      descripcion VARCHAR(255) DEFAULT '',
      fecha_creacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
  `;

  try {
    await pool.query(createTableSql);

    // Agregar columna 'saldo' a la tabla 'usuarios' si no existe
    try {
      const [cols] = await pool.query("SHOW COLUMNS FROM usuarios LIKE 'saldo'");
      if (cols.length === 0) {
        await pool.query("ALTER TABLE usuarios ADD COLUMN saldo DECIMAL(10,2) DEFAULT 450.00");
        console.log("Columna 'saldo' agregada a tabla 'usuarios' ✅");
      }
    } catch (e) {
      // Ignorar si falla
    }

    console.log("Tabla 'pagos_mercadopago' inicializada correctamente ✅");
  } catch (err) {
    console.error("Aviso al verificar tabla 'pagos_mercadopago':", err.message);
  }
}

// Inicializar la tabla 'productos' si no existe y poblarla con productos de muestra
async function initProductosTable() {
  const createTableSql = `
    CREATE TABLE IF NOT EXISTS productos (
      id INT AUTO_INCREMENT PRIMARY KEY,
      tienda_id INT NOT NULL,
      usuario_id INT DEFAULT NULL,
      nombre VARCHAR(150) NOT NULL,
      descripcion VARCHAR(255) DEFAULT '',
      precio DECIMAL(10,2) NOT NULL,
      imagen VARCHAR(255) DEFAULT '',
      disponible BOOLEAN DEFAULT TRUE,
      fecha_creacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      INDEX idx_productos_tienda (tienda_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
  `;
  try {
    await pool.query(createTableSql);
    const [rows] = await pool.query("SELECT COUNT(*) AS total FROM productos");
    if (rows[0].total === 0) {
      const [puestosRows] = await pool.query("SELECT id, nombre FROM puestos ORDER BY id ASC LIMIT 5");
      if (puestosRows.length > 0) {
        const sampleProducts = [];
        for (const p of puestosRows) {
          if (p.nombre.toLowerCase().includes("taco")) {
            sampleProducts.push([p.id, null, "Orden de 5 Tacos al Pastor", "Con piña, cebolla, cilantro y salsa", 75.00]);
            sampleProducts.push([p.id, null, "Gringa Especial", "Tortilla de harina con queso y pastor", 65.00]);
          } else if (p.nombre.toLowerCase().includes("hamburguesa")) {
            sampleProducts.push([p.id, null, "Hamburguesa Clásica 3M", "Carne de res, queso cheddar y papas", 110.00]);
            sampleProducts.push([p.id, null, "Malteada de Chocolate", "450 ml bien fría", 55.00]);
          } else if (p.nombre.toLowerCase().includes("pizza")) {
            sampleProducts.push([p.id, null, "Pizza Pepperoni Mediana", "8 rebanadas recién horneadas", 165.00]);
            sampleProducts.push([p.id, null, "Orden de Pan de Ajo", "4 piezas con queso gratinado", 50.00]);
          } else if (p.nombre.toLowerCase().includes("café") || p.nombre.toLowerCase().includes("cafe")) {
            sampleProducts.push([p.id, null, "Capuchino Grande", "Café de grano recién molido", 58.00]);
            sampleProducts.push([p.id, null, "Rebanada de Pastel Tres Leches", "Porción individual", 65.00]);
          } else {
            sampleProducts.push([p.id, null, "Torta Especial de la Casa", "Con aguacate, jamón y queso", 70.00]);
            sampleProducts.push([p.id, null, "Agua Fresca 1 Litro", "Horchata o Jamaica natural", 35.00]);
          }
        }
        for (const prod of sampleProducts) {
          await pool.query(
            "INSERT INTO productos (tienda_id, usuario_id, nombre, descripcion, precio) VALUES (?, ?, ?, ?, ?)",
            prod
          );
        }
      }
    }
    console.log("Tabla 'productos' inicializada correctamente ✅");
  } catch (err) {
    console.error("Aviso al verificar tabla 'productos':", err.message);
  }
}

// Inicializar tablas 'ordenes' y 'notificaciones'
async function initOrdenesYNotificacionesTables() {
  const createOrdenesSql = `
    CREATE TABLE IF NOT EXISTS ordenes (
      id INT AUTO_INCREMENT PRIMARY KEY,
      producto_id INT NOT NULL,
      tienda_id INT NOT NULL,
      comprador_id INT NOT NULL,
      vendedor_id INT DEFAULT NULL,
      producto_nombre VARCHAR(150) NOT NULL,
      tienda_nombre VARCHAR(150) NOT NULL,
      cantidad INT DEFAULT 1,
      precio_unitario DECIMAL(10,2) NOT NULL,
      total DECIMAL(10,2) NOT NULL,
      metodo_pago VARCHAR(50) DEFAULT 'cartera',
      estado VARCHAR(50) DEFAULT 'completada',
      fecha_creacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
  `;

  const createNotifSql = `
    CREATE TABLE IF NOT EXISTS notificaciones (
      id INT AUTO_INCREMENT PRIMARY KEY,
      usuario_id INT NOT NULL,
      orden_id INT DEFAULT NULL,
      tipo VARCHAR(30) NOT NULL DEFAULT 'sistema',
      titulo VARCHAR(150) NOT NULL,
      mensaje TEXT NOT NULL,
      monto DECIMAL(10,2) DEFAULT 0.00,
      leida BOOLEAN DEFAULT FALSE,
      fecha_creacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      INDEX idx_notif_usuario (usuario_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
  `;

  try {
    await pool.query(createOrdenesSql);
    await pool.query(createNotifSql);
    console.log("Tablas 'ordenes' y 'notificaciones' inicializadas correctamente ✅");
  } catch (err) {
    console.error("Aviso al verificar 'ordenes'/'notificaciones':", err.message);
  }
}

// Probar conexión activa y obtener estado
async function testConnection() {
  try {
    const connection = await pool.getConnection();
    const dbName = dbConfig.database || "(base de datos)";
    const dbHost = dbConfig.host || (connectionUrl ? "URL_REMOTA" : "localhost");
    const dbPort = dbConfig.port || 3306;
    console.log(`Conexión exitosa a MySQL [${dbName}@${dbHost}:${dbPort}] ✅`);
    connection.release();
    await initUsuariosTable();
    await initPuestosTable();
    await initPagosTable();
    await initProductosTable();
    await initOrdenesYNotificacionesTables();
    return { ok: true, host: dbHost, database: dbName };
  } catch (err) {
    console.error("Error al conectar con la base de datos MySQL ❌:");
    console.error(`- Código: ${err.code}`);
    console.error(`- Mensaje: ${err.message}`);
    console.error(`- Host intentado: ${dbConfig.host || (connectionUrl ? "URI Remota" : "localhost")}:${dbConfig.port || 3306}`);
    console.error(`- Usuario: ${dbConfig.user || "(configurado en URI/env)"}`);
    console.error(`- Base de datos: ${dbConfig.database || "(configurado en URI/env)"}`);
    return { ok: false, error: err.message, code: err.code };
  }
}

// Adjuntar métodos de utilidad al pool sin sobreescribir propiedades internas de mysql2
pool.testConnection = testConnection;
pool.initPuestosTable = initPuestosTable;
pool.dbConfig = dbConfig;

module.exports = pool;
