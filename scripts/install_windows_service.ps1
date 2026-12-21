# Install/update NSSM without replacing local configuration or licensing data.
param(
    [string]$InstallDir = "C:\PosAgent",
    [string]$PackageDir = "",
    [ValidateRange(1, 65535)][int]$Port = 8989,
    [switch]$MigrateLegacy
)
$ErrorActionPreference = "Stop"
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { throw "Run PowerShell as Administrator." }
if ([string]::IsNullOrWhiteSpace($PackageDir)) {
    $PackageDir = Split-Path $PSScriptRoot -Parent
}
$InstallDir = [IO.Path]::GetFullPath($InstallDir)
$SourceExe = Join-Path $PackageDir "pos-peripherals-agent.exe"
$TargetExe = Join-Path $InstallDir "pos-peripherals-agent.exe"
$TargetConfig = Join-Path $InstallDir "config.toml"
$SourceConfig = Join-Path $PackageDir "config.toml"
if (-not (Test-Path $SourceConfig -PathType Leaf)) { $SourceConfig = Join-Path $PackageDir "config.example.toml" }
$SourceTools = Join-Path $PackageDir "tools"
if (-not (Test-Path (Join-Path $SourceTools "nssm.exe") -PathType Leaf)) {
    $SourceTools = Join-Path $PackageDir "installer\tools"
}
if (-not (Test-Path $SourceExe -PathType Leaf)) { throw "Package binary missing: $SourceExe" }
if (-not (Test-Path (Join-Path $SourceTools "nssm.exe") -PathType Leaf)) { throw "Package NSSM missing." }
if (-not (Test-Path $TargetConfig -PathType Leaf) -and -not (Test-Path $SourceConfig -PathType Leaf)) { throw "Initial configuration missing." }
if (-not (Test-Path (Join-Path $PSScriptRoot "diagnose_service.ps1") -PathType Leaf)) { throw "Diagnostic script missing." }

