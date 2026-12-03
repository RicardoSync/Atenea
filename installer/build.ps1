# Compila Atenea en release y genera el instalador con Inno Setup.
# Uso (desde la raíz del proyecto):  powershell -ExecutionPolicy Bypass -File installer\build.ps1
# Resultado: build\installer\Atenea-Setup-<versión>.exe

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

# Versión desde pubspec.yaml (p. ej. "version: 0.1.0+1" -> 0.1.0)
$line = Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9.]+)' | Select-Object -First 1
if (-not $line) { throw 'No encontré "version:" en pubspec.yaml' }
$version = $line.Matches[0].Groups[1].Value

# Inno Setup: en PATH o en sus rutas de instalación habituales.
$iscc = (Get-Command iscc.exe -ErrorAction SilentlyContinue).Source
if (-not $iscc) {
    $iscc = @(
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $iscc) {
    throw 'Falta Inno Setup 6. Instálalo con:  winget install JRSoftware.InnoSetup'
}

Write-Host "==> flutter build windows --release ($version)"
flutter build windows --release
if ($LASTEXITCODE -ne 0) { throw 'Falló flutter build' }

Write-Host '==> Inno Setup'
& $iscc "/DAppVersion=$version" installer\atenea.iss
if ($LASTEXITCODE -ne 0) { throw 'Falló Inno Setup' }

$out = Join-Path $root "build\installer\Atenea-Setup-$version.exe"
Write-Host "`nListo: $out"
