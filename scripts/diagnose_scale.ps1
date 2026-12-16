# ==============================================================================
# OmniBridge POS - Suite de Diagnostico de Bascula Serial
# Autor: Darwin Padrino <drinowar@gmail.com>
# ==============================================================================

[CmdletBinding()]
param(
    [string]$TargetPort = "",
    [switch]$AutoFix = $false
)

$ErrorActionPreference = "Continue"

function Write-Header {
    param([string]$Text)
    Write-Host "`n================================================================================" -ForegroundColor Cyan
    Write-Host "  $Text" -ForegroundColor Cyan
    Write-Host "================================================================================" -ForegroundColor Cyan
}

function Write-SubHeader {
    param([string]$Text)
    Write-Host "`n>>> $Text" -ForegroundColor Yellow
}

function Get-OmniBridgeConfigPath {
    $candidates = @(
        "C:\PosAgent\config.toml",
        "C:\OmniBridgePOS\config.toml",
        (Join-Path (Get-Location).Path "config.toml"),
        (Join-Path $PSScriptRoot "..\config.toml"),
        (Join-Path $PSScriptRoot "config.toml")
    )
    foreach ($cand in $candidates) {
        if (Test-Path $cand) {
            return (Resolve-Path $cand).Path
        }
    }
    return $null
}

Write-Header "OMNIBRIDGE POS - DIAGNOSTICO PROFESIONAL DE HARDWARE BASCULA"
Write-Host "Host: $env:COMPUTERNAME" -ForegroundColor Gray

# ------------------------------------------------------------------------------
# 1. ESTADO DEL SERVICIO
# ------------------------------------------------------------------------------
Write-SubHeader "1. Estado del Servicio y Procesos"

$svc = Get-Service -Name "OmniBridgePos" -ErrorAction SilentlyContinue
$procs = Get-Process -Name "pos-peripherals-agent" -ErrorAction SilentlyContinue
$serviceWasStopped = $false

if ($svc) {
    Write-Host "  [+] Servicio Windows OmniBridgePos detectado: $($svc.Status)" -ForegroundColor White
} else {
    Write-Host "  [-] Servicio OmniBridgePos no esta registrado como Windows Service." -ForegroundColor Gray
}

if ($procs) {
    Write-Host "  [!] Proceso pos-peripherals-agent.exe en ejecucion (PID: $($procs.Id -join ', '))." -ForegroundColor Yellow
    Write-Host "      Para realizar pruebas fisicas exclusivas en puertos COM, es necesario pausar el agente." -ForegroundColor DarkYellow
    
    $resp = Read-Host "      Desea detener temporalmente el servicio para liberar los puertos COM? (S/N) [S]"
    if ([string]::IsNullOrWhiteSpace($resp) -or $resp.Trim().ToUpper() -eq "S") {
        if ($svc -and $svc.Status -eq "Running") {
            Write-Host "      Deteniendo servicio OmniBridgePos..." -ForegroundColor DarkYellow
            Stop-Service -Name "OmniBridgePos" -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 1
            $serviceWasStopped = $true
        } else {
            Write-Host "      Finalizando proceso pos-peripherals-agent..." -ForegroundColor DarkYellow
            $procs | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 1
        }
    }
} else {
    Write-Host "  [+] Ningun proceso retiene los puertos COM en este momento." -ForegroundColor Green
}

# ------------------------------------------------------------------------------
# 2. PUERTOS EN WINDOWS
# ------------------------------------------------------------------------------
Write-SubHeader "2. Deteccion de Dispositivos Serial / USB (PnP Hardware)"

$pnpPorts = Get-CimInstance Win32_PnPEntity | Where-Object { 
    $_.Caption -match "COM\d+" -or $_.ClassGuid -eq "{4d36e978-e325-11ce-bfc1-08002be10318}"
}

$netPorts = [System.IO.Ports.SerialPort]::GetPortNames() | Sort-Object -Unique

if ($pnpPorts) {
    Write-Host "  Puertos COM en Administrador de Dispositivos:" -ForegroundColor White
    foreach ($dev in $pnpPorts) {
        $color = if ($dev.Status -eq "OK") { "Green" } else { "Red" }
        Write-Host "  - Dispositivo: $($dev.Caption) | Estado: $($dev.Status)" -ForegroundColor $color
    }
}

Write-Host "  Puertos COM disponibles en el sistema: $($netPorts -join ', ')" -ForegroundColor Cyan

if ($netPorts.Count -eq 0) {
    Write-Host "`n[ERROR CRITICO] Windows no detecta ningun puerto COM conectado." -ForegroundColor Red
    Write-Host "Verifique que el cable de la bascula este conectado y tenga drivers instalados." -ForegroundColor Yellow
    exit 1
}

