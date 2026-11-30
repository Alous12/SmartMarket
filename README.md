# SmartMarket

SmartMarket mantiene Flutter, Express y Python en proyectos separados. Flutter
está organizado por funcionalidades; el backend y los servicios de IA tienen
carpetas base para crecer sin mezclar sus dependencias ni responsabilidades.

## Arquitectura

```text
lib/
  app/                       # Arranque, router y configuración de Flutter
  core/                      # Componentes y utilidades compartidas
  features/                  # Código agrupado por funcionalidad
    store_navigation/
      data/                  # GLB, persistencia e implementaciones
      domain/                # Entidades y contratos de repositorio
      presentation/          # Estado, pantallas y widgets
    auth/ products/ ...       # Espacio para funcionalidades futuras
backend/
  src/
    routes/                  # Declaración y montaje de rutas HTTP
    controllers/             # Adaptación HTTP: petición/respuesta
    services/                # Casos de uso y coordinación de lógica
    repositories/            # Acceso a datos y proveedores externos
    models/                  # Modelos del backend
    database/                # Conexión MySQL y esquema SQL
    middlewares/              # Middleware de Express
    config/                  # Configuración del servidor
    app.ts server.ts          # Creación e inicio de Express
ai/
  models/                    # Modelos Python
  services/                  # Servicios Python de IA
Modelos_3D/
  supermercado_natural.blend     # Supermercado Natural (editable; no va en el APK)
  supermercado_1.glb             # Exportación de supermercado_natural.blend
  SmartMarket_mapa3D_2.blend     # SmartMarket Piloto, con productos editables
  supermercado_2.glb             # Exportación de SmartMarket_mapa3D_2.blend
  texturas/                      # Atlas horneado que usa el mapa piloto
  scripts/                       # Generador de cajas, etiquetas y nodos del piloto
```

La comunicación prevista es **Flutter → Express → MySQL / AI**. Flutter consume
la API HTTP; Express valida y coordina las peticiones mediante sus capas, y los
servicios del backend son el punto de integración con MySQL y los servicios
Python de `ai/`.

En Flutter, cada funcionalidad mantiene sus propias capas: `presentation`
muestra la interfaz, `domain` contiene reglas y contratos, y `data` implementa
el acceso a datos. `app/` conecta la aplicación y `core/` contiene elementos
realmente compartidos.

### Flujo de las solicitudes

```mermaid
flowchart LR
  U[Usuario] --> F[App Flutter]
  F -->|HTTP: /api/auth y /api/users| R[Rutas Express]
  R --> C[Controladores]
  C --> S[Servicios]
  S --> Repo[Repositorios]
  Repo -->|Consultas SQL| DB[(MySQL)]
  DB --> Repo
  Repo --> S
  S --> C
  C -->|Respuesta JSON| F
  F -->|Guarda el token de sesión| T[(Almacenamiento local)]
```

## Backend

Desde `backend/`, instala dependencias con `npm install`, copia `.env.example`
a `.env` y configura `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD` y `DB_NAME`;
el backend arma la conexión a MySQL con esos valores. `DB_PORT` usa 3306 por
defecto. El puerto HTTP se configura con `PORT` (3000 por defecto). Ejecuta el
servidor de desarrollo con `npm run dev` o compílalo con `npm run build`. El
esquema de la tabla está en `backend/src/database/schema.sql`.

Configura `PASSWORD_HASH_KEY` y `AUTH_TOKEN_SECRET` con valores aleatorios,
privados y distintos de al menos 32 bytes. Las contraseñas se procesan con
HMAC-SHA-256 usando `PASSWORD_HASH_KEY` y después con bcrypt (coste 12); ni la
contraseña ni el HMAC se almacenan. Mantén ambas claves privadas y estables:
cambiar la clave de hash impide verificar las contraseñas registradas y cambiar
la clave de token invalida las sesiones activas.

### Inicializar en Windows

Abre PowerShell en la raíz del repositorio. Asegúrate de tener Node.js, MySQL y
Flutter instalados, e inicia el servicio de MySQL. En la primera configuración,
crea la base de datos e importa el esquema (estos comandos solicitan la
contraseña de MySQL):

```powershell
mysql -h 127.0.0.1 -P 3306 -u root -p -e "CREATE DATABASE IF NOT EXISTS smartmarket;"
cmd /c "mysql -h 127.0.0.1 -P 3306 -u root -p smartmarket < backend\src\database\schema.sql"
```

