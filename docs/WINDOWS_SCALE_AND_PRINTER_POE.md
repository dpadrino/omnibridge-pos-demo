# Standard Operating Procedure (SOP): Serial Scales (COM / USB-CH340 / USB-CDC) and POS-80 Printers on Windows

**English** | [Español](WINDOWS_SCALE_AND_PRINTER_POE.es.md)

> **Purpose:** Unified technical guide to diagnose, resolve, and permanently harden serial scale and POS-80 thermal printer connections on Windows 10 / 11 POS stations running **OmniBridge POS (`:8989`)**.

> For the complete Spanish version, see [WINDOWS_SCALE_AND_PRINTER_POE.es.md](WINDOWS_SCALE_AND_PRINTER_POE.es.md).

---

# Procedimiento Operativo Estándar (POE): Básculas Seriales (COM / USB-CH340 / USB-CDC) e Impresoras POS-80 en Windows

> **Propósito:** Guía técnica unificada para diagnosticar, resolver y blindar permanentemente la conexión de básculas seriales e impresoras térmicas POS-80 en estaciones de caja Windows 10 / 11 con **OmniBridge POS (`:8989`)**.

---

## 1. Matriz de Perfiles `config.toml` por Tipo de Conexión

> Para el diccionario completo de todos los campos de `config.toml`, control del servicio (detener/iniciar/reiniciar) y checklist de validación HTTP, consulte: **[Guía Técnica de Configuración y Operación](GUIA_TECNICA_CONFIGURACION_Y_OPERACION.md)**.

### 1.1 Perfiles de Báscula (`[scale]`)

| Escenario de Conexión | `port` | `baud_rate` | `serial_format` | `poll_command` | `dtr` / `rts` | Notas Clave |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **USB-Serial CH340 / Estándar** | `"auto"` o `"COMx"` | `9600` | `"8N1"` | `"w_then_p"` | *(omitir)* | Requiere driver CH340 v3.4.2014.8 / v3.5.2019.1 (purgar v3.9.2024.9). |
| **COM Nativo RS-232 (ej. Tecniscale TBG-30)** | `"COM1"` | `9600` | `"7E1"` | `"w"` | `false` / `false` | Puerto serial físico de placa base o tarjeta PCIe RS-232. |
| **USB-CDC Nativo (`usbser.inf`)** | `"COM10"` *(detectado)* | `9600` | `"8N1"` | `"none"` | `true` / `true` | Stream continuo pasivo; evita error *"Uno de los dispositivos conectados al sistema no funciona"*. |

### 1.2 Orígenes Web y Descargas (`[server]` y `[printer]`)

- **`[server].cors_origins`**: Lista exacta de orígenes `https://...` del POS web que realizan peticiones desde el navegador (`GET /peso`, `POST /print`, `POST /drawer`, `POST /print-label`). **No usar `"*"`**.
- **`[printer].allowed_download_origins`**: Lista exacta de orígenes desde los cuales OmniBridge puede descargar PDFs remotos para imprimir (independiente de `cors_origins`; `[]` conserva el comportamiento por defecto).

```toml
[server]
host = "127.0.0.1"
port = 8989
cors_origins = ["https://pos.example.com", "http://pos.example.com"]

[printer]
allowed_download_origins = ["https://pos.example.com"]
default_printer = "POS-80"
```

> [!WARNING]
> **Sintaxis TOML:** OmniBridge lee `config.toml` solo al iniciar. Si el archivo tiene un error de sintaxis TOML (ej. una coma o corchete huérfano tras edición manual), el agente registra una advertencia y **cae silenciosamente a `Self::default()`**, descartando tus `cors_origins` y `port`. Siempre reinicia el servicio (`Restart-Service OmniBridgePos -Force`) y verifica `GET /health` tras editar.

---

## 2. Resolución Definitiva del Driver USB-Serial CH340 (v3.9.2024.9)

### Causa Raíz
Windows Update instala automáticamente el controlador **WCH v3.9.2024.9** (septiembre 2024), que falla en el handshake serial con `ERROR_GEN_FAILURE` (*"Uno de los dispositivos conectados al sistema no funciona"*). Si solo se cambia el driver en el Administrador de Dispositivos sin purgar el paquete 2024 del `DriverStore`, Windows vuelve a imponerlo al reiniciar.

### Procedimiento Completo (PowerShell como Administrador)

1. **Diagnóstico de versión activa:**
   ```powershell
   Get-CimInstance Win32_PnPSignedDriver |
     Where-Object { $_.DeviceName -like "*CH340*" -or $_.HardwareID -like "*1A86*" } |
     Select-Object DeviceName, DriverVersion, DriverDate, Manufacturer
   ```
   - `3.9.2024.9` → **Afectado** (purgar).
   - `3.4.2014.8` o `3.5.2019.1` → **Correcto** (verificar que no quede un 2024 latente en `DriverStore`).