# ------------------------------------------------------------------------------
# 3. ESCANEO DE PUERTOS Y CAPTURA
# ------------------------------------------------------------------------------
Write-SubHeader "3. Matriz de Prueba Serial (Baudios y Captura en Vivo)"
Write-Host "IMPORTANTE: Asegurese de tener peso colocado en el plato de la bascula." -ForegroundColor Magenta

$baudRates = @(9600, 4800, 2400, 19200, 1200)
$portsToTest = if ($TargetPort -ne "") { @($TargetPort) } else { $netPorts }
$workingMatches = @()

foreach ($portName in $portsToTest) {
    Write-Host "`n----------------------------------------------------------------" -ForegroundColor Gray
    Write-Host " Explorando puerto: $portName" -ForegroundColor Cyan
    Write-Host "----------------------------------------------------------------" -ForegroundColor Gray

    foreach ($baud in $baudRates) {
        Write-Host "  -> $portName @ $baud baudios... " -NoNewline -ForegroundColor White

        $sp = New-Object System.IO.Ports.SerialPort
        $sp.PortName = $portName
        $sp.BaudRate = $baud
        $sp.Parity = [System.IO.Ports.Parity]::None
        $sp.DataBits = 8
        $sp.StopBits = [System.IO.Ports.StopBits]::One
        $sp.ReadTimeout = 1500
        $sp.WriteTimeout = 500

        try {
            $sp.Open()
        } catch {
            Write-Host "[FALLO APERTURA] $($_.Exception.Message)" -ForegroundColor Red
            break
        }

        $sp.DiscardInBuffer()
        $sp.DiscardOutBuffer()

        $receivedData = ""
        $detectionType = "Ninguna"

        # Fase A: Escucha continua con mascara de 7 bits (ignora bit de paridad)
        Start-Sleep -Milliseconds 600
        if ($sp.BytesToRead -gt 0) {
            $buf = New-Object byte[] ($sp.BytesToRead)
            $cnt = $sp.Read($buf, 0, $buf.Length)
            $chars = @()
            for ($i = 0; $i -lt $cnt; $i++) {
                $b7 = $buf[$i] -band 0x7F
                if ($b7 -ge 32 -and $b7 -le 126) {
                    $chars += [char]$b7
                }
            }
            $receivedData = ($chars -join "").Trim()
            $detectionType = "Transmision Continua (Broadcast)"
        } else {
            # Fase B: Comandos de sondeo
            $pollCmds = @("`r`n", "W`r`n", "P`r`n", [string][char]5)
            foreach ($cmd in $pollCmds) {
                try {
                    $sp.Write($cmd)
                    Start-Sleep -Milliseconds 250
                    if ($sp.BytesToRead -gt 0) {
                        $buf = New-Object byte[] ($sp.BytesToRead)
                        $cnt = $sp.Read($buf, 0, $buf.Length)
                        $chars = @()
                        for ($i = 0; $i -lt $cnt; $i++) {
                            $b7 = $buf[$i] -band 0x7F
                            if ($b7 -ge 32 -and $b7 -le 126) {
                                $chars += [char]$b7
                            }
                        }
                        $receivedData = ($chars -join "").Trim()
                        $detectionType = "Respuesta a Sondeo"
                        break
                    }
                } catch {}
            }
        }

        $sp.Close()

        if (-not [string]::IsNullOrWhiteSpace($receivedData)) {
            $clean = $receivedData
            
            # Buscar formato decimal estandar (ej. 0.250 o 0,250)
            $matchDec = [regex]::Match($clean, "(\d+[\.,]\d+)")
            # Buscar formato de 5 digitos en gramos (ej. 00250 = 0.250 kg de Tecniscale TBG-30 / Torrey / Systel)
            $match5D = [regex]::Match($clean, "(\d{5})")

            if ($matchDec.Success) {
                $pesoNum = $matchDec.Groups[1].Value -replace ",", "."
                Write-Host "[EXITO] Peso: $pesoNum kg ($detectionType)" -ForegroundColor Green
                Write-Host "     Trama decodificada: [$clean]" -ForegroundColor DarkGreen

                $workingMatches += [PSCustomObject]@{
                    Puerto    = $portName
                    Baudios   = $baud
                    TipoModo  = $detectionType
                    PesoLeido = $pesoNum
                }
                break
            } elseif ($match5D.Success) {
                $valGramos = [double]$match5D.Groups[1].Value
                $pesoNum = ($valGramos / 1000.0).ToString("0.000", [System.Globalization.CultureInfo]::InvariantCulture)
                Write-Host "[EXITO TOTAL] Peso detectado: $pesoNum kg (Tecniscale TBG-30 / 5 digitos)" -ForegroundColor Green
                Write-Host "     Trama decodificada: [$clean] -> $valGramos gramos = $pesoNum kg" -ForegroundColor DarkGreen

                $workingMatches += [PSCustomObject]@{
                    Puerto    = $portName
                    Baudios   = $baud
                    TipoModo  = "Tecniscale TBG-30 (5 digitos)"
                    PesoLeido = $pesoNum
                }
                break
            } else {
                Write-Host "[DATOS SIN PESO] [$clean]" -ForegroundColor Yellow
            }
        } else {
            Write-Host "[Sin datos]" -ForegroundColor DarkGray
        }
    }
}