function Invoke-Nssm([string[]]$Arguments) {
    & $NssmExe @Arguments | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "NSSM failed: $($Arguments[0]) (exit $LASTEXITCODE)" }
}
New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
$Lock = Join-Path $InstallDir ".install-lock"
if (Test-Path $Lock) { throw "Another install or stale .install-lock requires operator review." }
# FileMode.CreateNew also rejects a racing installer.
$LockHandle = [IO.File]::Open($Lock, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    $Backup = Join-Path $InstallDir ("install-backup-" + [Guid]::NewGuid().ToString("N"))
$Stopped = $false
$ExistingService = @()
$HadExistingConfig = Test-Path $TargetConfig -PathType Leaf
$HadExistingLicense = Test-Path (Join-Path $InstallDir "license.key") -PathType Leaf
$NssmExe = Join-Path $SourceTools "nssm.exe"
try {
    $LegacyService = Get-Service -Name "PosPeripheralsAgent" -ErrorAction SilentlyContinue
    if ($null -ne $LegacyService) {
        Write-Host "Deteniendo y deshabilitando servicio legacy 'PosPeripheralsAgent'..." -ForegroundColor Yellow
        Stop-Service -Name "PosPeripheralsAgent" -Force -ErrorAction SilentlyContinue
        & sc.exe config "PosPeripheralsAgent" start= disabled | Out-Null
    }
    $ExistingService = @(Get-Service | Where-Object Name -eq "OmniBridgePos")
    if ($ExistingService.Count -gt 0) {
        $PreviousDirectory = & $NssmExe get OmniBridgePos AppDirectory
        if ($LASTEXITCODE -ne 0) { throw "Existing service is not accessible through NSSM." }
        $PreviousApplication = & $NssmExe get OmniBridgePos Application
        if ($LASTEXITCODE -ne 0) { throw "Cannot inspect existing service application." }
        $CleanPrevDir = (($PreviousDirectory -join "") -replace "\x00", "").Trim().Trim('"')
        $CleanPrevApp = (($PreviousApplication -join "") -replace "\x00", "").Trim().Trim('"')
        if ([IO.Path]::GetFullPath($CleanPrevDir) -ne $InstallDir -or
            [IO.Path]::GetFullPath($CleanPrevApp) -ne $TargetExe) {
            if (-not $MigrateLegacy) {
                throw "Existing service uses another directory/application; migrate it explicitly, not through this installer."
            }
            Write-Host "Migrando configuracion y licencia desde '$CleanPrevDir' hacia '$InstallDir'..." -ForegroundColor Yellow
            Stop-Service -Name OmniBridgePos -Force -ErrorAction SilentlyContinue
            (Get-Service OmniBridgePos).WaitForStatus("Stopped", [TimeSpan]::FromSeconds(30))
            foreach ($fileName in @("config.toml", "license.key")) {
                $prevFile = Join-Path $CleanPrevDir $fileName
                $destFile = Join-Path $InstallDir $fileName
                if ((Test-Path $prevFile -PathType Leaf) -and -not (Test-Path $destFile -PathType Leaf)) {
                    Copy-Item $prevFile $destFile
                }
            }
        }
    }
    New-Item -ItemType Directory -Path $Backup | Out-Null
    # Preserve ACLs restricting recovery files to administrators and SYSTEM.
    & icacls.exe $Backup /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Cannot secure backup directory." }
    if (Test-Path $TargetExe -PathType Leaf) { Copy-Item $TargetExe (Join-Path $Backup "pos-peripherals-agent.exe") }
    if (Test-Path $TargetConfig -PathType Leaf) { Copy-Item $TargetConfig (Join-Path $Backup "config.toml") }
    $ExistingLicensePath = Join-Path $InstallDir "license.key"
    if (Test-Path $ExistingLicensePath -PathType Leaf) { Copy-Item $ExistingLicensePath (Join-Path $Backup "license.key") }
    foreach ($Tool in @("nssm.exe", "SumatraPDF.exe")) {
        $PreviousTool = Join-Path $InstallDir "tools\$Tool"
        if (Test-Path $PreviousTool -PathType Leaf) { Copy-Item $PreviousTool (Join-Path $Backup $Tool) }
    }
    if ($ExistingService.Count -gt 0) {
        Stop-Service -Name OmniBridgePos
        (Get-Service OmniBridgePos).WaitForStatus("Stopped", [TimeSpan]::FromSeconds(30))
    }
    Get-Process -Name "pos-peripherals-agent" -ErrorAction SilentlyContinue | Where-Object {
        $_.Path -and ([IO.Path]::GetFullPath($_.Path) -eq $TargetExe)
    } | Stop-Process -Force -ErrorAction SilentlyContinue
    $Stopped = $true
    if ([IO.Path]::GetFullPath($SourceExe) -ne $TargetExe) { Copy-Item $SourceExe $TargetExe -Force }
    if (-not (Test-Path $TargetConfig -PathType Leaf)) { Copy-Item $SourceConfig $TargetConfig }
    $TargetLicense = Join-Path $InstallDir "license.key"
    $SourceLicense = Join-Path $PackageDir "license.key"
    if (-not (Test-Path $TargetLicense) -and (Test-Path $SourceLicense -PathType Leaf)) { Copy-Item $SourceLicense $TargetLicense }
    # .master_key is never copied, regenerated or removed by this installer.
    $ToolsDir = Join-Path $InstallDir "tools"
    New-Item -ItemType Directory -Path $ToolsDir -Force | Out-Null
    foreach ($Tool in @("nssm.exe", "SumatraPDF.exe")) {
        $SourceTool = Join-Path $SourceTools $Tool
        $TargetTool = Join-Path $ToolsDir $Tool
        if ((Test-Path $SourceTool -PathType Leaf) -and ([IO.Path]::GetFullPath($SourceTool) -ne $TargetTool)) {
            Copy-Item $SourceTool $TargetTool -Force
        }
    }
    $TargetScriptsDir = Join-Path $InstallDir "scripts"
    if ([IO.Path]::GetFullPath($PSScriptRoot) -ne [IO.Path]::GetFullPath($TargetScriptsDir)) {
        New-Item -ItemType Directory -Path $TargetScriptsDir -Force | Out-Null
        Get-ChildItem -Path $PSScriptRoot -File -ErrorAction SilentlyContinue | Where-Object {
            $_.Extension -in @(".ps1", ".bat")
        } | ForEach-Object {
            Copy-Item $_.FullName (Join-Path $TargetScriptsDir $_.Name) -Force
        }
    }
    $NssmExe = Join-Path $ToolsDir "nssm.exe"
    if ($ExistingService.Count -eq 0) { Invoke-Nssm @("install", "OmniBridgePos", $TargetExe) }
    Invoke-Nssm @("set", "OmniBridgePos", "Application", $TargetExe)
    Invoke-Nssm @("set", "OmniBridgePos", "AppDirectory", $InstallDir)
    Invoke-Nssm @("set", "OmniBridgePos", "Start", "SERVICE_AUTO_START")
    Invoke-Nssm @("set", "OmniBridgePos", "AppRestartDelay", "3000")
    Start-Service OmniBridgePos
    & (Join-Path $PSScriptRoot "diagnose_service.ps1") -Port $Port -WaitForStartup
    if ($LASTEXITCODE -ne 0) { throw "Startup diagnostic failed." }
    Write-Host "Service installed: manager running and HTTP live. Hardware not certified."
    Write-Host "Recovery files retained at $Backup"
    $ModeLabel = if ($ExistingService.Count -gt 0 -or $HadExistingConfig) { "Actualizacion in-place" } else { "Instalacion nueva" }
    Write-Host "Modo: $ModeLabel | Carpeta: $InstallDir" -ForegroundColor Cyan
    if ($HadExistingConfig) {
        Write-Host "config.toml: CONSERVADO (parametros previos intactos)." -ForegroundColor Green
    } else {
        Write-Host "config.toml: CREADO NUEVO — ACCION REQUERIDA: configure los parametros en http://127.0.0.1:$Port/#setup-wizard-box" -ForegroundColor Yellow
    }
    if ($HadExistingLicense -or (Test-Path $TargetLicense -PathType Leaf)) {
        Write-Host "license.key: CONSERVADA." -ForegroundColor Green
    } else {
        Write-Host "license.key: NO ENCONTRADA — operando en modo DEMO." -ForegroundColor Yellow
    }
    $ConfigText = Get-Content -Path $TargetConfig -Raw -ErrorAction SilentlyContinue
    if ($ConfigText -notmatch '(?m)^\s*admin_key\s*=\s*"[^"]{32,}"') {
        Write-Host "AVISO: admin_key no configurada en config.toml. Definela para habilitar el panel administrativo." -ForegroundColor Yellow
    }
} catch {
    Write-Error -ErrorAction Continue "Installation FAILED. Recovery files: $Backup. $($_.Exception.Message)"
    $OldExe = Join-Path $Backup "pos-peripherals-agent.exe"
    if ($Stopped) {
        try {
            $Service = @(Get-Service | Where-Object Name -eq "OmniBridgePos")
            if ($Service.Count -gt 0) {
                Stop-Service OmniBridgePos
                (Get-Service OmniBridgePos).WaitForStatus("Stopped", [TimeSpan]::FromSeconds(30))
            }
            if (Test-Path $OldExe -PathType Leaf) {
                Copy-Item $OldExe $TargetExe -Force
                foreach ($Tool in @("nssm.exe", "SumatraPDF.exe")) {
                    $PreviousTool = Join-Path $Backup $Tool
                    if (Test-Path $PreviousTool -PathType Leaf) { Copy-Item $PreviousTool (Join-Path $InstallDir "tools\$Tool") -Force }
                }
                if ($ExistingService.Count -gt 0) {
                    Start-Service OmniBridgePos
                    & (Join-Path $PSScriptRoot "diagnose_service.ps1") -Port $Port -WaitForStartup
                    if ($LASTEXITCODE -ne 0) { throw "Previous service not live." }
                }
                Write-Host "Previous binary restored; installation remains FAILED."
            } else {
                Write-Error -ErrorAction Continue "No previous binary; failed installation left stopped."
            }
        } catch {
            Write-Error -ErrorAction Continue "Rollback FAILED: $($_.Exception.Message). Restore manually from $Backup."
        }
    }
    exit 1
} finally {
    $LockHandle.Dispose()
    Remove-Item -LiteralPath $Lock
}