2. **Purgar paquetes 2024 del `DriverStore`:**
   ```powershell
   Get-WindowsDriver -Online |
     Where-Object { ($_.OriginalFileName -match "CH34" -or $_.ProviderName -match "wch") -and ($_.Version -match "2024" -or $_.Date -match "2024") } |
     ForEach-Object {
       pnputil /delete-driver $_.Driver /uninstall /force
     }
   ```

3. **Doble candado en el Registro de Windows (bloquear Windows Update y búsqueda PnP):**
   ```cmd
   reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" /v "ExcludeWUDriversInQualityUpdate" /t REG_DWORD /d 1 /f
   reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching" /v "SearchOrderConfig" /t REG_DWORD /d 0 /f
   ```

4. **Instalación limpia con `UNINSTALL` previo:**
   Descargar `CH341SER.EXE` (v3.4.2014 / v3.5.2019), ejecutarlo con la báscula conectada, pulsar **`UNINSTALL`** primero y luego **`INSTALL`**. Desconectar y reconectar el cable USB (preferiblemente en un puerto USB trasero directo a la placa base).

5. **Fijar puerto COM y desactivar ahorro de energía USB:**
   - En `devmgmt.msc` → *Puertos (COM y LPT)* → *USB-SERIAL CH340* → *Configuración de puerto* → *Opciones avanzadas* → fijar un COM (ej. `COM3` o `COM4`).
   - Desactivar suspensión selectiva USB en el plan de energía:
     ```powershell
     powercfg /SETACVALUEINDEX SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba4d5a4 48e6b7a6-50f5-4766-a56b-4e0d47442682 0
     powercfg /SETDCVALUEINDEX SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba4d5a4 48e6b7a6-50f5-4766-a56b-4e0d47442682 0
     powercfg /SETACTIVE SCHEME_CURRENT
     ```

---

## 3. Básculas USB-CDC Nativas (`usbser.inf`, no CH340)

Si `Get-CimInstance Win32_PnPSignedDriver` muestra `usbser.inf` en el puerto COM:
1. Configurar `[scale]` en `config.toml` con:
   ```toml
   port = "COM10"
   baud_rate = 9600
   serial_format = "8N1"
   poll_command = "none"
   dtr = true
   rts = true
   ```
2. Prueba serial directa en PowerShell (deteniendo temporalmente `OmniBridgePos`):
   ```powershell
   $com = "COM10"
   Stop-Service OmniBridgePos -Force -ErrorAction SilentlyContinue
   $sp = New-Object System.IO.Ports.SerialPort $com, 9600, "None", 8, "One"
   $sp.DtrEnable = $true; $sp.RtsEnable = $true; $sp.ReadTimeout = 1500
   $sp.Open(); Start-Sleep -Milliseconds 500
   if ($sp.BytesToRead -gt 0) {
       $buf = New-Object byte[] $sp.BytesToRead
       [void]$sp.Read($buf, 0, $buf.Length)
       [System.Text.Encoding]::ASCII.GetString($buf)
   }
   $sp.Close()
   Start-Service OmniBridgePos
   ```

---

## 4. Resolución de Incidencias en Impresoras Térmicas POS-80

1. **Limpieza de colas duplicadas (`POS-80 (Copy 1)`, `Copiar`):**
   Use el script incluido `.\scripts\printer_health.ps1 -Repair` o en PowerShell:
   ```powershell
   Get-Printer | Where-Object { $_.Name -like '*POS-80*(Copy*' -or $_.Name -like '*POS-80*(Copiar*' } | ForEach-Object {
       Get-PrintJob -PrinterName $_.Name -ErrorAction SilentlyContinue | Remove-PrintJob -ErrorAction SilentlyContinue
       Remove-Printer -Name $_.Name
   }
   ```

2. **Destrabar impresora atascada en `PendingDeletion` (`.SHD` bloqueados):**
   ```powershell
   Stop-Service OmniBridgePos -Force -ErrorAction SilentlyContinue
   Stop-Service Spooler -Force
   Stop-Process -Name spoolsv, splwow64, PrintIsolationHost -Force -ErrorAction SilentlyContinue
   Start-Sleep -Seconds 2
   Remove-Item -Path "C:\Windows\System32\spool\PRINTERS\*" -Force -ErrorAction SilentlyContinue
   Start-Service Spooler
   ```

3. **Error `"Controlador no válido"` al reconectar USB:**
   ```powershell
   Get-PrinterDriver | Select-Object Name, PrinterEnvironment, MajorVersion | Format-Table -AutoSize
   Set-Printer -Name "POS-80" -DriverName "POS-80 11.3.0.1"
   Restart-Service OmniBridgePos -Force
   Invoke-RestMethod http://127.0.0.1:8989/printers
   ```
