; Script de Instalación Automatizada para OmniBridge POS
; Genera el instalador profesional universal OmniBridgePOS_Setup.exe
; Compatible con instalación gráfica (asistente) e instalación desatendida (/VERYSILENT)

#define MyAppName "OmniBridge POS"
#define MyAppVersion "1.2.3"
#define MyAppPublisher "Darwin Padrino"
#define MyAppURL "https://github.com/dpadrino/pos-peripherals-agent"
#define MyAppExeName "pos-peripherals-agent.exe"
#ifndef AgentBinary
#define AgentBinary "..\target\release\pos-peripherals-agent.exe"
#endif

[Setup]
AppId={{C8E68192-3B4A-4217-91B1-FE22D884A911}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={autopf}\OmniBridgePOS
DisableDirPage=no
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=no
PrivilegesRequired=admin
OutputDir=output
OutputBaseFilename=OmniBridgePOS_Setup_v1.2.3
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
LicenseFile=..\LICENSE.txt

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "lockdefaultprinter"; Description: "Fijar impresora predeterminada (desactivar gestión automática de Windows)"; GroupDescription: "Optimización de Estación POS:"
Name: "fixch340"; Description: "Ejecutar blindaje de driver de báscula CH340 al finalizar"; GroupDescription: "Optimización de Estación POS:"; Flags: unchecked

[Icons]
Name: "{group}\{#MyAppName} - Asistente de Mantenimiento (Wizard)"; Filename: "{app}\scripts\OmniBridge_Wizard.bat"
Name: "{group}\{#MyAppName} - Asistente de Configuración"; Filename: "http://127.0.0.1:8989/#setup-wizard-box"
Name: "{group}\{#MyAppName} - Salud de Impresora POS-80"; Filename: "{app}\scripts\printer_health.bat"
Name: "{group}\{#MyAppName} - Reparador de Drivers de Báscula"; Filename: "{app}\scripts\fix_scale_driver.bat"
Name: "{group}\{#MyAppName} - Diagnóstico de Báscula"; Filename: "{app}\scripts\diagnose_scale.bat"
Name: "{commondesktop}\{#MyAppName} - Asistente de Mantenimiento"; Filename: "{app}\scripts\OmniBridge_Wizard.bat"; Tasks: desktopicon
Name: "{commondesktop}\{#MyAppName} - Configuración de Periféricos"; Filename: "http://127.0.0.1:8989/#setup-wizard-box"; Tasks: desktopicon

[Files]
; Binario principal en Rust
Source: "{#AgentBinary}"; DestDir: "{app}"; Flags: ignoreversion
; Licencia comercial EULA
Source: "..\LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion
; Inventario de licencias de terceros
Source: "..\docs\THIRD_PARTY_LICENSES.md"; DestDir: "{app}"; Flags: ignoreversion
; Referencias verificables a fuentes de terceros
Source: "..\docs\THIRD_PARTY_SOURCES.md"; DestDir: "{app}"; Flags: ignoreversion
; Archivo de configuración base (solo se copia si no existe previamente para preservar ajustes)
Source: "..\config.example.toml"; DestDir: "{app}"; DestName: "config.toml"; Flags: onlyifdoesntexist uninsneveruninstall
; Documentación técnica para soporte en sitio
Source: "..\docs\GUIA_TECNICA_CONFIGURACION_Y_OPERACION.md"; DestDir: "{app}\docs"; Flags: ignoreversion
Source: "..\docs\WINDOWS_SCALE_AND_PRINTER_POE.md"; DestDir: "{app}\docs"; Flags: ignoreversion
; Herramienta de servicio NSSM de 64 bits para ejecución permanente en segundo plano
Source: "tools\nssm.exe"; DestDir: "{app}\tools"; Flags: ignoreversion
; Visor silencioso SumatraPDF
Source: "tools\SumatraPDF.exe"; DestDir: "{app}\tools"; Flags: ignoreversion
Source: "..\scripts\install_windows_service.ps1"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\uninstall_windows_service.ps1"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\diagnose_service.ps1"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\diagnose_scale.ps1"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\diagnose_scale.bat"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\fix_scale_driver.ps1"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\fix_scale_driver.bat"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\printer_health.ps1"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\printer_health.bat"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\omnibridge_wizard.ps1"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\OmniBridge_Wizard.bat"; DestDir: "{app}\scripts"; Flags: ignoreversion

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows NT\CurrentVersion\Windows"; ValueType: dword; ValueName: "LegacyDefaultPrinterMode"; ValueData: "1"; Tasks: lockdefaultprinter

[Run]
; Opcional: Blindaje de driver de báscula CH340 si fue marcado en el asistente
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\scripts\fix_scale_driver.ps1"" -FixCh340"; Tasks: fixch340; Flags: waituntilterminated
; 4. Firewall: NO se abren puertos entrantes. Instalación estándar = Modo A (host 127.0.0.1),
;    el agente solo es accesible desde esta misma caja. Para Modo B (red local con api_key),
;    crear manualmente una regla restringida a la subred de la tienda (ver DEPLOYMENT_GUIDE §6.3).
; 5. Opcional: Abrir el dashboard de verificación al finalizar
Filename: "http://127.0.0.1:8989/#setup-wizard-box"; Flags: shellexec runasoriginaluser postinstall nowait; Description: "Abrir Asistente de Configuración y Doctor 1-Clic en el navegador"

[UninstallRun]
; Detener y remover el servicio de Windows
Filename: "{app}\tools\nssm.exe"; Parameters: "stop OmniBridgePos"; Flags: runhidden
Filename: "{app}\tools\nssm.exe"; Parameters: "remove OmniBridgePos confirm"; Flags: runhidden
; Remover reglas del Firewall creadas por instaladores anteriores a v1.1.1 (inofensivo si no existen)
Filename: "netsh.exe"; Parameters: "advfirewall firewall delete rule name=""OmniBridge POS 8989"""; Flags: runhidden
Filename: "netsh.exe"; Parameters: "advfirewall firewall delete rule name=""OmniBridge POS 8002"""; Flags: runhidden
Filename: "netsh.exe"; Parameters: "advfirewall firewall delete rule name=""OmniBridge POS 8003"""; Flags: runhidden

[Code]
var
  PreviousBinary: String;
  AgentPort: Integer;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Code: Integer;
  Binary: String;
begin
  Result := '';
  AgentPort := StrToIntDef(ExpandConstant('{param:AGENTPORT|8989}'), 0);
  if (AgentPort < 1) or (AgentPort > 65535) then
  begin
    Result := 'AGENTPORT debe ser un entero entre 1 y 65535.';
    Exit;
  end;
  Binary := ExpandConstant('{app}\{#MyAppExeName}');
  if not Exec(ExpandConstant('{sys}\sc.exe'), 'query OmniBridgePos', '', SW_HIDE, ewWaitUntilTerminated, Code) then
  begin
    Result := 'No se pudo consultar el servicio existente.';
    Exit;
  end;
  if (Code <> 0) and (Code <> 1060) then
  begin
    Result := 'La consulta del servicio fallo; no se reemplazaran archivos.';
    Exit;
  end;
  if Code = 0 then
  begin
    if not Exec(ExpandConstant('{app}\tools\nssm.exe'), 'stop OmniBridgePos', '', SW_HIDE, ewWaitUntilTerminated, Code) or (Code <> 0) then
    begin
      Result := 'No se pudo detener el servicio antes de actualizar. Use el instalador PowerShell para recuperar una instancia detenida.';
      Exit;
    end;
  end;
  if FileExists(Binary) then
  begin
    PreviousBinary := Binary + '.previous-' + GetDateTimeString('yyyymmddhhnnss', '-', ':');
    if not FileCopy(Binary, PreviousBinary, True) then
      Result := 'No se pudo respaldar el binario. El servicio puede estar detenido; reinicielo manualmente.';
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Code: Integer;
  Params: String;
begin
  if CurStep = ssPostInstall then
  begin
    Params := '-NoProfile -ExecutionPolicy Bypass -File "' + ExpandConstant('{app}\scripts\install_windows_service.ps1') +
      '" -InstallDir "' + ExpandConstant('{app}') + '" -Port ' + IntToStr(AgentPort) + ' -MigrateLegacy';
    if not Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'), Params, '', SW_HIDE, ewWaitUntilTerminated, Code) or (Code <> 0) then
    begin
      if PreviousBinary <> '' then
      begin
        if not Exec(ExpandConstant('{app}\tools\nssm.exe'), 'stop OmniBridgePos', '', SW_HIDE, ewWaitUntilTerminated, Code) or (Code <> 0) then
          RaiseException('Actualizacion fallida; no se pudo detener el servicio para recuperar. Respaldo: ' + PreviousBinary);
        if not FileCopy(PreviousBinary, ExpandConstant('{app}\{#MyAppExeName}'), False) then
          RaiseException('Actualizacion fallida; restauracion fallida. Respaldo: ' + PreviousBinary);
      end;
      RaiseException('Instalacion fallida; revise el diagnostico y los respaldos antes de reiniciar. No se certifica disponibilidad.');
    end;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Code: Integer;
  PurgeParam: String;
  KeepData: Boolean;
begin
  if CurUninstallStep = usUninstall then
  begin
    Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM pos-peripherals-agent.exe', '', SW_HIDE, ewWaitUntilTerminated, Code);
  end
  else if CurUninstallStep = usPostUninstall then
  begin
    PurgeParam := ExpandConstant('{param:PURGE|0}');
    KeepData := True;
    if PurgeParam = '1' then
      KeepData := False
    else if not UninstallSilent then
    begin
      if MsgBox('¿Desea CONSERVAR su configuración (config.toml) y licencia (license.key) para una futura reinstalación?', mbConfirmation, MB_YESNO) = IDNO then
        KeepData := False;
    end;

    DeleteFile(ExpandConstant('{app}\.install-lock'));
    if not KeepData then
    begin
      DeleteFile(ExpandConstant('{app}\config.toml'));
      DeleteFile(ExpandConstant('{app}\config.toml.bak'));
      DeleteFile(ExpandConstant('{app}\license.key'));
      DelTree(ExpandConstant('{app}'), True, True, True);
    end;
  end;
end;
