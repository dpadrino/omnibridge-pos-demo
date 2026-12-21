#Requires -Version 5.1

param(
    [string]$InstallDir = "",
    [ValidateRange(1, 65535)][int]$Port = 8989
)

$ErrorActionPreference = "Stop"

if ($env:OS -ne "Windows_NT") {
    throw "Este asistente modal solo es compatible con Windows."
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$PackageDir = Split-Path $PSScriptRoot -Parent
if ([string]::IsNullOrWhiteSpace($InstallDir)) {
    $DefaultDir = "C:\PosAgent"
    $ExistingSvc = Get-Service -Name "OmniBridgePos" -ErrorAction SilentlyContinue
    if ($null -ne $ExistingSvc) {
        $NssmCandidate = @(
            (Join-Path $PackageDir "tools\nssm.exe"),
            (Join-Path $PackageDir "installer\tools\nssm.exe"),
            (Join-Path $DefaultDir "tools\nssm.exe")
        ) | Where-Object { Test-Path $_ -PathType Leaf } | Select-Object -First 1
        if ($NssmCandidate) {
            $AppDirRaw = & $NssmCandidate get OmniBridgePos AppDirectory 2>$null
            if ($LASTEXITCODE -eq 0) {
                $CleanAppDir = (($AppDirRaw -join "") -replace "\x00", "").Trim().Trim('"')
                if (-not [string]::IsNullOrWhiteSpace($CleanAppDir)) {
                    $DefaultDir = [IO.Path]::GetFullPath($CleanAppDir)
                }
            }
        }
    }
    $InstallDir = $DefaultDir
}

function Get-OmniBridgeStatusText {
    $svc = Get-Service -Name "OmniBridgePos" -ErrorAction SilentlyContinue
    $hasCfg = Test-Path (Join-Path $InstallDir "config.toml") -PathType Leaf
    $hasLic = Test-Path (Join-Path $InstallDir "license.key") -PathType Leaf
    if ($null -eq $svc) {
        return "Estado: NO INSTALADO | Destino: $InstallDir"
    }
    return "Estado: $($svc.Status) (Actualizacion in-place) | $InstallDir | cfg:$hasCfg lic:$hasLic"
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "OmniBridge POS - Asistente Comercial"
$form.Size = New-Object System.Drawing.Size(520, 440)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false
$form.BackColor = [System.Drawing.Color]::White

$titleLabel = New-Object System.Windows.Forms.Label
$titleLabel.Text = "OmniBridge POS (:8989)"
$titleLabel.Font = New-Object System.Drawing.Font("Segoe UI", 14, [System.Drawing.FontStyle]::Bold)
$titleLabel.Location = New-Object System.Drawing.Point(24, 18)
$titleLabel.Size = New-Object System.Drawing.Size(460, 30)
$form.Controls.Add($titleLabel)

$subLabel = New-Object System.Windows.Forms.Label
$subLabel.Text = "Instalacion, desinstalacion y soporte tecnico de perifericos"
$subLabel.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)
$subLabel.ForeColor = [System.Drawing.Color]::DimGray
$subLabel.Location = New-Object System.Drawing.Point(24, 50)
$subLabel.Size = New-Object System.Drawing.Size(460, 22)
$form.Controls.Add($subLabel)

$statusLabel = New-Object System.Windows.Forms.Label
$statusLabel.Text = Get-OmniBridgeStatusText
$statusLabel.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)
$statusLabel.ForeColor = [System.Drawing.Color]::DarkSlateBlue
$statusLabel.Location = New-Object System.Drawing.Point(24, 82)
$statusLabel.Size = New-Object System.Drawing.Size(460, 24)
$form.Controls.Add($statusLabel)

function New-ActionButton([string]$Text, [int]$Top) {
    $btn = New-Object System.Windows.Forms.Button
    $btn.Text = $Text
    $btn.Font = New-Object System.Drawing.Font("Segoe UI", 10)
    $btn.Location = New-Object System.Drawing.Point(24, $Top)
    $btn.Size = New-Object System.Drawing.Size(456, 38)
    $btn.UseVisualStyleBackColor = $true
    return $btn
}

$btnInstall = New-ActionButton "1. Instalar / Actualizar Servicio OmniBridge POS" 120
$btnUninstall = New-ActionButton "2. Desinstalar Servicio (Conservar datos o Purga Total)" 168
$btnPrinter = New-ActionButton "3. Reparar Impresora POS-80 / Exorcizar Fantasmas" 216
$btnScale = New-ActionButton "4. Reparar Driver de Bascula (CH340 / COM Fantasma)" 264
$btnWeb = New-ActionButton "5. Abrir Asistente Web y Doctor 1-Clic (:8989)" 312

