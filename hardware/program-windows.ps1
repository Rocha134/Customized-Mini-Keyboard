# Writes hardware\keymap.yaml (or the file given) into the macropad (USB 1189:8890).
# Requires UsbDk (https://github.com/daynix/UsbDk/releases) — needed by
# ch57x-keyboard-tool on Windows. Only writes the key mapping; no firmware flash.
param([string]$Map = (Join-Path $PSScriptRoot 'keymap.yaml'))
$ErrorActionPreference = 'Stop'
$tool = Join-Path $PSScriptRoot 'bin\ch57x-keyboard-tool.exe'
Get-Content $Map -Raw | & $tool validate
if ($LASTEXITCODE -ne 0) { throw "keymap inválido" }
Get-Content $Map -Raw | & $tool upload
if ($LASTEXITCODE -ne 0) { throw "No se pudo escribir. ¿Está instalado UsbDk y el teclado conectado?" }
Write-Host "Keymap escrito. Desconecta y reconecta el teclado."
