# Laboratorio Play.py - preflight (solo lectura).
# Reporta herramientas y dispositivos disponibles. No modifica nada.

[CmdletBinding()]
param(
    [string]$Package = 'com.example.musica_app',
    [string]$Serial
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '_common.ps1')

Write-Host 'Play.py lab - preflight'
Write-Host ('Fecha: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
Write-Host ('Paquete objetivo: ' + $Package)
Write-Host ''

$hasAdb = $false

# --- adb ---
$adb = Resolve-Adb
if (-not $adb) {
    Write-Host '[--] adb no encontrado (PATH / ANDROID_HOME / ANDROID_SDK_ROOT / %LOCALAPPDATA%\Android\Sdk)'
}
else {
    $hasAdb = $true
    Write-Host ('[OK] adb: ' + $adb)
    $ver = Invoke-Adb -Adb $adb -Arguments @('version')
    if ($ver.ExitCode -eq 0) {
        foreach ($line in $ver.Output) {
            if ($line.Trim() -ne '') { Write-Host ('     ' + $line.Trim()) }
        }
    }
    else {
        Write-Host ('     adb version devolvio codigo ' + $ver.ExitCode)
    }

    Write-Host ''
    Write-Host '--- adb devices -l ---'
    $devs = Invoke-Adb -Adb $adb -Arguments @('devices', '-l')
    foreach ($line in $devs.Output) { Write-Host $line }
    if ($devs.ExitCode -ne 0) { Write-Host ('adb devices devolvio codigo ' + $devs.ExitCode) }

    try {
        $target = Resolve-TargetSerial -Adb $adb -Serial $Serial
        Write-Host ('[OK] Serial objetivo: ' + $target)
    }
    catch {
        Write-Host ('[--] ' + $_.Exception.Message)
    }
}

Write-Host ''
Write-Host '--- SDK de Android ---'
$sdk = Get-SdkRoot
if ($sdk) {
    Write-Host ('[OK] SDK: ' + $sdk)
    $pt = Join-Path $sdk 'platform-tools'
    if (Test-Path -LiteralPath $pt -PathType Container) { Write-Host ('     platform-tools: ' + $pt) }
    else { Write-Host '     platform-tools: no existe' }
    $bt = Join-Path $sdk 'build-tools'
    if (Test-Path -LiteralPath $bt -PathType Container) {
        $versions = @(Get-ChildItem -LiteralPath $bt -Directory | Select-Object -ExpandProperty Name)
        if ($versions.Count -gt 0) { Write-Host ('     build-tools: ' + ($versions -join ', ')) }
        else { Write-Host '     build-tools: vacio' }
    }
    else {
        Write-Host '     build-tools: no existe'
    }
}
else {
    Write-Host '[--] SDK no encontrado (ANDROID_HOME / ANDROID_SDK_ROOT / %LOCALAPPDATA%\Android\Sdk)'
}
Write-Host ''

# --- ffmpeg ---
$ffmpeg = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue
if ($null -eq $ffmpeg) { $ffmpeg = Get-Command ffmpeg -ErrorAction SilentlyContinue }
if ($ffmpeg) {
    $ffmpegPath = $ffmpeg.Source
    $out = & $ffmpegPath -version
    $code = $LASTEXITCODE
    if ($code -eq 0 -and $out) {
        Write-Host ('[OK] ffmpeg: ' + $ffmpegPath)
        Write-Host ('     ' + ([string]@($out)[0]).Trim())
    }
    else {
        Write-Host ('[!!] ffmpeg encontrado pero fallo (codigo ' + $code + '): ' + $ffmpegPath)
    }
}
else {
    Write-Host '[--] ffmpeg no encontrado (opcional, necesario para el Lab 3)'
}

# --- java ---
$java = Get-Command java.exe -ErrorAction SilentlyContinue
if ($null -eq $java) { $java = Get-Command java -ErrorAction SilentlyContinue }
if ($java) {
    Write-Host ('[OK] java: ' + $java.Source)
    if ($env:JAVA_HOME) { Write-Host ('     JAVA_HOME: ' + $env:JAVA_HOME) }
    $jr = Invoke-CmdCapture -CommandLine ('"' + $java.Source + '" -version 2>&1')
    if ($jr.Output.Count -gt 0) { Write-Host ('     ' + $jr.Output[0].Trim()) }
    else { Write-Host ('     java -version devolvio codigo ' + $jr.ExitCode) }
    Write-Host '     Nota: para compilar con AGP 9.x se recomienda JDK 17 o superior.'
}
else {
    Write-Host '[--] java no encontrado en PATH'
}

# --- gradle ---
$gradle = Get-Command gradle.bat -ErrorAction SilentlyContinue
if ($null -eq $gradle) { $gradle = Get-Command gradle -ErrorAction SilentlyContinue }
if ($gradle) {
    Write-Host ('[OK] gradle: ' + $gradle.Source)
    $gr = Invoke-CmdCapture -CommandLine ('"' + $gradle.Source + '" --version 2>&1')
    foreach ($line in $gr.Output) {
        if ($line -match 'Gradle\s+[0-9]') { Write-Host ('     ' + $line.Trim()); break }
    }
}
else {
    Write-Host '[--] gradle no encontrado en PATH (Android Studio puede usar su propia distribucion)'
}
$repoRoot = Get-LabRoot
$wrapper = Join-Path $repoRoot 'android\gradlew.bat'
if (Test-Path -LiteralPath $wrapper -PathType Leaf) {
    Write-Host ('[OK] wrapper Flutter: ' + $wrapper)
}

# --- flutter ---
$flutter = Get-Command flutter.bat -ErrorAction SilentlyContinue
if ($null -eq $flutter) { $flutter = Get-Command flutter -ErrorAction SilentlyContinue }
if ($flutter) {
    Write-Host ('[OK] flutter: ' + $flutter.Source)
    $fr = Invoke-CmdCapture -CommandLine ('"' + $flutter.Source + '" --version 2>&1')
    if ($fr.Output.Count -gt 0) {
        Write-Host ('     ' + $fr.Output[0].Trim())
        foreach ($line in $fr.Output) {
            if ($line -match 'Dart\s+[0-9]') { Write-Host ('     ' + $line.Trim()); break }
        }
    }
    else {
        Write-Host ('     flutter --version devolvio codigo ' + $fr.ExitCode)
    }
}
else {
    Write-Host '[--] flutter no encontrado en PATH'
}

# --- apksigner ---
$apksigner = Find-BuildTool -Name 'apksigner'
if ($apksigner) {
    Write-Host ('[OK] apksigner: ' + $apksigner)
    $out = & $apksigner --version
    $code = $LASTEXITCODE
    if ($out) { Write-Host ('     version: ' + ([string]@($out)[0]).Trim()) }
    if ($code -ne 0) { Write-Host ('     apksigner --version devolvio codigo ' + $code) }
}
else {
    Write-Host '[--] apksigner no encontrado (instala Android SDK Build-Tools; necesario en el Lab 4)'
}

Write-Host ''
if ($hasAdb) { exit 0 } else { exit 1 }
