# OmniBridge POS™ — Technical Configuration & Operation Guide

**English** | [Español](GUIA_TECNICA_CONFIGURACION_Y_OPERACION.md)

> **Audience:** Field support technicians, installers, and POS station administrators.  
> **Configuration file:** `C:\PosAgent\config.toml` (Windows) or `./config.toml` (Linux/macOS).  
> **Unified port:** `8989`.

---

## 1. Golden Rule: Should the service be stopped or running when editing `config.toml`?

1. **Manual editing of `config.toml` (Recommended for support):**
   - **STOP the service before editing** (`Stop-Service OmniBridgePos -Force` on Windows or `sudo systemctl stop pos-peripherals.service` on Linux) to avoid file locks or concurrent edits.
   - Create a dated `.bak` backup before modifying.
   - Save the file in **UTF-8 without BOM**.
   - **START or RESTART the service** after saving (`Start-Service OmniBridgePos`). **OmniBridge reads `config.toml` only at startup**; manual changes do not hot-reload.
2. **Editing from the local Dashboard (`/admin`):**
   - The service is running, but saving from the panel **reserializes the TOML (strips comments)** and **does not activate changes until the service is restarted**.
   - "Save and restart" requests a restart only when the save succeeds; on error or cancellation, the agent keeps running.
   - **Never** edit `config.toml` manually and from the Dashboard at the same time.

> [!CAUTION]
> **Silent fallback to defaults on broken TOML syntax:**  
> If `config.toml` has a syntax error (a stray comma, unclosed quotes, orphan bracket, or unescaped backslash `\` on Windows), OmniBridge **does not stop**: it logs a warning and loads `Self::default()`, discarding your `port`, `cors_origins`, and `default_printer`. Always validate `GET /health` after restarting.

---

For the complete Spanish reference, see [GUIA_TECNICA_CONFIGURACION_Y_OPERACION.md](GUIA_TECNICA_CONFIGURACION_Y_OPERACION.md).