$btnInstall.Add_Click({
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    $hadConfig = Test-Path (Join-Path $InstallDir "config.toml") -PathType Leaf
    $hadLicense = Test-Path (Join-Path $InstallDir "license.key") -PathType Leaf
    try {
        $script = Join-Path $PSScriptRoot "install_windows_service.ps1"
        & powershell -NoProfile -ExecutionPolicy Bypass -File $script -InstallDir $InstallDir -PackageDir $PackageDir -Port $Port -MigrateLegacy
        if ($LASTEXITCODE -ne 0) { throw "El instalador finalizo con codigo $LASTEXITCODE." }
        $statusLabel.Text = Get-OmniBridgeStatusText
        $msg = if ($hadConfig) {
            "Servicio actualizado in-place en $InstallDir y activo en http://127.0.0.1:$Port.`n`n- config.toml: CONSERVADO`n- license.key: $(if ($hadLicense) { 'CONSERVADA' } else { 'No encontrada (modo DEMO)' })`n`nRevise si hay nuevos parametros recomendados en el panel web. Desea abrirlo ahora?"
        } else {
            "Servicio instalado en $InstallDir y activo en http://127.0.0.1:$Port.`n`nIMPORTANTE: Se creo un config.toml nuevo. Debe configurar los parametros iniciales (bascula, impresoras, origenes CORS y admin_key) en el panel web.`n`nDesea abrir el Asistente Web ahora?"
        }
        $open = [System.Windows.Forms.MessageBox]::Show(
            $msg,
            "OmniBridge POS",
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Information
        )
        if ($open -eq [System.Windows.Forms.DialogResult]::Yes) {
            Start-Process "http://127.0.0.1:$Port/#setup-wizard-box"
        }
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            "Error durante la instalacion: $($_.Exception.Message)",
            "OmniBridge POS",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        ) | Out-Null
    } finally {
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
})

$btnUninstall.Add_Click({
    $choice = [System.Windows.Forms.MessageBox]::Show(
        "Desea CONSERVAR config.toml y license.key para una futura reinstalacion?`n`n[Si] = Conservar configuracion y licencia`n[No] = Purga TOTAL (borra configuracion, licencia y logs)`n[Cancelar] = Abortar",
        "Desinstalar OmniBridge POS",
        [System.Windows.Forms.MessageBoxButtons]::YesNoCancel,
        [System.Windows.Forms.MessageBoxIcon]::Question
    )
    if ($choice -eq [System.Windows.Forms.DialogResult]::Cancel) { return }

    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try {
        $script = Join-Path $PSScriptRoot "uninstall_windows_service.ps1"
        if ($choice -eq [System.Windows.Forms.DialogResult]::No) {
            & powershell -NoProfile -ExecutionPolicy Bypass -File $script -InstallDir $InstallDir -PurgeData
        } else {
            & powershell -NoProfile -ExecutionPolicy Bypass -File $script -InstallDir $InstallDir
        }
        $statusLabel.Text = Get-OmniBridgeStatusText
        [System.Windows.Forms.MessageBox]::Show(
            "Desinstalacion completada.",
            "OmniBridge POS",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Information
        ) | Out-Null
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            "Error al desinstalar: $($_.Exception.Message)",
            "OmniBridge POS",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        ) | Out-Null
    } finally {
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
})

$btnPrinter.Add_Click({
    Start-Process -FilePath (Join-Path $PSScriptRoot "printer_health.bat")
})

$btnScale.Add_Click({
    Start-Process -FilePath (Join-Path $PSScriptRoot "fix_scale_driver.bat")
})

$btnWeb.Add_Click({
    Start-Process "http://127.0.0.1:$Port/#setup-wizard-box"
})

$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = "Actualizar Estado"
$btnRefresh.Location = New-Object System.Drawing.Point(24, 362)
$btnRefresh.Size = New-Object System.Drawing.Size(150, 30)
$btnRefresh.Add_Click({ $statusLabel.Text = Get-OmniBridgeStatusText })

$btnClose = New-Object System.Windows.Forms.Button
$btnClose.Text = "Salir"
$btnClose.Location = New-Object System.Drawing.Point(360, 362)
$btnClose.Size = New-Object System.Drawing.Size(120, 30)
$btnClose.Add_Click({ $form.Close() })

$form.Controls.AddRange(@($btnInstall, $btnUninstall, $btnPrinter, $btnScale, $btnWeb, $btnRefresh, $btnClose))
[void]$form.ShowDialog()
