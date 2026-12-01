# 📋 Documento de Correcciones y Mejoras - Proyecto "3 MILLAS"

Este documento detalla todas las inconsistencias, errores técnicos y fallas de seguridad identificadas en el sistema de **Login**, **Registro**, **Backend (Node.js)** y **Frontend (Flutter)**, así como las soluciones y rediseños aplicados en todas las secciones de la aplicación.

---

## 1. 🚨 Errores Críticos Identificados

### A. Sistema de Registro (Backend y Frontend)

1. **Inconsistencia fatal de datos al registrar usuario (`userId: null`)**:
   - **Error**: En el backend original (`index.js`), la ruta `/registro` respondía únicamente `{ message: "Usuario registrado ✅" }`. Sin embargo, en el frontend (`registro.dart`), el código intentaba guardar:
     ```dart
     await prefs.setString("token", data["userId"].toString());
     ```
     Dado que `data["userId"]` era `null`, llamar a `.toString()` o guardar un valor nulo provocaba una excepción no controlada (`NoSuchMethodError`) que rompía el flujo de registro o corrompía la sesión.
   - **Solución**: Se actualizó el backend para insertar el usuario y devolver `userId: result.insertId`, `nombre` y `email`. En Flutter se agregó una validación defensiva (`if (data["userId"] != null)`) antes de persistir la sesión.

2. **Falta de verificación de correos duplicados**:
   - **Error**: El backend intentaba realizar un `INSERT INTO usuarios ...` directo sin verificar previamente si el correo ya existía. Si la base de datos tenía una restricción `UNIQUE` en el campo `email`, la consulta fallaba con un error SQL no controlado; si no la tenía, permitía registrar múltiples cuentas con el mismo correo.
   - **Solución**: Se agregó una consulta previa `SELECT id FROM usuarios WHERE LOWER(email) = ?` en `index.js`, respondiendo con código HTTP `409 Conflict` y un mensaje claro para el usuario.

3. **Falta de bloques `try / catch` en peticiones HTTP**:
   - **Error**: En `registro.dart` y `login.dart`, las llamadas `http.post(...)` no estaban envueltas en un bloque `try / catch`. Si el servidor estaba apagado, la red fallaba o la IP no respondía, la aplicación sufría un cierre forzoso o error no controlado (`SocketException`, `TimeoutException`).
   - **Solución**: Se envolvieron todas las llamadas en bloques `try / catch` con un tiempo de espera de 10 segundos (`timeout`), mostrando alertas amigables tipo SnackBar flotante en caso de fallo de conexión.

4. **Ausencia de validaciones en el backend**:
   - **Error**: Si un cliente enviaba campos vacíos o nulos, `bcrypt.hash(password)` arrojaba una excepción fatal que detenía la ejecución.
   - **Solución**: Se agregaron validaciones de presencia de datos, formato de correo con expresión regular y longitud mínima de contraseña en el servidor antes de invocar bcrypt.

---

### B. Sistema de Login (Backend y Frontend)

1. **Falta de validación y control de errores en el servidor**:
   - **Error**: `index.js` no validaba si `email` o `password` venían vacíos y no capturaba errores asíncronos (`try / catch`). Si la base de datos se desconectaba, el servidor quedaba congelado sin responder.
   - **Solución**: Se implementó manejo completo de excepciones con respuestas estructuradas en formato JSON y códigos de estado HTTP estándar (`400 Bad Request`, `401 Unauthorized`, `500 Internal Server Error`).

2. **Manejo incompleto de sesión en el cliente**:
   - **Error**: En `login.dart`, únicamente se guardaba el `userId` en la clave `"token"`. Los datos del usuario (como `nombre` y `email`) no se guardaban, por lo que las pantallas de Inicio y Perfil mostraban datos quemados/estáticos (`"Jesus"`).
   - **Solución**: Se guardan ahora de manera persistente `token`, `nombre` y `email` en `SharedPreferences`, permitiendo que toda la aplicación conozca el usuario autenticado.

