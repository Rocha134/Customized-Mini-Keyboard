# AI Controller Pro — Windows installer (Claude Desktop + AutoHotkey v2).
# Idempotent, per-user, no admin needed. Run:
#   powershell -ExecutionPolicy Bypass -File .\install-windows.ps1
# Non-interactive (e.g. by an AI agent): -InstallAhk yes|no  -Autostart yes|no
param([string]$InstallAhk = '', [string]$Autostart = '')
$ErrorActionPreference = 'Stop'
$Here    = Split-Path -Parent $MyInvocation.MyCommand.Path
$AppDir  = Join-Path $env:LOCALAPPDATA 'AIControllerPro'
$CfgDir  = Join-Path $env:APPDATA 'AIControllerPro'
$Startup = Join-Path ([Environment]::GetFolderPath('Startup')) 'AI Controller Pro.lnk'
$Log     = Join-Path $AppDir 'install.log'

function Say($m) { Write-Host "==> $m" -ForegroundColor Cyan; if (Test-Path $AppDir) { Add-Content $Log "$(Get-Date -f s) $m" } }
function Ask($q, $preset) {
    if ($preset) { return $preset -match '^(yes|y|s|si|1|true)$' }
    (Read-Host "$q [s/N]") -match '^[sSyY]$'
}

function Find-AHK {
    $candidates = @(
        "$env:ProgramFiles\AutoHotkey\v2\AutoHotkey64.exe",
        "$env:ProgramFiles\AutoHotkey\v2\AutoHotkey.exe",
        "$env:LOCALAPPDATA\Programs\AutoHotkey\v2\AutoHotkey64.exe",
        "$env:LOCALAPPDATA\Programs\AutoHotkey\v2\AutoHotkey.exe"
    )
    foreach ($c in $candidates) { if (Test-Path $c) { return $c } }
    return $null
}

# 1. AutoHotkey v2 (official source: winget package AutoHotkey.AutoHotkey / autohotkey.com)
$ahk = Find-AHK
if (-not $ahk) {
    Write-Host "AutoHotkey v2 no está instalado (gratis, open source: https://www.autohotkey.com)."
    if ((Get-Command winget -ErrorAction SilentlyContinue) -and (Ask "¿Instalarlo ahora con winget (solo para tu usuario)?" $InstallAhk)) {
        winget install --id AutoHotkey.AutoHotkey -e --scope user --accept-package-agreements
        $ahk = Find-AHK
    }
    if (-not $ahk) {
        Write-Host "Instálalo desde https://www.autohotkey.com (versión v2) y vuelve a ejecutar este instalador."
        exit 1
    }
}
New-Item -ItemType Directory -Force $AppDir, $CfgDir | Out-Null
Say "AutoHotkey: $ahk"

# 2. Stop a running copy, then copy files (refreshed every install)
Get-CimInstance Win32_Process -Filter "Name LIKE 'AutoHotkey%'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*AIControllerPro*controller.ahk*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
Copy-Item (Join-Path $Here 'windows\controller.ahk') $AppDir -Force
Copy-Item (Join-Path $Here 'windows\config.ini') (Join-Path $AppDir 'config.default.ini') -Force
$cfg = Join-Path $CfgDir 'config.ini'
if (-not (Test-Path $cfg)) {
    Copy-Item (Join-Path $Here 'windows\config.ini') $cfg
    Say "Configuración creada: $cfg"
} else {
    Say "Configuración existente conservada: $cfg"
}

# 3. Optional autostart (one shortcut, replaced on re-install, never duplicated)
$script = Join-Path $AppDir 'controller.ahk'
if (Ask "¿Arrancar AI Controller Pro automáticamente al iniciar sesión?" $Autostart) {
    $sh = (New-Object -ComObject WScript.Shell).CreateShortcut($Startup)
    $sh.TargetPath = $ahk
    $sh.Arguments = "`"$script`""
    $sh.WorkingDirectory = $AppDir
    $sh.Save()
    Say "Inicio automático activado"
} elseif (Test-Path $Startup) {
    Remove-Item $Startup
    Say "Inicio automático desactivado"
}

# 4. Start now
Start-Process $ahk "`"$script`""
Say "En marcha (icono verde 'H' en la bandeja del sistema)."
Write-Host @"

Prueba: abre Claude Desktop, pulsa NEW CHAT y gira la perilla.
Diagnóstico: Ctrl+Alt+Shift+D, o clic derecho en el icono de la bandeja.
Configuración: $cfg
"@