# ------------------------------------------------------------------------------
# 4. RESUMEN Y CONFIGURACION
# ------------------------------------------------------------------------------
Write-Header "RESULTADOS DEL DIAGNOSTICO"

$configPath = Get-OmniBridgeConfigPath

if ($workingMatches.Count -gt 0) {
    Write-Host "Configuraciones funcionales detectadas:`n" -ForegroundColor Green
    $workingMatches | Format-Table -AutoSize

    $best = $workingMatches[0]
    Write-Host "Configuracion recomendada para config.toml:" -ForegroundColor Cyan
    Write-Host "  port = `"$($best.Puerto)`"" -ForegroundColor Yellow
    Write-Host "  baud_rate = $($best.Baudios)" -ForegroundColor Yellow

    if ($configPath) {
        Write-Host "`nArchivo de configuracion: $configPath" -ForegroundColor Gray
        $apply = $AutoFix
        if (-not $apply) {
            $resp = Read-Host "`nDesea actualizar config.toml automaticamente con estos valores? (S/N) [S]"
            if ([string]::IsNullOrWhiteSpace($resp) -or $resp.Trim().ToUpper() -eq "S") {
                $apply = $true
            }
        }

        if ($apply) {
            Write-Host "Actualizando $configPath..." -ForegroundColor Yellow
            $lines = Get-Content $configPath
            $newLines = @()
            $inScale = $false
            foreach ($line in $lines) {
                if ($line -match "^\s*\[scale\]") {
                    $inScale = $true
                    $newLines += $line
                    continue
                }
                if ($inScale -and $line -match "^\s*\[") {
                    $inScale = $false
                }
                if ($inScale -and $line -match "^\s*port\s*=") {
                    $newLines += "port = `"$($best.Puerto)`""
                } elseif ($inScale -and $line -match "^\s*baud_rate\s*=") {
                    $newLines += "baud_rate = $($best.Baudios)"
                } else {
                    $newLines += $line
                }
            }
            Set-Content -Path $configPath -Value $newLines -Encoding UTF8
            Write-Host "[+] Archivo config.toml actualizado exitosamente." -ForegroundColor Green
        }
    }
} else {
    Write-Host "[!] NO SE DETECTO PESO VALIDO EN NINGUN PUERTO." -ForegroundColor Red
    Write-Host "Acciones requeridas:" -ForegroundColor Yellow
    Write-Host "1. Cambie la bascula a modo continuo (Continuous Stream)." -ForegroundColor White
    Write-Host "2. Verifique si el cable requiere adaptador Null-Modem (TX/RX cruzado)." -ForegroundColor White
    Write-Host "3. Asegurese de tener un articulo colocado sobre el plato." -ForegroundColor White
}

# ------------------------------------------------------------------------------
# 5. REANUDAR SERVICIO Y PRUEBA REST
# ------------------------------------------------------------------------------
if ($serviceWasStopped) {
    Write-SubHeader "5. Reanudando Servicio OmniBridge POS"
    Start-Service -Name "OmniBridgePos" -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Write-Host "  [+] Servicio OmniBridgePos reiniciado." -ForegroundColor Green
}

try {
    $health = Invoke-RestMethod -Uri "http://127.0.0.1:8989/health" -TimeoutSec 2 -ErrorAction Stop
    $statusColor = if ($health.scale_status -eq "ready") { "Green" } else { "Yellow" }
    Write-Host "`n[TEST FINAL API]" -ForegroundColor Cyan
    Write-Host "  Puerto Bascula : $($health.scale_port)" -ForegroundColor White
    Write-Host "  Estado Bascula : $($health.scale_status)" -ForegroundColor $statusColor
} catch {}

Write-Host "`nDiagnostico finalizado.`n" -ForegroundColor Cyan
