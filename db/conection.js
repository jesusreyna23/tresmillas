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
      firebase_uid VARCHAR(128) DEFAULT NULL UNIQUE,
      email VARCHAR(255) NOT NULL UNIQUE,
      password VARCHAR(255) NOT NULL DEFAULT '',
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
    try {
      const [fbCols] = await pool.query("SHOW COLUMNS FROM usuarios LIKE 'firebase_uid'");
      if (fbCols.length === 0) {
        await pool.query("ALTER TABLE usuarios ADD COLUMN firebase_uid VARCHAR(128) DEFAULT NULL UNIQUE AFTER id");
      }
    } catch (_) {}
    try {
      await pool.query("ALTER TABLE usuarios MODIFY COLUMN password VARCHAR(255) NOT NULL DEFAULT ''");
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

    // Verificar qué puestos iniciales faltan e insertarlos sin duplicar
    const [existingRows] = await pool.query("SELECT LOWER(nombre) AS nombre FROM puestos");
    const existingNames = new Set(existingRows.map((r) => r.nombre));

    const defaultPuestos = [
      // Taquería Mexicana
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
        "Tacos al Pastor Don Chuy",
        "Taquería Mexicana",
        "Calle Gama #44, Centro",
        "4871023344",
        "https://images.unsplash.com/photo-1565299585323-38d6b0865b47?w=500",
        4.9,
        "0.6 km",
        "https://maps.google.com/?q=Tacos+Don+Chuy+Rioverde"
      ],
      [
        "Taquería Los Compadres",
        "Taquería Mexicana",
        "Blvd. Carlos Jonguitud Barrios #210",
        "4871189922",
        "https://images.unsplash.com/photo-1599974579688-8dbdd335c77f?w=500",
        4.7,
        "1.2 km",
        "https://maps.google.com/?q=Taqueria+Los+Compadres+Rioverde"
      ],
      // Comida Rápida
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
        "Burger Station 3M",
        "Comida Rápida",
        "Calle Hidalgo #218, Centro",
        "4871094512",
        "https://images.unsplash.com/photo-1550547660-d9450f859349?w=500",
        4.8,
        "0.8 km",
        "https://maps.google.com/?q=Burger+Station+3M+Rioverde"
      ],
      [
        "Hot Dogs & Papas El Riel",
        "Comida Rápida",
        "Plaza San Juan #15",
        "4871127788",
        "https://images.unsplash.com/photo-1619740455993-9e612b1af08a?w=500",
        4.6,
        "0.9 km",
        "https://maps.google.com/?q=Hot+Dogs+El+Riel+Rioverde"
      ],
      // Pizzería Italiana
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
        "Pizzería Bella Napoli",
        "Pizzería Italiana",
        "Av. Centenario #85",
        "4871345678",
        "https://images.unsplash.com/photo-1574071318508-1cdbab80d002?w=500",
        4.8,
        "1.5 km",
        "https://maps.google.com/?q=Pizzeria+Bella+Napoli+Rioverde"
      ],
      [
        "La Nonna Trattoria & Pizza",
        "Pizzería Italiana",
        "Calle Escandón #120",
        "4871459012",
        "https://images.unsplash.com/photo-1604382354936-07c5d9983bd3?w=500",
        4.7,
        "1.8 km",
        "https://maps.google.com/?q=La+Nonna+Rioverde"
      ],
      // Cafetería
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
        "Café Central Rioverde",
        "Cafetería",
        "Plaza Constitución #8, Centro",
        "4871223399",
        "https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?w=500",
        4.8,
        "0.4 km",
        "https://maps.google.com/?q=Cafe+Central+Rioverde"
      ],
      [
        "Barra de Café El Mirador",
        "Cafetería",
        "Calle Reyes #92",
        "4871554433",
        "https://images.unsplash.com/photo-1509042239860-f550ce710b93?w=500",
        4.7,
        "1.0 km",
        "https://maps.google.com/?q=Barra+El+Mirador+Rioverde"
      ],
      // Tortas y Lonches
      [
        "Tortas y Lonches Don Pepe",
        "Tortas y Lonches",
        "Madero #88",
        "4873332145",
        "https://images.unsplash.com/photo-1565299585323-38d6b0865b47?w=500",
        4.8,
        "0.7 km",
        "https://maps.google.com/?q=Tortas+Don+Pepe+Rioverde"
      ],
      [
        "Lonchería La Plaza",
        "Tortas y Lonches",
        "Mercado Cristóbal Colón, Local 5",
        "4871667788",
        "https://images.unsplash.com/photo-1528735602780-2552fd46c7af?w=500",
        4.7,
        "0.4 km",
        "https://maps.google.com/?q=Loncheria+La+Plaza+Rioverde"
      ],
      [
        "Tortas Ahogadas El Tapatío",
        "Tortas y Lonches",
        "Calle Jiménez #140",
        "4871778899",
        "https://images.unsplash.com/photo-1619096252214-ef06c45683e3?w=500",
        4.6,
        "1.3 km",
        "https://maps.google.com/?q=Tortas+El+Tapatio+Rioverde"
      ],
      // Antojitos Mexicanos
      [
        "Antojitos Doña Lety",
        "Antojitos Mexicanos",
        "Calle Zaragoza #405, Rioverde",
        "4871112233",
        "https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=500",
        4.9,
        "0.6 km",
        "https://maps.google.com/?q=Antojitos+Dona+Lety+Rioverde"
      ],
      [
        "Gorditas y Sopes Doña Mary",
        "Antojitos Mexicanos",
        "Mercado Cristóbal Colón, Local 18",
        "4871889900",
        "https://images.unsplash.com/photo-1613514785940-daed07799d9b?w=500",
        4.8,
        "0.5 km",
        "https://maps.google.com/?q=Gorditas+Dona+Mary+Rioverde"
      ],
      [
        "Quesadillas y Huaraches La Güera",
        "Antojitos Mexicanos",
        "Calle Aldama #76",
        "4871990011",
        "https://images.unsplash.com/photo-1584208632869-05fa2b2a5934?w=500",
        4.7,
        "0.9 km",
        "https://maps.google.com/?q=Quesadillas+La+Guera+Rioverde"
      ],
      // Mariscos
      [
        "Mariscos El Farolito",
        "Mariscos",
        "Boulevard Universitario #501",
        "4871213434",
        "https://images.unsplash.com/photo-1559339352-11d035aa65de?w=500",
        4.8,
        "1.6 km",
        "https://maps.google.com/?q=Mariscos+El+Farolito+Rioverde"
      ],
      [
        "Coctelería y Ceviches Puerto Rico",
        "Mariscos",
        "Calle Insurgentes #230",
        "4871314545",
        "https://images.unsplash.com/photo-1565680018434-b513d5e5fd47?w=500",
        4.7,
        "1.3 km",
        "https://maps.google.com/?q=Cocteleria+Puerto+Rico+Rioverde"
      ],
      // Cocina Tradicional
      [
        "Restaurante El Campanario",
        "Cocina Tradicional",
        "Calle Porfirio Díaz #214, Centro",
        "4871415656",
        "https://images.unsplash.com/photo-1504674900247-0877df9cc836?w=500",
        4.8,
        "0.6 km",
        "https://maps.google.com/?q=Restaurante+El+Campanario+Rioverde"
      ],
      [
        "Asador La Brasa Norteña",
        "Cocina Tradicional",
        "Carretera Rioverde - Cd. Fernández #80",
        "4871516767",
        "https://images.unsplash.com/photo-1544025162-d76694265947?w=500",
        4.9,
        "2.1 km",
        "https://maps.google.com/?q=Asador+La+Brasa+Nortena+Rioverde"
      ],
      // Postres y Helados
      [
        "Nevería La Michoacana Centro",
        "Postres y Helados",
        "Plaza Principal #28",
        "4871617878",
        "https://images.unsplash.com/photo-1563805042-7684c019e1cb?w=500",
        4.9,
        "0.3 km",
        "https://maps.google.com/?q=La+Michoacana+Rioverde"
      ],
      [
        "Crepas y Waffles Dulce Tentación",
        "Postres y Helados",
        "Calle Guerrero #54",
        "4871718989",
        "https://images.unsplash.com/photo-1519676867240-f03562e64548?w=500",
        4.7,
        "0.7 km",
        "https://maps.google.com/?q=Dulce+Tentacion+Rioverde"
      ],
      // Bebidas y Aguas Frescas
      [
        "Aguas Frescas El Manantial",
        "Bebidas y Aguas Frescas",
        "Jardín Hidalgo #14",
        "4871819090",
        "https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?w=500",
        4.8,
        "0.4 km",
        "https://maps.google.com/?q=Aguas+Frescas+El+Manantial+Rioverde"
      ],
      [
        "Jugos y Licuados Vida Sana",
        "Bebidas y Aguas Frescas",
        "Av. Morelos #115",
        "4871910101",
        "https://images.unsplash.com/photo-1622597467836-f3285f2131b8?w=500",
        4.7,
        "0.8 km",
        "https://maps.google.com/?q=Jugos+Vida+Sana+Rioverde"
      ],
      // Puesto ficticio para pruebas de pasarela de pagos
      [
        "Tienda Demo Pasarela 3M (Prueba)",
        "Pruebas y Demo",
        "Calle Ficticia #123, Zona Demo",
        "4870000000",
        "https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=500",
        5.0,
        "0.1 km",
        "https://maps.google.com/?q=Rioverde+SLP"
      ]
    ];

    let insertedCount = 0;
    for (const p of defaultPuestos) {
      if (!existingNames.has(p[0].toLowerCase())) {
        await pool.query(
          "INSERT INTO puestos (nombre, categoria, direccion, telefono, imagen, rating, distancia, url) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
          p
        );
        insertedCount++;
      }
    }
    if (insertedCount > 0) {
      console.log(`Tabla 'puestos' actualizada con ${insertedCount} puestos de muestra ✅`);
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
    const [puestosSinProductos] = await pool.query(`
      SELECT p.id, p.nombre, p.categoria
      FROM puestos p
      LEFT JOIN productos pr ON pr.tienda_id = p.id
      WHERE pr.id IS NULL
    `);

    if (puestosSinProductos.length > 0) {
      const catalogoPorVariedad = [
        {
          match: ["taquer", "taco"],
          items: [
            ["Orden de 5 Tacos al Pastor", "Con piña, cebolla, cilantro y salsa", 75.00],
            ["Gringa Especial", "Tortilla de harina con queso y pastor", 65.00],
          ],
        },
        {
          match: ["comida rápida", "hamburguesa", "burger", "hot dog"],
          items: [
            ["Hamburguesa Clásica 3M", "Carne de res, queso cheddar y papas", 110.00],
            ["Malteada de Chocolate", "450 ml bien fría", 55.00],
          ],
        },
        {
          match: ["pizzer", "pizza"],
          items: [
            ["Pizza Pepperoni Mediana", "8 rebanadas recién horneadas", 165.00],
            ["Orden de Pan de Ajo", "4 piezas con queso gratinado", 50.00],
          ],
        },
        {
          match: ["cafeter", "café", "cafe"],
          items: [
            ["Capuchino Grande", "Café de grano recién molido", 58.00],
            ["Rebanada de Pastel Tres Leches", "Porción individual", 65.00],
          ],
        },
        {
          match: ["antojito", "gordita", "quesadilla"],
          items: [
            ["Orden de 3 Gorditas Rellenas", "Chicharrón, deshebrada o frijol con queso", 78.00],
            ["Sopes Tradicionales (2 pzas)", "Con frijoles, crema, queso y salsa verde", 60.00],
          ],
        },
        {
          match: ["marisco", "ceviche", "coctel"],
          items: [
            ["Cóctel de Camarón Grande", "Con aguacate, cilantro y galletas saladas", 145.00],
            ["Tostada de Ceviche de Pescado", "Fresco con limón y salsa habanera", 55.00],
          ],
        },
        {
          match: ["cocina tradicional", "asador", "restaurante"],
          items: [
            ["Platillo Regional del Día", "Incluye arroz, frijoles y tortillas hechas a mano", 125.00],
            ["Enchiladas Huastecas", "Orden de 4 piezas con cecina y queso fresco", 115.00],
          ],
        },
        {
          match: ["postre", "helado", "never", "crepa"],
          items: [
            ["Helado Doble Artesanal", "Vainilla, fresa o chocolate en barquillo", 48.00],
            ["Crepa de Nutella y Fresa", "Recién preparada con azúcar glass", 75.00],
          ],
        },
        {
          match: ["bebida", "agua", "jugo"],
          items: [
            ["Agua Fresca 1 Litro", "Horchata, jamaica o limón con chía", 38.00],
            ["Jugo Verde Energético", "Nopal, piña, apio y naranja (500 ml)", 45.00],
          ],
        },
        {
          match: ["pruebas y demo", "demo pasarela"],
          items: [
            ["Producto Demo Básico", "Artículo ficticio para probar pagos pequeños en pasarela", 10.00],
            ["Combo Prueba Estándar", "Producto ficticio para validar cobro con tarjeta o saldo", 50.00],
            ["Paquete Demo Premium", "Artículo ficticio para probar montos medios en pasarela", 150.00],
          ],
        },
      ];

      const defaultItems = [
        ["Torta Especial de la Casa", "Con aguacate, jamón y queso", 70.00],
        ["Agua Fresca 1 Litro", "Horchata o Jamaica natural", 35.00],
      ];

      for (const p of puestosSinProductos) {
        const text = `${p.categoria || ""} ${p.nombre || ""}`.toLowerCase();
        const found = catalogoPorVariedad.find((entry) =>
          entry.match.some((kw) => text.includes(kw))
        );
        const items = found ? found.items : defaultItems;
        for (const [prodNombre, prodDesc, prodPrecio] of items) {
          await pool.query(
            "INSERT INTO productos (tienda_id, usuario_id, nombre, descripcion, precio) VALUES (?, ?, ?, ?, ?)",
            [p.id, null, prodNombre, prodDesc, prodPrecio]
          );
        }
      }
    }
    console.log("Tabla 'productos' inicializada correctamente ✅");
  } catch (err) {
    console.error("Aviso al verificar tabla 'productos':", err.message);
  }
}

// Inicializar tabla 'tarjetas_usuario'
async function initTarjetasTable() {
  const createTarjetasSql = `
    CREATE TABLE IF NOT EXISTS tarjetas_usuario (
      id INT AUTO_INCREMENT PRIMARY KEY,
      usuario_id INT NOT NULL,
      tipo VARCHAR(50) NOT NULL DEFAULT 'Visa',
      numero_enmascarado VARCHAR(30) NOT NULL,
      numero_limpio VARCHAR(25) NOT NULL,
      titular VARCHAR(120) NOT NULL,
      mes VARCHAR(4) NOT NULL,
      ano VARCHAR(4) NOT NULL,
      cvv VARCHAR(6) NOT NULL DEFAULT '123',
      predeterminada BOOLEAN DEFAULT FALSE,
      fecha_creacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      INDEX idx_tarjetas_usuario (usuario_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
  `;

  try {
    await pool.query(createTarjetasSql);
    console.log("Tabla 'tarjetas_usuario' inicializada correctamente ✅");
  } catch (err) {
    console.error("Aviso al verificar tabla 'tarjetas_usuario':", err.message);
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
    await initTarjetasTable();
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