3. **Falta de feedback visual de carga**:
   - **Error**: Al presionar "Ingresar" o "Crear cuenta", no existía indicador de progreso. El usuario podía presionar el botón repetidamente generando peticiones concurrentes duplicadas.
   - **Solución**: Se implementó el estado reactivo `_isLoading` que inhabilita los botones y muestra un spinner `CircularProgressIndicator` mientras la petición está en curso.

4. **Imposibilidad de ver la contraseña**:
   - **Error**: Los campos de contraseña estaban bloqueados como `obscureText: true` sin la opción de revelar el texto para verificar lo escrito.
   - **Solución**: Se integró un botón interactivo de sufijo (icono de ojo) para alternar la visibilidad de la contraseña.

5. **Flujo de sesión rota en `main.dart`**:
   - **Error**: En `main.dart`, se leía el token en `main()`, pero la propiedad `initialRoute` estaba fijada en `"/login"`.
   - **Solución**: Se actualizó `initialRoute: (token != null && token.isNotEmpty) ? "/index" : "/login"` para mantener la sesión abierta cuando el usuario ya ha iniciado sesión.

---

### C. Red y Conectividad

1. **Direcciones IP fijas y dispersas en el código**:
   - **Error**: Las rutas `http://192.168.56.1:3000/...` estaban escritas de forma manual y dispersa en múltiples archivos (`login.dart`, `registro.dart`, `index.dart`). Si la máquina cambiaba de red o se usaba un emulador Android (que requiere `10.0.2.2`), había que editar cada archivo individualmente.
   - **Solución**: Se creó el archivo centralizado `lib/flutter/services/api_config.dart`. Modificando una sola línea se actualiza toda la app.

---

## 2. 🎨 Rediseño Integral de las Secciones (UI / UX)

Antes del rediseño, la aplicación presentaba estilos discordantes: la AppBar general era verde, el login era rojo brillante, la barra de navegación tenía fondo rojo con iconos azules, el perfil usaba negro y las listas no tenían márgenes ni estética moderna.

### A. Nueva Identidad Visual y Tema Global (`main.dart`)
- **Paleta de Colores**: Se adoptó un estilo moderno y fresco basado en verde esmeralda (`#10B981`) y verde oscuro (`#059669`), fondo suave neutro (`#F8FAFC`) y tipografía limpia color pizarra oscura (`#0F172A`).
- **Material 3**: Activado por defecto con bordes redondeados consistentes (`14px` a `20px`), elevación suave y sombras difusas (`boxShadow` con opacidad sutil).

### B. Pantalla de Inicio de Sesión (`login.dart`)
- Encabezado con icono circular estilizado de la marca.
- Tarjeta de formulario flotante con bordes redondeados y sombra suave.
- Validación reactiva de campos (`Form` con `GlobalKey<FormState>`).
- Botón de envío con indicador de carga integrado y botón estilizado para registrarse.

### C. Pantalla de Registro (`registro.dart`)
- Formulario completo con validación de:
  - **Nombre**: Mínimo 3 caracteres alfabéticos.
  - **Email**: Validación estricta mediante Regex.
  - **Contraseña**: Validación de 8+ caracteres, mayúscula, número y símbolo especial.
  - **Confirmación de contraseña**: Verificación de coincidencia en tiempo real.
- Botones de visibilidad para ambos campos de contraseña.

### D. Pantalla Principal (`index.dart`)
- **Saludo personalizado dinámico**: Muestra el nombre real del usuario autenticado obtenido de la sesión.
- **Barra de búsqueda visual**: Permite navegar directamente a la sección de puestos.
- **Carruseles horizontales rediseñados**:
  - Tarjetas de comida con bordes redondeados (`18px`).
  - Badge de rating flotante con estrella dorada.
  - Indicador de categoría y distancia con iconos limpios.
  - Soporte para placeholders e imágenes que fallen.
  - Datos de muestra de respaldo automáticos en caso de que la base de datos o el backend no estén iniciados, evitando pantallas en blanco o con error rojo.
