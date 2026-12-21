# Guía Técnica de Configuración, Operación y Validación en Sitio (OmniBridge POS)

> **Audiencia:** Técnicos de soporte en campo, instaladores y administradores de estaciones POS.  
> **Archivo de configuración:** `C:\PosAgent\config.toml` (Windows) o `./config.toml` (Linux/macOS).  
> **Puerto unificado:** `8989`.

---

## 1. Regla de Oro: ¿El servicio debe estar detenido o encendido al editar `config.toml`?

1. **Edición manual del archivo `config.toml` (Recomendado en soporte):**
   - **DETENER el servicio antes de editar** (`Stop-Service OmniBridgePos -Force` en Windows o `sudo systemctl stop pos-peripherals.service` en Linux) para evitar bloqueos o ediciones simultáneas.
   - Crear un respaldo `.bak` con fecha antes de modificar.
   - Guardar el archivo en **UTF-8 sin BOM**.
   - **INICIAR o REINICIAR el servicio** después de guardar (`Start-Service OmniBridgePos`). **OmniBridge lee `config.toml` únicamente al arrancar**; ningún cambio manual aplica en caliente.
2. **Edición desde el Dashboard local (`/admin`):**
   - El servicio está encendido, pero guardar desde el panel **reserializa el TOML (borra comentarios)** y **no activa los cambios hasta reiniciar el servicio**.
   - «Guardar y reiniciar» solicita el reinicio solo cuando el guardado se confirma correctamente; ante un error o una cancelación, el agente sigue ejecutándose.
   - **Nunca** edites `config.toml` manualmente y desde el Dashboard al mismo tiempo.

