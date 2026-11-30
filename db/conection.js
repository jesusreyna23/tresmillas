// Cargar variables de entorno desde .env si existe (Node.js 20+)
try {
  if (typeof process.loadEnvFile === "function") {
    process.loadEnvFile();
  }
} catch (_) {}

const mysql = require("mysql2/promise");

// Configuración de la base de datos con soporte para variables de entorno y valores por defecto
const dbConfig = {
  host: process.env.DB_HOST || "localhost",
  user: process.env.DB_USER || "root",
  password: process.env.DB_PASSWORD !== undefined ? process.env.DB_PASSWORD : "JesRey1290",
  database: process.env.DB_NAME || "link_inovatec",
  port: Number(process.env.DB_PORT) || 3306,
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,
  enableKeepAlive: true,
  keepAliveInitialDelay: 0
};

// Crear el pool de conexiones
const pool = mysql.createPool(dbConfig);

// Inicializar la tabla 'usuarios' si no existe
async function initUsuariosTable() {
  const createTableSql = `
    CREATE TABLE IF NOT EXISTS usuarios (
      id INT AUTO_INCREMENT PRIMARY KEY,
      email VARCHAR(255) NOT NULL UNIQUE,
      password VARCHAR(255) NOT NULL,
      nombre VARCHAR(150) NOT NULL,
      saldo DECIMAL(10,2) DEFAULT 450.00,
      lat DECIMAL(10,8) DEFAULT NULL,
      lng DECIMAL(11,8) DEFAULT NULL,
      fecha_creacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
  `;
  try {
    await pool.query(createTableSql);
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

// Probar conexión activa y obtener estado
async function testConnection() {
  try {
    const connection = await pool.getConnection();
    console.log(`Conexión exitosa a MySQL [${dbConfig.database}@${dbConfig.host}:${dbConfig.port}] ✅`);
    connection.release();
    await initUsuariosTable();
    await initPuestosTable();
    await initPagosTable();
    return { ok: true, host: dbConfig.host, database: dbConfig.database };
  } catch (err) {
    console.error("Error al conectar con la base de datos MySQL ❌:");
    console.error(`- Código: ${err.code}`);
    console.error(`- Mensaje: ${err.message}`);
    console.error(`- Host intentado: ${dbConfig.host}:${dbConfig.port}`);
    console.error(`- Usuario: ${dbConfig.user}`);
    console.error(`- Base de datos: ${dbConfig.database}`);
    return { ok: false, error: err.message, code: err.code };
  }
}

// Adjuntar métodos de utilidad al pool sin sobreescribir propiedades internas de mysql2
pool.testConnection = testConnection;
pool.initPuestosTable = initPuestosTable;
pool.dbConfig = dbConfig;

module.exports = pool;