- **Navegación fluida**: Integración con `IndexedStack` para preservar el estado entre pestañas.

### E. Barra de Navegación Inferior (`bottonbar.dart`)
- Se eliminó el fondo rojo con iconos azules discordantes.
- Rediseñada con fondo blanco limpio, sombra sutil superior, iconos con estados activo/inactivo diferenciados y color esmeralda de selección.
- Soporta las 4 pestañas: Inicio, Puestos, Mapa y Perfil.

### F. Pantalla de Perfil (`perfil.dart`)
- Header con avatar circular, badge de edición y datos reales del usuario (`nombre`, `email`, estado activo).
- Opciones agrupadas por categorías (Cuenta y Seguridad, Preferencias) con iconos identificativos en tonalidades suaves.
- **Botón funcional de "Cerrar Sesión"**: Despliega un diálogo de confirmación, limpia el almacenamiento local (`SharedPreferences.clear()`) y redirige al usuario a la pantalla de login.

### G. Pantallas de Puestos, Secciones y Mapa (`puestos.dart`, `puestol.dart`, `sectionpage.dart`, `maps.dart`)
- Tarjetas verticales con iconos, dirección, badges de categoría y rating.
- Manejo seguro de llamadas a APIs externas (Foursquare / Yelp) con respaldo local cuando las claves de prueba no están disponibles o su cuota ha expirado.
- Barra de búsqueda interactiva con filtrado en tiempo real.

### H. Nueva Sección de Pago y Cartera (`cartera.dart`)
- **Saldo Disponible**: Visualización del balance del monedero digital "3 MILLAS" con botón interactivo para **Recargar Saldo** (chips de selección rápida $50, $100, $200, $500 o monto manual) y botón de transferencia.
- **Gestor de Tarjetas Bancarias**: Renderizado visual de tarjetas de crédito/débito con gradientes, chip, número ofuscado, fecha de expiración y badge de tarjeta principal.
- **Formulario para Agregar Tarjetas**: Modal interactivo para dar de alta nuevas tarjetas con validación de titular, número, vencimiento (MM/AA) y CVV.
- **Otros Métodos de Pago**: Soporte para Pago en Efectivo al entregar y transferencias SPEI / CoDi.
- **Historial de Movimientos**: Registro cronológico de compras y recargas con montos diferenciados por color (verde/rojo) e iconos según el tipo de consumo.
- **Acceso Directo**: Accesible desde el botón de billetera en el encabezado del Inicio (`index.dart`), desde la opción "Métodos de pago / Cartera" en el Perfil (`perfil.dart`) y mediante la ruta nombrada `/cartera`.

---

## 3. 🚀 Guía de Configuración y Ejecución

### A. Configuración de la IP del Backend
Abre el archivo `flutter_application_1/lib/flutter/services/api_config.dart` y ajusta `baseUrl`:
- Si ejecutas en un **emulador de Android**: `"http://10.0.2.2:3000"`
- Si ejecutas en un **dispositivo físico por Wi-Fi**: `"http://<TU_IP_LOCAL>:3000"` (ej. `"http://192.168.1.15:3000"`)
- Si ejecutas en **Flutter Web o Escritorio**: `"http://localhost:3000"`

### B. Iniciar el Servidor Backend
En la raíz del proyecto ejecuta:
```bash
node index.js
```

### C. Iniciar la Aplicación Flutter
Entra a la carpeta del proyecto de Flutter y ejecuta:
```bash
cd flutter_application_1
flutter run
```


---

## 4. 🔌 Correcciones en la Conexión y Nueva API de Puestos

### A. Correcciones en la Conexión (Backend y Base de Datos)
1. **Falta de resiliencia y configuración en `db/conection.js`**:
   - **Error**: El pool de MySQL carecía de parámetros de control de concurrencia (`waitForConnections`, `connectionLimit`, `enableKeepAlive`) y no permitía configurar credenciales mediante variables de entorno (`process.env.DB_HOST`, `process.env.DB_USER`, `process.env.DB_PASSWORD`, `process.env.DB_NAME`, `process.env.DB_PORT`).
   - **Solución**: Se reestructuró `db/conection.js` con un pool robusto y parámetros configurables.
