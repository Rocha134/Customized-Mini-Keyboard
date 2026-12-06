# Removes only AI Controller Pro. AutoHotkey itself is kept.
#   powershell -ExecutionPolicy Bypass -File .\uninstall-windows.ps1
param([string]$RemoveConfig = '')
$ErrorActionPreference = 'Stop'
$AppDir  = Join-Path $env:LOCALAPPDATA 'AIControllerPro'
$CfgDir  = Join-Path $env:APPDATA 'AIControllerPro'
$Startup = Join-Path ([Environment]::GetFolderPath('Startup')) 'AI Controller Pro.lnk'

Get-CimInstance Win32_Process -Filter "Name LIKE 'AutoHotkey%'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*AIControllerPro*controller.ahk*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
if (Test-Path $Startup) { Remove-Item $Startup }
if (Test-Path $AppDir)  { Remove-Item $AppDir -Recurse -Force }
if ((Test-Path $CfgDir) -and (($(if ($RemoveConfig) { $RemoveConfig } else { Read-Host "¿Borrar también tu configuración? [s/N]" })) -match '^([sSyY]|yes)$')) {
    Remove-Item $CfgDir -Recurse -Force
}
Write-Host "Listo. AutoHotkey sigue instalado; desinstálalo desde Configuración > Aplicaciones si ya no lo usas."