Prepara el archivo de configuración del backend. Edita `.env` para que coincida
con tu instalación de MySQL y reemplaza las dos claves de ejemplo por valores
aleatorios, privados y distintos:

```powershell
if (-not (Test-Path .\backend\.env)) { Copy-Item .\backend\.env.example .\backend\.env }
notepad .\backend\.env
Set-Location .\backend
npm ci
npm run dev
```

Deja esa terminal abierta mientras usas la app. En una segunda terminal de
PowerShell, desde la raíz del repositorio, instala las dependencias de Flutter y
elige un emulador Android disponible:

```powershell
flutter doctor
flutter pub get
flutter devices
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:3000/api
```

Sustituye `emulator-5554` por el ID mostrado por `flutter devices`. Para un
teléfono Android conectado a la misma red Wi-Fi que la computadora, usa la IP
local de Windows en lugar de `10.0.2.2`, permite el puerto `3000` en el firewall
y ejecuta:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:3000/api
```

Reemplaza `192.168.1.20` por la IP de la computadora que ejecuta el backend.

### Autenticación

La app inicia en la pantalla de login y guarda el token en el almacenamiento
local del dispositivo. El token contiene la identidad mínima (`username` y
`role`) además de los tiempos técnicos de emisión y expiración; no incluye
correo, contraseña ni otros datos del usuario. Las sesiones vencen a las ocho
horas.

| Método | Ruta | Descripción |
| --- | --- | --- |
| `POST` | `/api/auth/login` | Iniciar sesión con `email` y `password` |
| `GET` | `/api/auth/me` | Validar el token `Bearer` y devolver `username` y `role` |

### API de usuarios

La API valida los datos, usa consultas parametrizadas y nunca devuelve
`password_hash`. Los roles admitidos son `user` y `admin`. Al crear usuarios,
el rol inicial es `user`; la API no permite asignar ni cambiar roles porque
todavía no hay autenticación/autorización para proteger esas operaciones.
Mientras no haya autorización, crea o promueve el administrador directamente
en MySQL usando una cuenta administrativa.

| Método | Ruta | Descripción |
| --- | --- | --- |
| `POST` | `/api/users` | Crear usuario (`name`, `last_name`, `email`, `password`) |
| `GET` | `/api/users` | Listar usuarios (requiere rol `admin`) |
| `GET` | `/api/users/:userId` | Consultar usuario (requiere rol `admin`) |
| `PATCH` | `/api/users/:userId` | Actualizar usuario (requiere rol `admin`) |
| `DELETE` | `/api/users/:userId` | Desactivar usuario (requiere rol `admin`) |

La app permite crear una cuenta desde su pantalla de registro. El panel de
usuarios está reservado a trabajadores. El registro es público y siempre crea
usuarios con rol `user`; la API no permite asignar ni cambiar roles.

### API de productos y roles

`user` es el rol de cliente y `admin` el rol de trabajador. Las rutas de gestión
validan el JWT `Bearer` en el servidor; ocultar botones o redirigir en Flutter
no sustituye esta autorización. El trabajador puede operar en cualquiera de
las sucursales activas, ya que las cuentas todavía no están vinculadas a una
sucursal. La gestión de usuarios solo muestra cuentas `user`; los endpoints
no permiten consultar, editar ni desactivar cuentas `admin`.

| Método | Ruta | Descripción |
| --- | --- | --- |
| `GET` | `/api/products` | Listar productos y ubicaciones (requiere autenticación; `branch_id` es opcional) |
| `GET` | `/api/products/options` | Obtener categorías y secciones activas (requiere rol `admin`) |
| `POST` | `/api/products` | Crear producto, inventario inicial y ubicación (requiere rol `admin`) |
| `PATCH` | `/api/products/:productId/location` | Cambiar ubicación del producto (requiere rol `admin`; no actualiza `shelf_slots`, usar `slots/move`) |
| `PATCH` | `/api/products/:productId` | Editar `name`, `price` y/o `stock_quantity` en la sucursal del admin |
| `DELETE` | `/api/products/:productId` | Quitar el producto de la sucursal del admin y liberar su espacio |
| `GET` | `/api/products/slots` | Espacios de estantería de la sucursal y producto que ocupa cada uno (`branch_id` solo para no admin) |
| `POST` | `/api/products/slots/move` | `{from_slot, to_slot}`: mueve el producto a un espacio libre o intercambia con el ocupante (admin) |
| `POST` | `/api/products/slots/:slotCode/product` | Crea un producto nuevo en un espacio libre (`name`, `price`, `category_id`, `stock_quantity`; admin) |

El admin solo gestiona la sucursal de `users.branch_id`. En la app, **Editar tienda** (menú del mapa)
muestra un avatar que camina hasta la caja tocada para recoger, mover, intercambiar, editar o quitar
productos, y ocupar espacios libres (verdes); cada cambio se guarda en la BD vía estos endpoints.

Flutter envía a clientes al mapa del supermercado y a trabajadores al panel
con las pestañas de agregar productos y cambiar su ubicación. La pestaña de
agregar productos queda como espacio reservado para una implementación futura;
el endpoint de creación permanece disponible y protegido en el backend.
La pantalla de gestión de usuarios está restringida al rol `admin`.

### API del asistente y lista de ingredientes

Todas las rutas requieren el token `Bearer`, y cada usuario solo accede a sus
propias peticiones. La petición puede incluir la sucursal seleccionada
(`branch_id`). La migración `seed_branches_ingredients` crea las dos sucursales
piloto (Supermercado Natural y SmartMarket Piloto) y el catálogo de ingredientes
genéricos.

| Método | Ruta | Descripción |
| --- | --- | --- |
| `POST` | `/api/assistant/requests` | Enviar la petición (`prompt`, `branch_id` opcional) e iniciar su análisis con IA |
| `GET` | `/api/assistant/requests` | Historial de recetas del usuario, una entrada por receta |
| `GET` | `/api/assistant/requests/:requestId` | Consultar el estado, la receta identificada (`recipe_name`), el mensaje (`response_message`) y los `ingredients` |
| `PUT` | `/api/assistant/requests/:requestId/ingredients` | Generar la lista a partir de los ingredientes identificados |
| `GET` | `/api/assistant/requests/:requestId/ingredients` | Consultar la lista generada |
| `GET` | `/api/assistant/requests/:requestId/ingredients/availability` | Comparar la lista con el inventario y obtener las rutas de compra |
| `PUT` | `/api/assistant/requests/:requestId/ingredients/:itemId/product` | Seleccionar un producto disponible para el ingrediente y la sucursal |
| `GET` | `/api/assistant/models` | Listar proveedores configurados para elegir en el asistente |

El `PUT` recibe la salida del paso de identificación,
`{"ingredients": [{"name": "Tomate", "quantity": 3, "unit": "u"}]}`, donde
`quantity` y `unit` son opcionales y `unit` requiere `quantity`. El backend
normaliza los nombres (sin mayúsculas, tildes ni espacios repetidos) y fusiona
los repetidos. Suma las cantidades solo si todas tienen la misma unidad; si no,
la cantidad queda en `null`. Cada elemento se relaciona con `ingredients`:
`ingredient_id` es `null` si el ingrediente no está en el catálogo. La lista se
guarda en `shopping_lists` y `shopping_list_items` con la sucursal de la
petición. Repetir el `PUT` reemplaza los elementos y conserva el mismo
`list_id`. Este endpoint permite cargar la lista a mano; el análisis con IA usa
el mismo servicio (`generateIngredientList`).
La consulta de disponibilidad compara cada ingrediente del catálogo con los
productos activos asociados que tienen inventario positivo. Cada elemento
incluye:

- `availability` (`AVAILABLE`, `UNAVAILABLE` o `NOT_IN_CATALOG`): estado en la
  sucursal de la petición. También queda guardado en
  `shopping_list_items.availability` para informar al usuario lo que falta.
- `available_products`: productos de esa sucursal, con existencias y ubicación
  (`section_name`, `shelf`).
- `other_branches`: otras sucursales que sí tienen el ingrediente.
- `substitutes`: producto similar en cada sucursal donde falta, según la tabla
  `ingredient_substitutes` (se usa la primera alternativa con stock por
  `priority`).
- `product_options`: productos originales y sustitutos de todas las sucursales
  activas con stock y ubicación, incluyendo precio y selección actual.
- `invalid_selected_branches`: sucursales donde una selección anterior ya no
  es válida. No se reemplaza silenciosamente en la ruta.

Para elegir un producto, envía al nuevo `PUT` el cuerpo
`{"branch_id": 1, "product_id": 123}`. El servidor comprueba que la lista
pertenezca al usuario y que el producto siga activo, relacionado con el
ingrediente o un sustituto y disponible en esa sucursal. Si ya no es válido,
responde `409`; si la selección es válida, devuelve la disponibilidad y rutas
actualizadas. Volver a enviar la misma elección no genera otra señal.

Las elecciones se registran por usuario en `assistant_choice_events` y las
selecciones actuales en `assistant_product_choices`. Con al menos tres
elecciones comparables, si al menos el 70 % son del precio de venta más bajo,
se prioriza el precio dentro de productos del mismo ingrediente y unidad. Un
producto elegido en tres elementos diferentes también se prioriza. Estos son
indicadores internos, no restricciones absolutas. Si un ingrediente o sustituto
se elige en al menos el 70 % de tres o más elecciones para un ingrediente de
la receta, se prioriza para ese ingrediente. Las preferencias explícitas en
`user_preferences` tienen prioridad. El precio de venta no implica que el producto sea más barato por
cantidad: el catálogo aún no tiene datos suficientes para compararlo. Tampoco
hay atributos verificados de dieta, por lo que no se etiqueta ningún producto
como vegetariano o vegano.

La respuesta incluye además `routes`: un recorrido por cada sucursal con algo de
la lista. Van primero las que tienen más ingredientes exactos, luego las que más
cubren con similares, y si empatan la sucursal elegida. Cada `stops` trae un
producto por ingrediente (`is_substitute` marca los similares) y `missing` lo que
no entra en ese recorrido. La lista queda vacía si ninguna sucursal tiene algo.

La app resume esta respuesta: dice si todos los productos existen en un
supermercado, permite elegir si existen en ambos y solo detalla los ingredientes
que no hay en ninguno, con sus reemplazos en cada supermercado. Al elegir, abre
el mapa de esa sucursal y traza el recorrido.

El historial permite repetir una receta sin consultar a la IA: se vuelve a
comparar su lista guardada con el inventario actual. El chat, en cambio, vive en
la memoria de la app y se borra al cerrar sesión.

#### Análisis con IA (Gemini y Ollama)

Configura `GEMINI_API_KEY` en `backend/.env` (clave gratuita en
[Google AI Studio](https://aistudio.google.com/apikey)); `GEMINI_MODEL` es
opcional y por defecto usa `gemini-3.5-flash-lite`. La clave solo vive en el
backend: la app nunca la recibe. Para habilitar Ollama, inicia el servicio en
la computadora que ejecuta Express y configura, por ejemplo:

```dotenv
AI_PROVIDER=gemini
OLLAMA_BASE_URL=http://127.0.0.1:11434
OLLAMA_MODEL=gemma4:12b
OLLAMA_MODELS=
```

El nombre debe corresponder al modelo instalado (`ollama list`). Reinicia el
backend después de modificar su configuración. `AI_PROVIDER` puede ser
`gemini`, `ollama` (usa `OLLAMA_MODEL`) u `ollama:<nombre>` para un modelo
configurado. `OLLAMA_MODELS` permite agregar modelos locales separados por
comas, después de descargarlos; por ejemplo, `OLLAMA_MODELS=qwen3:4b`.
La app permite elegir entre los modelos configurados para cada petición.
La URL se configura únicamente en el servidor y no debe
exponerse a Internet. No hay cambio automático de proveedor al agotar la
cuota: el usuario puede seleccionar el otro y volver a intentar.

El `POST` responde de inmediato con `status: PROCESSING` y el backend analiza la
petición en segundo plano (`backend/src/services/ai/`):

1. El proveedor elegido recibe el texto tal cual lo escribió el usuario, con
   instrucciones que lo limitan a recetas y un esquema JSON para su respuesta.
2. Si el texto no es una receta, la petición queda `REJECTED` con un mensaje.
3. Si es una receta, se guarda `recipe_name` y sus ingredientes se entregan a
   `generateIngredientList`, que los registra uno por uno en la sucursal de la
   petición; la petición queda `COMPLETED`.
4. Si Gemini está saturado (503) se reintenta hasta dos veces. Ollama dispone
   de hasta 10 minutos para cargar y generar una respuesta compacta y no usa
   razonamiento extendido; el tiempo real depende de la memoria y hardware de
   la computadora.
5. Ante cualquier otro error (sin clave, límite de la cuota gratuita, respuesta
   inválida) queda `FAILED` con un `response_message` para el usuario y el
   detalle técnico en el log del servidor.

La IA recibe el catálogo de `ingredients` para usar los mismos nombres, de modo
que la lista se pueda cruzar con el inventario. La app envía el supermercado
elegido en el mapa como `branch_id` y consulta el `GET` cada 2 segundos hasta
que la petición termina. El procesamiento se ejecuta en memoria en el backend:
si se reinicia durante una petición, esta puede quedar en `PROCESSING` y tendrá
que volver a enviarse.

### Datos de las sucursales

`npm run seed` (en `backend/`) carga en MySQL los datos de los modelos 3D
(`Modelos_3D/*.glb`): secciones, puntos de entrada y cajas, categorías,
productos, ubicaciones, stock inicial y vínculos con ingredientes. Los `.glb` no
traen precio ni stock: se usan valores de prueba (precio estable por SKU y 10
unidades por caja). Se puede repetir sin duplicar datos ni pisar cambios
hechos desde la app; solo los vínculos con ingredientes se rehacen cada vez.

Los vínculos se deducen del inicio del nombre ("Leche entera" es Leche, "Dulce de
leche" no). `backend/src/database/demo-catalog.ts` define las excepciones y los
productos que los modelos no traen (Ajo, Papa, Pimentón, Orégano, Canela): como
todos los espacios del modelo están ocupados, toman el lugar de cajas de relleno
para conservar su posición en el mapa. Cada admin pertenece a una sola sucursal (`users.branch_id`);
el admin existente quedó asignado a SmartMarket Piloto.

### Muñeco y seguimiento de la ruta

`Modelos_3D/personaje.glb` es el muñeco de la ruta (580 triángulos, 80 KB, con la
animación `Caminar`). Se genera con:

```bash
blender --background --factory-startup --python Modelos_3D/scripts/crear_personaje.py
```

El muñeco reproduce el movimiento real de la persona con los sensores del teléfono:

1. El acelerómetro cuenta los pasos (`StepDetector`), con un umbral que se adapta a
   cada forma de caminar. Cada paso vale 0,7 metros.
2. La brújula da la dirección real y el giroscopio los giros al instante
   (`YawTracker`). El muñeco gira aunque la persona esté quieta.
3. `PedestrianTracker` mueve al muñeco hacia donde mira la persona, solo por los
   pasillos: si choca con un estante se desliza por su borde.
4. La línea se consume al pasar por ella, hasta la parada pendiente. "Ya lo tengo" o
   "Saltar" ubican al muñeco en esa parada y corrigen el error acumulado.

El mapa tiene puntos cardinales: arriba es el norte. En un local real se mide con una
brújula cuántos grados está girado y se pone en `Supermarket.mapNorthDegrees`. El
botón de la brújula del mapa es una corrección manual: indica que la persona mira
hacia donde sigue la ruta.

Los sensores se escuchan únicamente con una ruta en curso y la app a la vista. Sin
brújula se usa el giroscopio y se asume que la persona empieza mirando hacia donde
sale la ruta; sin ninguno de los dos el muñeco sigue la ruta con los pasos, y sin
acelerómetro se avanza con los botones de cada parada. Los valores de
los detectores son iniciales y conviene ajustarlos con pruebas en un teléfono real.

### Conectar Flutter con el backend

Flutter consume la API HTTP; el teléfono no se conecta directamente a MySQL.
La aplicación ofrece registro y login para acceder al supermercado, sin una
vista de administración de usuarios. La URL predeterminada es el backend
desplegado, `https://smartmarket-api-nkhp.onrender.com/api`, así que `flutter run`
y las compilaciones de release usan el servidor en la nube.

Para trabajar contra el backend local, inicia `npm run dev` desde `backend/` y
pasa la URL del emulador Android (`10.0.2.2` apunta a la computadora):

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api
```

En un teléfono físico, indica la IP local de la computadora (ambos deben estar
en la misma red):

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:3000/api
```

Reemplaza `192.168.1.20` por la IP de la computadora y permite el puerto HTTP
configurado por `PORT` en el firewall. Android solo permite HTTP sin cifrar en
compilaciones de depuración; para distribuir la app, configura una URL HTTPS.

### Inicializar en iOS

Para compilar o ejecutar Flutter en iOS necesitas una Mac con Xcode; no es
posible compilar la app para iOS desde Windows. En la Mac, desde la raíz del
repositorio, acepta las licencias de Xcode, instala los paquetes de Flutter e
inicia el simulador:

```bash
flutter doctor
sudo xcodebuild -runFirstLaunch
sudo xcodebuild -license accept
flutter pub get
open -a Simulator
flutter devices
```

Usa el ID del simulador o del iPhone que aparezca en `flutter devices`. Si el
backend corre en la misma Mac que el simulador, inicia `npm run dev` en otra
terminal y ejecuta:

```bash
flutter run -d <ID_DEL_SIMULADOR> --dart-define=API_BASE_URL=http://127.0.0.1:3000/api
```

Para un iPhone físico, o si el backend corre en una PC Windows, ambos
dispositivos deben estar en la misma red. Cambia `192.168.1.20` por la IP local
de la computadora que ejecuta el backend, permite el puerto HTTP en su firewall
y usa esa dirección:

```bash
flutter run -d <ID_DEL_IPHONE> --dart-define=API_BASE_URL=http://192.168.1.20:3000/api
```

Reemplaza los valores de ejemplo por los IDs y la IP reales. La configuración y
el rendimiento de iOS todavía no están validados en este proyecto.

## Dos supermercados y nombres editables

Los botones **Natural / Piloto** bajo el título cambian de modelo. Ambos GLB usan
el mismo esquema de extras de Blender:

| kind | Objeto | Datos |
| --- | --- | --- |
| `product_location` | `slot_<SLOT>` (Empty) | `slot_id`, `shelf_id`, `route_node` |
| `product_group` | `producto_<ID> \| <nombre>` (Empty) | `product_id`, `display_name`, `category`, `route_node` |
| `product_box` | `caja_<ID>_<fila><col>` (Mesh) | `product_id`, `row`, `column`; frente = eje local −Y |
| `editable_label` | `etiqueta_<ID>_<fila><col>` (Texto) | `text` (solo en el .blend del piloto) |
| `route_node` | `node_*` (Empty) | `node_id`, `vecinos` (piloto) |

La app no dibuja los textos de Blender: dibuja etiquetas propias sobre la cara
frontal de cada caja (una textura compartida, 1 llamada de dibujo). Toca una caja o
abre **Productos** (icono de inventario) para buscar, enfocar y renombrar. Los
cambios se guardan en el teléfono por supermercado (`shared_preferences`) y no
modifican el GLB. **Restaurar** vuelve al nombre del .blend.

Para regenerar el piloto después de editar el plano en Blender 5.x:

```bash
blender -b Modelos_3D/SmartMarket_mapa3D_2.blend -P Modelos_3D/scripts/agregar_productos_mapa.py -- --export
```

El script es repetible: borra y vuelve a crear los 247 grupos (988 cajas), usa
`catalogo_nombres.py` para los nombres iniciales y exporta `supermercado_2.glb`.
Guarda el .blend desde Blender si quieres conservar el resultado en el archivo.

## Cámara

Perspectiva libre, como el visor de Blender: un dedo gira alrededor del punto
central, dos dedos desplazan y hacen zoom hacia el punto pellizcado (hasta 35 cm
del objetivo). El botón de la mano cambia un dedo a desplazamiento. Botones:
acercar, alejar, girar 45° a cada lado, vista superior, vista de pasillo, nodos de
ruta y centrar. Con ratón: izquierdo gira, derecho desplaza, rueda acerca.

`presentation` consume el contrato de `domain`; `data` lo implementa y `app`
conecta ambos. El WebView queda dentro de la presentación de la vista 3D.
Three.js r180 está empaquetado en `assets/store_viewer/`, con su licencia MIT.
Riverpod administra la carga; go_router administra las rutas. No hay generadores
de código ni casos de uso vacíos. Añadirlos cuando exista lógica que lo requiera.

## Ejecutar en Android

```powershell
flutter pub get
flutter emulators
flutter emulators --launch Medium_Phone_API_36.0
flutter devices
flutter run -d emulator-5554
```

Usa el ID que aparezca en `flutter devices` si es diferente. La app abre
directamente el **Supermercado Natural**; el botón **Piloto** abre el otro mapa.

### Instalación y depuración

Si aparece `INSTALL_FAILED_INSUFFICIENT_STORAGE`, el APK se compiló pero Android
no tiene espacio suficiente para instalarlo. Comprueba el almacenamiento interno
del emulador con `adb -s emulator-5554 shell df -h /data`. Limpiar el proyecto con
`flutter clean` no libera ese almacenamiento. El APK de debug incluye el motor y
las herramientas de depuración; los archivos `.blend` no se empaquetan.

En esta máquina, `Medium_Phone` y `Medium_Phone_API_36.0` son dispositivos
distintos. Usa `Medium_Phone_API_36.0` para esta prueba: la instalación falló por
falta de espacio en `Medium_Phone`. En VS Code selecciona el emulador iniciado en
la barra inferior y pulsa **F5**, o ejecuta `flutter run -d emulator-5554 --debug`.
Con el terminal de Flutter activo, **r** hace hot reload y **R** reinicia Dart.

Espera a que terminen las actualizaciones de Android antes de probar: actualizar
Android System WebView puede cerrar SmartMarket porque su mapa usa ese
componente. Los registros `SMARTMARKET_3D ready` confirman que el mapa cargó.
Para ver un cierre nativo usa `adb -s emulator-5554 logcat -b crash -d`.

## Rendimiento

Pulsa el velocímetro de la barra superior para abrir **Rendimiento 3D**. Muestra
FPS de fotogramas 3D completados, llamadas de dibujo, triángulos visibles,
tamaño del archivo, duración de preparación 3D y número de IDs/nodos. La duración
3D incluye inicialización del WebView y preparación del modelo, pero no la lectura
previa del asset. Los FPS corresponden al ciclo de dibujo WebGL; no son una
medición directa del tiempo de GPU ni de los fotogramas de Flutter.

El panel activa el dibujo continuo para poder medir. Al cerrarlo, la escena se
dibuja solo cuando cambia la cámara o el tamaño de la ventana. En segundo plano
se suspende el dibujo. Las métricas se actualizan una vez por segundo sin
reconstruir toda la vista. Se registran en consola como `SMARTMARKET_3D`.

Configuración inicial: resolución 3D limitada a 1,5 píxeles por píxel lógico, sin sombras,
sin antialiasing y sin luces nuevas. Se conserva `KHR_materials_unlit`, las mallas
de etiquetas, colores y metadatos del GLB. Las copias de una misma malla se
dibujan mediante instancias al cargar; no se modifica el GLB ni el `.blend`.
La jerarquía original con `extras` se conserva invisible para futuras consultas.
Las instancias visuales son estáticas: una futura actualización de inventario
deberá actualizar las instancias y etiquetas, además del nodo de datos.

Prueba sugerida: abrir el panel, esperar a que se estabilice, recorrer pasillos,
hacer zoom y regresar a la vista general. Comparar los valores mientras el mapa
se mueve. El emulador y el modo debug sirven para comprobar funcionamiento y
detectar problemas; para validar rendimiento móvil hace falta un teléfono físico
con `flutter run --profile` y Flutter DevTools. No hay inventario, búsqueda de
productos ni cálculo de rutas implementados todavía.

Prueba realizada en `Medium_Phone_API_36.0` (Android x86_64, modo profile):
aproximadamente 59–60 FPS estabilizados y 175 llamadas de dibujo en la vista
general con 55.112 triángulos. La primera preparación 3D tardó 12,36 s; tras
reabrir la versión final tardó 4,38 s. La nitidez está limitada a una escala de
1,5. Estos valores corresponden a este emulador y al visor WebGL, y deben volver
a medirse en un dispositivo físico. Las pruebas conservan colores, matrices,
triángulos, IDs de productos y nodos, y verifican la recuperación de errores.

```powershell
flutter analyze
flutter test
node --experimental-default-type=module --test test/store_viewer/instancing_test.mjs
```

Referencias: [arquitectura Flutter](https://docs.flutter.dev/app-architecture/guide),
[rendimiento Flutter](https://docs.flutter.dev/perf/ui-performance),
[WebView Flutter](https://pub.dev/packages/webview_flutter),
[Three.js](https://github.com/mrdoob/three.js/releases/tag/r180).

El visor y GLB se sirven desde un servidor interno limitado a `127.0.0.1`, con
puerto y ruta temporal. No necesita conexión externa. Android permite HTTP solo
para esa dirección mediante `network_security_config.xml`. La prueba de hoy es
Android; la configuración y el rendimiento de iOS todavía no están validados.