2. **Arranque a ciegas sin verificar la conexión**:
   - **Error**: El servidor Express iniciaba el puerto HTTP sin verificar si la base de datos MySQL estaba activa, fallando recién cuando un cliente hacía una petición.
   - **Solución**: Se implementó la función `testConnection()` que se ejecuta automáticamente en el arranque de `index.js`, verificando conectividad, arrojando diagnósticos claros y creando las tablas faltantes.
3. **Endpoint de Salud y Diagnóstico (`/health`)**:
   - Se añadió la ruta `GET /health` (y `GET /`) para probar en tiempo real el estado de conexión del servidor y la base de datos MySQL.
4. **IP de red incorrecta en Flutter (`api_config.dart`)**:
   - **Error**: La aplicación Flutter tenía configurada la IP estática `192.168.56.1` (adaptador virtual inactivo), provocando fallos de conexión en dispositivos reales.
   - **Solución**: Se actualizó a la IP local activa `192.168.68.111` y el backend ahora imprime en consola todas las IPs disponibles de la máquina al iniciar.
5. **Compatibilidad de importación (`connection.js`)**:
   - Se creó `db/connection.js` como puente hacia `db/conection.js` para evitar errores si se escribe con una o dos 'n'.

### B. API para Agregar y Consultar Puestos
1. **Tabla `puestos` en MySQL**:
   - Se diseñó y creó automáticamente la tabla `puestos` con los campos:
     - `id`: INT AUTO_INCREMENT PRIMARY KEY
     - `nombre`: VARCHAR(150) NOT NULL
     - `categoria`: VARCHAR(100) NOT NULL
     - `direccion`: VARCHAR(255)
     - `telefono`: VARCHAR(50)
     - `imagen`: VARCHAR(255)
     - `rating`: DECIMAL(3,1)
     - `distancia`: VARCHAR(50)
     - `lat`, `lng`: Coordenadas opcionales
     - `horario`: VARCHAR(100)
     - `url`: VARCHAR(255)
     - `seccion`: VARCHAR(50)
     - `fecha_creacion`: TIMESTAMP
2. **Endpoints Desarrollados**:
   - `POST /puestos` (y `/api/puestos`): Permite registrar un nuevo puesto con validaciones de campos obligatorios (`nombre`, `categoria`) y valores por defecto higienizados. Retorna código HTTP `201 Created`.
   - `GET /puestos` (y `/api/puestos`): Lista todos los puestos con soporte de filtros por término de búsqueda (`?q=`) y por categoría (`?categoria=`).
   - `GET /puestos/:id`: Retorna la información de un puesto específico.
   - `PUT /puestos/:id`: Permite actualizar los datos de un puesto existente.
   - `DELETE /puestos/:id`: Permite eliminar un puesto por su ID.
   - `POST /lugares`: Añadido para compatibilidad con la tabla previa `lugares`.

### C. Integración y Corrección en Frontend (`puestos.dart` y `puestol.dart`)
1. **Consumo de la API Backend**:
   - En lugar de depender de servicios de terceros con cuotas expiradas, `_fetchPuestos()` consume directamente `ApiConfig.puestosUrl` (`/puestos`) de nuestro servidor, manteniendo datos de respaldo locales si el backend no está disponible.
2. **Interfaz para Agregar Puestos**:
   - Se integró un **FloatingActionButton** y botón en la barra superior que despliega un modal interactivo (`showModalBottomSheet`) con formulario validado.
   - Incluye chips para selección rápida de categoría (Taquería, Hamburguesas, Cafetería, Pizzería, Tortas, etc.).
   - Envía la petición `POST` al backend con indicador de carga y feedback visual mediante `SnackBar`.