> [!CAUTION]
> **Caída silenciosa a valores por defecto por sintaxis TOML rota:**  
> Si `config.toml` tiene un error de sintaxis (una coma suelta, comillas sin cerrar, un corchete huérfano o una barra invertida `\` sin escapar en Windows), OmniBridge **no se detiene**: registra una advertencia en el log y carga `Self::default()`, descartando tu `port`, `cors_origins` y `default_printer`. Siempre valida `GET /health` después de reiniciar.

---

## 2. Diccionario Completo de Parámetros de `config.toml`

### 2.1 Reglas de Formato TOML (Especialmente en Windows)
- **Rutas de Windows:** Usar doble barra invertida `\\` (ejemplo: `"C:\\PosAgent\\installer\\tools\\SumatraPDF.exe"`). Una sola `\` rompe el parser TOML.
- **Listas (Arrays):** `["https://pos.example.com", "http://pos.example.com"]`. No dejar comas colgantes al final si usas varias líneas.
- **Orígenes URL (`cors_origins` y `allowed_download_origins`):**
  - Formato exacto: `http(s)://dominio[:puerto]` (sin barra final `/`, sin rutas `/pos`, sin comodín `*`).
  - Correcto: `"https://pos.example.com"`
  - Incorrecto: `"https://pos.example.com/"`, `"*"`, `"https://pos.example.com/pos"`

### 2.2 Sección `[server]` — Red, CORS y Seguridad

| Parámetro | Tipo / Formato TOML | Valor Recomendado | Cuándo cambiarlo | Notas / Errores frecuentes |
| :--- | :--- | :--- | :--- | :--- |
| `host` | String (`"127.0.0.1"` o `"0.0.0.0"`) | `"127.0.0.1"` *(Modo A)* | Solo cambiar a `"0.0.0.0"` si otro equipo en LAN confiable consumirá el agente *(Modo B)*. | En Modo A no requiere abrir Firewall. En Modo B exige `api_key` obligatoria. |
| `port` | Entero (`1..65535`) | `8989` | Solo si otro programa ocupa el puerto `8989`. | Puerto unificado para `/peso`, `/print`, `/drawer`, `/print-label`. |
| `legacy_print_port` | Entero (`0` o `8002`) | `0` *(deshabilitado)* | Poner `8002` solo si un POS antiguo aún apunta al puerto legacy de tickets. | `0` evita abrir puertos innecesarios. |
| `legacy_label_port` | Entero (`0` o `8003`) | `0` *(deshabilitado)* | Poner `8003` solo si un flujo legacy apunta al puerto de etiquetas. | `0` es el estándar unificado. |
| `cors_origins` | Array de Strings | `["https://pos.example.com"]` | **Siempre** al instalar una caja nueva o cambiar el dominio del ERP web. | Autoriza qué URLs del navegador pueden llamar a `/peso`, `/print`, etc. `[]` bloquea el navegador. |
| `api_key` | String | `""` *(en Modo A)* | Obligatorio si `host = "0.0.0.0"` (Modo B). | Nunca incrustar en JS del navegador; solo para clientes nativos o backend. |
| `admin_key` | String (32–256 bytes) | `""` *(o clave aleatoria)* | Para habilitar el panel `/admin/login` y edición desde dashboard. | Solo manual en `config.toml`; rotarla revoca sesiones activas. |

### 2.3 Sección `[scale]` — Báscula Serial

| Parámetro | Tipo / Formato TOML | Valor Recomendado | Cuándo cambiarlo | Notas / Errores frecuentes |
| :--- | :--- | :--- | :--- | :--- |
| `port` | String | `"auto"` o `"COMx"` | Fijar `"COM3"`, `"COM1"`, `"COM10"` si hay varios puertos o falla la autodetección. | Linux: `"/dev/ttyUSB0"`; macOS: `"/dev/cu.usbserial-..."`. |
| `baud_rate` | Entero | `9600` | Cambiar a `4800` o `19200` solo si el cabezal de la báscula trabaja a esa velocidad. | Debe coincidir exactamente con el menú técnico de la báscula. |
| `serial_format` | String (`"8N1"` \| `"7E1"`) | `"8N1"` | Cambiar a `"7E1"` en básculas RS-232 clásicas (ej. Tecniscale TBG-30). | Solo acepta `"8N1"` o `"7E1"`. |
| `poll_command` | String (`"w_then_p"` \| `"w"` \| `"none"`) | `"w_then_p"` | `"w"` para RS-232 `7E1`; **`"none"` para USB-CDC (`usbser.inf`)** en stream continuo. | `"none"` evita enviar bytes de sondeo que bloquean puertos `usbser.inf`. |
| `dtr` / `rts` | Booleano (`true` \| `false`) *(opcional)* | *(omitir en CH340)* | `false`/`false` en RS-232 `7E1`; **`true`/`true` en USB-CDC (`usbser.inf`)**. | Si se omiten, se usa el comportamiento por defecto del controlador. |
| `timeout_ms` | Entero (ms) | `1000` | Subir a `1500` solo en básculas lentas. | Valores muy altos congelan la respuesta si hay desconexión. |
| `simulation_mode` | Booleano | **`false`** *(Producción)* | `true` **solo** en desarrollo sin báscula física. | En `false` rechaza `?simulate=true` con HTTP 403 y retorna 503 si no hay báscula. |

### 2.4 Sección `[printer]` — Impresoras y Descarga de PDFs

| Parámetro | Tipo / Formato TOML | Valor Recomendado | Cuándo cambiarlo | Notas / Errores frecuentes |
| :--- | :--- | :--- | :--- | :--- |
| `allowed_download_origins` | Array de Strings | `["https://pos.example.com"]` | Al restringir desde qué servidores el agente puede descargar PDFs remotos. | Independiente de `cors_origins`. `[]` conserva las descargas actuales. |
| `default_printer` | String | `"POS-80"` | Si Windows registró la ticketera con otro nombre (ej. `"XP-58"`, `"POS-80C"`). | Debe coincidir **exactamente** con `Get-Printer` / `/printers`. |
| `default_label_printer` | String | `"3nStar 4B-2054L"` | Según el modelo de etiquetadora TSPL/ZPL instalada. | Verificar nombre exacto en `/printers`. |
| `default_matrix_printer` | String | `"Generic / Text Only"` | Si usas impresora matricial (ej. `"EPSON LX-350 ESC/P"`). | Para formas continuas ESC/P. |
| `default_document_printer` | String | `"auto"` | Fijar nombre exacto si hay varias impresoras A4/Carta. | `"auto"` selecciona la impresora láser/oficina detectada. |
| `sumatra_path` | String (ruta Windows) | `"C:\\PosAgent\\installer\\tools\\SumatraPDF.exe"` | Solo si SumatraPDF está en otra ruta. | Recordar doble barra `\\`. |
| `allow_private_network_downloads` | Booleano | `false` | `true` **solo** si el servidor ERP que sirve PDFs está en una IP privada LAN (`192.168.x.x`). | `127.0.0.1` y `169.254.169.254` siempre están bloqueados por seguridad SSRF. |
| `max_download_size_mb` | Entero | `10` | Aumentar solo para PDFs muy pesados. | Protege contra agotamiento de memoria (OOM). |
| `print_timeout_sec` | Entero | `30` | Aumentar si una impresora de red tarda más en recibir trabajos. | Tiempo máximo de espera por trabajo. |

### 2.5 Secciones `[rongta_scales]` y `[biometric]`

- **`[rongta_scales]`**: `enabled = true`, `ips = ["192.168.1.201"]` (IPs LAN de balanzas etiquetadoras Rongta RLS1100), `port = 4001`, `timeout_ms = 2500`, `export_dir = "plu_exports"`.
- **`[biometric]`**: `enabled = false` por defecto. Si se usa reloj checador TCP/IP: `enabled = true`, `device_type = "network_clock"`, `clock_ip = "192.168.1.201"`, `clock_port = 4370`.

---

## 3. Control del Servicio (Detener, Iniciar, Reiniciar y Logs)

### 3.1 Windows (PowerShell como Administrador)
```powershell
# Ver estado del servicio
Get-Service OmniBridgePos

# Detener antes de editar config.toml manualmente
Stop-Service OmniBridgePos -Force

# Iniciar / Reiniciar después de editar config.toml
Start-Service OmniBridgePos
Restart-Service OmniBridgePos -Force

# Asegurar arranque automático con Windows
Set-Service OmniBridgePos -StartupType Automatic

# Verificar que no haya servicios legacy compitiendo por el puerto 8989 o COM
Get-Service PosPeripheralsAgent, BasculaAPI -ErrorAction SilentlyContinue

# Ver últimas líneas del log
Get-Content "C:\PosAgent\logs\omnibridge.log" -Tail 50
```

### 3.2 Linux (`systemd`)
```bash
sudo systemctl status pos-peripherals.service
sudo systemctl stop pos-peripherals.service
sudo systemctl start pos-peripherals.service
sudo systemctl restart pos-peripherals.service
sudo journalctl -u pos-peripherals.service -n 80 --no-pager
```

### 3.3 macOS (`launchd`)
```bash
./scripts/diagnose_service.sh
```

---

## 4. Herramientas y Checklist de Validación Post-Cambio

### 4.1 Scripts Oficiales Incluidos en `scripts/`
| Herramienta | Plataforma | Cuándo ejecutarla |
| :--- | :--- | :--- |
| `.\scripts\diagnose_service.ps1` / `./scripts/diagnose_service.sh` | Win / Linux / Mac | Para validar que el servicio, puerto `8989` y `/health` respondan. |
| `.\scripts\diagnose_scale.bat` *(o `.ps1`)* | Windows | Cuando la báscula no lee peso o arroja Error 31 / timeout. |
| `.\scripts\printer_health.bat` *(o `printer_health.ps1 -Repair`)* | Windows | Cuando POS-80 está duplicada (`Copy 1`), en `PendingDeletion` o no imprime. |
| `.\scripts\config_wizard.bat` / `./scripts/config_wizard.sh` | Win / Linux / Mac | Asistente interactivo inicial de configuración. |

### 4.2 Certificación HTTP en Vivo (PowerShell / `curl`)
```powershell
# 1. Salud general (verificar scale_status = "connected", simulation_mode = false)
Invoke-RestMethod http://127.0.0.1:8989/health

# 2. Lectura real de báscula (verificar is_simulated = false)
Invoke-RestMethod http://127.0.0.1:8989/peso

# 3. Catálogo de impresoras (verificar que default_printer coincida exacto)
Invoke-RestMethod http://127.0.0.1:8989/printers

# 4. Certificación CORS Preflight (debe devolver cabecera access-control-allow-origin)
$headers = @{ "Origin" = "https://pos.example.com"; "Access-Control-Request-Method" = "POST" }
(Invoke-WebRequest -Uri "http://127.0.0.1:8989/print" -Method Options -Headers $headers).Headers
```

### 4.3 Endpoints y Botones de Asistencia en el Dashboard (`http://127.0.0.1:8989/#setup-wizard-box`)
- **`POST /api/v1/admin/restart`** (*"🔄 Reiniciar Servicio (1-Clic)"*): Reinicia el servicio sin abrir PowerShell; el gestor del SO lo relanza en 1–2 segundos y el panel reconecta automáticamente.
- **`POST /api/v1/scale/autodetect`** (*"🔍 Auto-Detectar Báscula"*): Escanea puertos COM/USB y prueba los 3 perfiles estándar (`usb_ch340_8n1`, `com_rs232_7e1`, `usb_cdc_8n1`).
- **`GET /api/v1/diagnostics/doctor`** (*"🩺 Doctor 1-Clic"*): Audita configuración, puertos, drivers (CH340 / `usbser.inf` en Windows, `dialout` en Linux, CUPS en macOS) y colas duplicadas `POS-80`.
- **`GET /api/v1/diagnostics/support-bundle`** (*"📦 Exportar Soporte (Sanitizado)"*): Descarga `omnibridge-support-bundle.json` sin `api_key` ni `admin_key`.

---

## 5. Recomendaciones Adicionales de Operación en Sitio

1. **Respaldo previo obligatorio:** Antes de tocar `C:\PosAgent\config.toml`, ejecutar:
   ```powershell
   Copy-Item "C:\PosAgent\config.toml" "C:\PosAgent\config.toml.bak-$(Get-Date -Format 'yyyyMMddHHmmss')" -Force
   ```
2. **Codificación UTF-8 sin BOM:** Si editas por script, usa `[System.IO.File]::WriteAllText($cfg, $content, (New-Object System.Text.UTF8Encoding($false)))`.
3. **Preservar `license.key`:** Nunca sobrescribas `C:\PosAgent\license.key` al actualizar binarios; nunca compartas `api_key` ni `admin_key`.
4. **Hardware y Windows:**
   - Conectar báscula USB en puerto trasero directo a la placa base.
   - Desactivar ahorro de energía USB (`powercfg`) y fijar el puerto COM en `devmgmt.msc`.
   - Si el adaptador es CH340, purgar el driver `3.9.2024.9` y aplicar el doble candado de Registro (ver [WINDOWS_SCALE_AND_PRINTER_POE.md](WINDOWS_SCALE_AND_PRINTER_POE.md)).
   - En Chrome/Edge, si el navegador bloquea `http://127.0.0.1:8989` desde HTTPS, permitir el permiso **"Acceso a red local" (Private Network Access)** en el candado de la barra de direcciones.
5. **Evidencias para escalar a soporte:** Adjuntar salida de `GET /health`, `config.toml` (sin claves), últimas líneas de `C:\PosAgent\logs\`, `Get-PnpDevice -Class Ports` y `Get-Printer`.


---

## Base de Conocimiento en Sitio (Windows POS-80, CH340, USB-CDC y CORS)

1. **Báscula USB-Serial CH340 (Solución Permanente):**
   - **Causa raíz de regresión al reiniciar:** Windows prioriza el paquete más reciente en DriverStore (`3.9.2024.9` > `3.4.2014.8`), busca drivers en línea (`DriverSearching`) y los reinstala por Windows Update.
   - **Resolución:** purgar paquetes 2024 con `pnputil /delete-driver <oemXX.inf> /uninstall /force`, aplicar doble candado en Registro (`ExcludeWUDriversInQualityUpdate = 1` y `SearchOrderConfig = 0`), desactivar suspensión USB (`powercfg`), instalar `CH341SER.EXE` ejecutando primero **UNINSTALL** y luego **INSTALL**, y fijar el puerto COM en `devmgmt.msc`.
2. **Báscula USB-CDC (`usbser.inf`):**
   - Usar perfil `8N1`, `poll_command = "none"`, `dtr = true`, `rts = true` (disponible en el Asistente como **USB-CDC (usbser.inf)**).
3. **Impresoras POS-80 en Windows:**
   - **Colas duplicadas `(Copy 1)` / `(Copiar 1)`:** ejecutar `scripts\printer_health.ps1 -Repair -SetDefault`.
   - **Atascadas en `PendingDeletion` (`.SHD` bloqueados):** detener `OmniBridgePos` y `Spooler`, terminar `spoolsv`/`splwow64`/`PrintIsolationHost`, limpiar `C:\Windows\System32\spool\PRINTERS\*`, iniciar `Spooler` y ejecutar `scripts\printer_health.ps1 -CleanInstall -TestPrint`.
   - **`"Controlador no válido"`:** reasignar `Set-Printer -Name "POS-80" -DriverName "POS-80 11.3.0.1"` y probar con `Out-Printer`.
4. **Fallas por CORS:**
   - Si `cors_origins` está vacío, el panel muestra una alerta titilante. Agregue el origen exacto del POS Web (esquema, dominio y puerto, sin ruta ni `*`) en **Conexiones**, guarde y reinicie.
5. **Servicio Windows (NSSM) y Actualización Segura desde ZIP (`C:\PosAgent`):**
   - **¿Qué es NSSM?** *Non-Sucking Service Manager* ejecuta `pos-peripherals-agent.exe` como servicio de Windows en segundo plano (`SERVICE_AUTO_START`), sin consola visible y con reinicio automático a los 3 s.
   - **Cómo actualizar descargando un nuevo ZIP:** descomprima el ZIP, ejecute `scripts\OmniBridge_Wizard.bat` como Administrador y seleccione **1. Instalar / Actualizar Servicio** (o ejecute `.\scripts\install_windows_service.ps1 -InstallDir "C:\PosAgent" -Port 8989 -MigrateLegacy`).
   - **Resguardo automático:** el actualizador detecta la carpeta activa (`C:\PosAgent`), respalda `pos-peripherals-agent.exe`, `config.toml`, `license.key` y herramientas en `install-backup-<guid>`, **nunca sobrescribe** `config.toml`, `license.key` ni `.master_key`, sincroniza `scripts\` e informa si debe configurar parámetros iniciales en `http://127.0.0.1:8989/#setup-wizard-box`.
