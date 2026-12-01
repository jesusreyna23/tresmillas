const bcrypt = require("bcryptjs");
const db = require("./db/conection"); // tu conexión MySQL

async function migrarPasswords() {
  try {
    // 1. Obtener todos los usuarios
    const [usuarios] = await db.query("SELECT id, password FROM usuarios");

    for (const u of usuarios) {
      const pass = u.password;

      // 2. Verificar si ya está en formato bcrypt
      // Un hash bcrypt siempre empieza con "$2a$" o "$2b$"
      if (pass.startsWith("$2a$") || pass.startsWith("$2b$")) {
        console.log(`Usuario ${u.id} ya tiene hash bcrypt, se omite ✅`);
        continue;
      }

      // 3. Generar hash nuevo
      const hash = await bcrypt.hash(pass, 10);

      // 4. Actualizar en la base de datos
      await db.query("UPDATE usuarios SET password=? WHERE id=?", [hash, u.id]);
      console.log(`Usuario ${u.id} migrado con éxito 🔒`);
    }

    console.log("Migración completada 🚀");
    process.exit();
  } catch (err) {
    console.error("Error en la migración:", err);
    process.exit(1);
  }
}

migrarPasswords();