3. **Corrección de Sintaxis en `puestos.dart`**:
   - Se corrigieron llamadas erróneas como `ElevatedButton.styleKey` y `RoundedRectangle.circular` cambiándolas a la sintaxis estándar de Flutter `ElevatedButton.styleFrom` y `RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))`.
   - Se resolvieron advertencias de `use_build_context_synchronously` y miembros deprecados (`withOpacity` sustituido por `withValues`).

---

## 5. 💳 Integración de Pagos con Tarjeta de Mercado Pago y Guía de Registro

### A. Resumen de lo Implementado en el Sistema

#### 1. Backend (Node.js & Express - `index.js` y `db/conection.js`)
- **SDK Oficial de Mercado Pago**: Se instaló y configuró la versión más reciente del SDK (`mercadopago` v3) utilizando `MercadoPagoConfig`, `Payment` y `Preference`.
- **Nueva Tabla en MySQL (`pagos_mercadopago`)**:
  Almacena automáticamente el historial de transacciones con los siguientes campos:
  - `id`: Identificador interno único.
  - `usuario_id`: Relación con la tabla `usuarios`.
  - `mp_payment_id`: Identificador oficial retornado por Mercado Pago (ej. `1234567890` o folio de simulación).
  - `monto`: Importe en pesos mexicanos (`DECIMAL(10,2)`).
  - `moneda`: `MXN`.
  - `metodo_pago`: `tarjeta` / `credit_card`.
  - `tipo_tarjeta`: Franquicia detectada (`visa`, `master`, `amex`).
  - `ultimos_cuatro`: Últimos 4 dígitos para referencia segura del usuario.
  - `titular`: Nombre impreso en la tarjeta.
  - `estado`: `approved`, `in_process`, `rejected`.
  - `detalle_estado`: Código descriptivo (`accredited`, `cc_rejected_insufficient_amount`, etc.).
  - `descripcion`: Concepto del cobro (ej. "Recarga de Cartera 3 MILLAS").
  - `fecha_creacion`: Marca de tiempo automática.
- **Columna `saldo` en Tabla `usuarios`**:
  Se agregó la columna `saldo DECIMAL(10,2) DEFAULT 450.00` en la tabla de usuarios para sincronizar de manera persistente las recargas y compras.
- **Endpoints de Pagos Desarrollados**:
  1. `POST /api/pagos/procesar-tarjeta`:
     - Tokeniza la tarjeta de crédito o débito a través de la API segura de Mercado Pago (`/v1/card_tokens`).
     - Ejecuta la creación del pago con `Payment.create()`.
     - Si el pago es aprobado (`approved`), registra el folio en `pagos_mercadopago`, incrementa el `saldo` del usuario en la base de datos y retorna el nuevo saldo.
     - Si es rechazado por el banco, traduce el motivo técnico a un mensaje claro en español para el usuario (fondos insuficientes, CVV erróneo, tarjeta bloqueada, etc.).
     - Incluye modo de simulación y tolerancia a fallos cuando se opera con llaves de prueba o desarrollo.
  2. `POST /api/pagos/crear-preferencia`:
     - Genera una preferencia de pago para **Checkout Pro**, permitiendo al usuario pagar en la pasarela web oficial de Mercado Pago.
  3. `GET /api/pagos/config`:
     - Proporciona el estado de configuración de Mercado Pago (público, entorno sandbox/producción, moneda).
  4. `GET /api/pagos/historial/:userId`:
     - Consulta el historial cronológico de pagos y recargas del usuario desde MySQL.
  5. `GET /api/usuarios/:id/saldo`:
     - Retorna el saldo real actualizado del monedero del usuario.
  6. `POST /api/pagos/webhook`:
     - Recibe notificaciones asíncronas (IPN) de Mercado Pago cuando una transacción cambia de estado.
  7. `GET /api/pagos/retorno`:
     - Interfaz web amigable de confirmación para redirecciones de Checkout Pro.

#### 2. Frontend (Flutter - `cartera.dart` y `api_config.dart`)
- **Centralización en `api_config.dart`**:
  Nuevas constantes añadidas: `procesarPagoTarjetaUrl`, `crearPreferenciaUrl`, `pagosHistorialUrl`, `pagosConfigUrl` y `usuarioSaldoUrl`.
- **Carga y Sincronización Automática**:
  Al abrir la pantalla de Cartera (`cartera.dart`), la app consulta el saldo real y el historial de pagos desde el servidor Node.js/MySQL según el usuario conectado en `SharedPreferences`.
- **Flujo de Pago y Recarga Directo**:
  - Modal interactivo con selección de montos rápidos ($50, $100, $200, $500 o personalizado).
  - Selección de la tarjeta a debitar.
  - Indicador de progreso (`CircularProgressIndicator`) durante la comunicación con el banco.
  - Diálogo modal de confirmación con diseño bancario moderno, badge de verificación, monto, folio de pago e icono de éxito.
- **Soporte para Checkout Pro**:
  Botón para abrir la pasarela web oficial de Mercado Pago mediante `url_launcher`.
- **Formulario Inteligente de Tarjetas**:
  - Detección automática de franquicia (Visa, Mastercard, American Express) con cambio dinámico de estilo y gradiente.
  - Validación de 16 dígitos, fecha de vencimiento (`MM/AA`) y código de seguridad (`CVV`).

---

### B. 📝 ¿Qué Debes Agregar al Registrarte en Mercado Pago? (Guía Paso a Paso)

Para activar cobros reales o pruebas oficiales con tu propia cuenta de Mercado Pago, sigue los siguientes pasos:

#### Paso 1: Crear o Iniciar Sesión en tu Cuenta de Mercado Pago
1. Ingresa a [https://www.mercadopago.com.mx](https://www.mercadopago.com.mx) (o el dominio correspondiente a tu país).
2. Si aún no tienes cuenta, crea una cuenta personal o de empresa (para producción se recomienda cuenta de negocio).

#### Paso 2: Ingresar a la Consola de Desarrolladores (Mercado Pago Developers)
1. Entra a [https://www.mercadopago.com/developers/panel](https://www.mercadopago.com/developers/panel).
2. Inicia sesión con tus credenciales de Mercado Pago.

#### Paso 3: Crear tu Aplicación en el Panel
1. En el panel principal, haz clic en el botón azul **"Crear aplicación"**.
2. Completa los siguientes datos:
   - **Nombre de la aplicación**: `3 Millas Pagos` (o el nombre de tu proyecto).
   - **Tipo de solución de pago**: Selecciona **"Pagos en línea"**.
   - **¿Qué producto estás integrando?**: Marca **"Checkout Transparente / API de pagos"** y **"Checkout Pro"**.
   - **¿Estás usando una plataforma de e-commerce?**: Selecciona **"No"** (desarrollo a medida / API propia).
3. Acepta los Términos y Condiciones y haz clic en **"Crear aplicación"**.

#### Paso 4: Obtener tus Credenciales (Test y Producción)
Una vez creada la aplicación, en el menú lateral izquierdo verás la sección **Credenciales**:

1. **Credenciales de Prueba (Sandbox)**:
   - **Public Key**: Inicia con `TEST-` (ej. `TEST-c3b8...`).
   - **Access Token**: Inicia con `TEST-` (ej. `TEST-7279...`).
   - *Uso*: Sirve para simular compras y transacciones sin debitar dinero real.
2. **Credenciales de Producción**:
   - **Public Key**: Inicia con `APP_USR-` (ej. `APP_USR-f41a...`).
   - **Access Token**: Inicia con `APP_USR-` (ej. `APP_USR-8910...`).
   - *Uso*: Para procesar cobros reales con dinero real a tarjetas de clientes.

#### Paso 5: Agregar las Credenciales a tu Proyecto
Tienes dos formas sencillas de colocarlas en tu backend:

**Opción A: Mediante archivo `.env` o variables de entorno (Recomendada)**
Crea un archivo `.env` en la raíz del proyecto (`C:\Users\jesus\Documents\proyecto\.env`):
```env
MERCADOPAGO_ACCESS_TOKEN=TEST-tu-access-token-aqui
MERCADOPAGO_PUBLIC_KEY=TEST-tu-public-key-aqui
```

**Opción B: Directamente en `index.js`**
En las líneas 18 y 19 de `index.js`, sustituye las cadenas por tus credenciales:
```javascript
const MP_ACCESS_TOKEN = process.env.MERCADOPAGO_ACCESS_TOKEN || "TU_ACCESS_TOKEN_AQUI";
const MP_PUBLIC_KEY = process.env.MERCADOPAGO_PUBLIC_KEY || "TU_PUBLIC_KEY_AQUI";
```

#### Paso 6: Tarjetas de Prueba Oficiales de Mercado Pago (Para Sandbox)
Para probar que el cobro funciona correctamente sin gastar dinero real, utiliza las tarjetas oficiales de prueba de Mercado Pago:

| Resultado Esperado | Número de Tarjeta | Titular | Fecha de Vencimiento | CVV |
| :--- | :--- | :--- | :--- | :--- |
| **Pago Aprobado (Visa)** | `4242 4242 4242 4242` | `APRO` | Cualquier fecha futura (ej. `12/28`) | `123` |
| **Pago Aprobado (Mastercard)**| `5500 0055 5555 8812` | `APRO` | Cualquier fecha futura (ej. `11/27`) | `456` |
| **Fondos Insuficientes (Rechazo)** | `4000 0000 0000 0002` | `FUND` | Cualquier fecha futura | `123` |
| **Código de Seguridad Inválido** | `4000 0000 0000 0003` | `SECU` | Cualquier fecha futura | `999` |

#### Paso 7: Requisitos que te Solicitará Mercado Pago para Activar Producción
Cuando desees recibir cobros reales de tarjetas y retirar el dinero a tu cuenta bancaria, Mercado Pago te solicitará en la sección **"Homologación de cuenta / Activar credenciales de producción"**:

1. **Datos de Identificación Personal / Fiscal**:
   - **RFC**: Registro Federal de Contribuyentes (con homoclave).
   - **CURP**: Clave Única de Registro de Población.
   - **Régimen Fiscal**: Por ejemplo, RESICO, Sueldos y Salarios, o Persona Física con Actividad Empresarial.
   - **Comprobante de Domicilio**: No mayor a 3 meses (luz, agua, teléfono o estado de cuenta bancario).
   - **Identificación Oficial**: Fotografía de frente y reverso de tu INE o Pasaporte vigente.
2. **Datos Bancarios para Liquidación**:
   - **CLABE Interbancaria (18 dígitos)**: La cuenta bancaria de débito a tu nombre donde Mercado Pago te depositará el dinero recolectado de tus ventas.
   - **Banco Emisor**: (ej. BBVA, Santander, Banorte, Nu, etc.).
3. **Información del Negocio**:
   - **Nombre comercial**: `3 Millas`.
   - **Giro comercial**: Restaurante / Alimentos y Bebidas / Venta de Comida.
   - **Términos y Condiciones y Política de Privacidad**: Mercado Pago exige tener publicados términos donde indiques tiempos de entrega y políticas de reembolso.

#### Paso 8: Configurar Notificaciones Webhook (IPN)
Para que Mercado Pago le avise automáticamente a tu servidor cuando un pago diferido sea aprobado:
1. En Mercado Pago Developers, entra a tu aplicación -> **Webhooks**.
2. En **URL de producción**, escribe la URL pública de tu servidor (ej. usando un dominio o servicio como ngrok / cloudflare):
   ```
   https://tu-servidor.com/api/pagos/webhook
   ```
3. En **Eventos**, marca la casilla **"Pagos (payments)"**.
4. Haz clic en **Guardar**. Tu backend ya tiene implementada la ruta `POST /api/pagos/webhook` para procesar estas alertas automáticamente.
