# Laboratorio Play.py - inspeccion de solo lectura.
# No modifica el dispositivo ni la app. Recopila datos para evidencia sanitizada.

[CmdletBinding()]
param(
    [string]$Package = 'com.example.musica_app',
    [string]$Serial
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '_common.ps1')

function Write-Section {
    param([string]$Title)
    Write-Host ''
    Write-Host ('== ' + $Title + ' ==')
}

$adb = Resolve-Adb
if (-not $adb) {
    Write-Host '[!!] adb no encontrado. Revisa ANDROID_HOME / ANDROID_SDK_ROOT / %LOCALAPPDATA%\Android\Sdk o agrega platform-tools al PATH.'
    exit 1
}

try {
    $target = Resolve-TargetSerial -Adb $adb -Serial $Serial
}
catch {
    Write-Host ('[!!] ' + $_.Exception.Message)
    exit 1
}

Write-Host 'Play.py lab - inspect-playpy (solo lectura)'
Write-Host ('Paquete: ' + $Package)
Write-Host ('Serial : ' + $target)
Write-Host ('adb    : ' + $adb)

Write-Section 'Dispositivo'
foreach ($prop in @('ro.product.model', 'ro.build.version.release', 'ro.build.version.sdk', 'ro.product.cpu.abi')) {
    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'getprop', $prop)
    $value = ''
    if ($r.Output.Count -gt 0) { $value = ($r.Output -join ' ').Trim() }
    Write-Host ($prop + ' = ' + $value)
}

Write-Section ('Paquete ' + $Package + ' (pm path / dumpsys package)')
$installed = $false
$pmPath = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'pm', 'path', $Package)
if ($pmPath.ExitCode -eq 0 -and (($pmPath.Output -join "`n") -match 'package:')) {
    $installed = $true
    foreach ($line in $pmPath.Output) { Write-Host $line.Trim() }
}
else {
    Write-Host '[--] El paquete no aparece instalado o pm path fallo.'
}

$versionName = ''
$versionCode = ''
$minSdk = ''
$targetSdk = ''
$flags = ''
$codePath = ''
$resourcePath = ''
$dp = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'dumpsys', 'package', $Package)
if ($dp.ExitCode -eq 0) {
    foreach ($line in $dp.Output) {
        if ($line -match '\bversionName=(\S+)') { $versionName = $Matches[1] }
        if ($line -match '\bversionCode=(\d+)') { $versionCode = $Matches[1] }
        if ($line -match '\bminSdk=(\d+)') { $minSdk = $Matches[1] }
        if ($line -match '\btargetSdk=(\d+)') { $targetSdk = $Matches[1] }
        if ($line -match '^\s*flags=\[(.*)\]') { $flags = $Matches[1] }
        if ($line -match '^\s*codePath=(.+)$') { $codePath = $Matches[1].Trim() }
        if ($line -match '^\s*resourcePath=(.+)$') { $resourcePath = $Matches[1].Trim() }
    }
    Write-Host ('versionName    : ' + $versionName)
    Write-Host ('versionCode    : ' + $versionCode)
    Write-Host ('minSdk/targetSdk: ' + $minSdk + ' / ' + $targetSdk)
    Write-Host ('flags          : [' + $flags + ']')
    Write-Host ('codePath       : ' + $codePath)
    Write-Host ('resourcePath   : ' + $resourcePath)
    if ($flags -match 'DEBUGGABLE') { Write-Host '[OK] Build depurable (DEBUGGABLE): run-as deberia funcionar.' }
    else { Write-Host '[--] La build no es DEBUGGABLE: run-as no funcionara (usa flutter run en debug).' }
}
else {
    Write-Host ('[--] dumpsys package devolvio codigo ' + $dp.ExitCode)
}

$canRunAs = $false
Write-Section 'run-as: shared_prefs'
$prefsLs = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'ls', '-l', 'shared_prefs')
if ($prefsLs.ExitCode -ne 0) {
    Write-Host '[--] run-as fallo. Causas tipicas: la app no es debug, no esta instalada o el paquete no coincide.'
}
else {
    $canRunAs = $true
    if ($prefsLs.Output.Count -eq 0) { Write-Host '(shared_prefs vacio o inexistente)' }
    foreach ($line in $prefsLs.Output) { Write-Host $line }

    $prefsCat = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'cat', 'shared_prefs/FlutterSharedPreferences.xml')
    if ($prefsCat.ExitCode -eq 0) {
        Write-Host ''
        Write-Host '--- FlutterSharedPreferences.xml ---'
        foreach ($line in $prefsCat.Output) { Write-Host $line }
    }
    else {
        Write-Host '[--] No se pudo leer shared_prefs/FlutterSharedPreferences.xml (abre la app y reproduce una pista primero).'
    }
}

Write-Section 'files/ y conteo de files/portadas'
if ($canRunAs) {
    $filesLs = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'ls', '-la', 'files')
    if ($filesLs.ExitCode -eq 0) {
        if ($filesLs.Output.Count -eq 0) { Write-Host '(files vacio)' }
        foreach ($line in $filesLs.Output) { Write-Host $line }
    }
    else {
        Write-Host '[--] No se pudo listar files/.'
    }

    $covers = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'ls', 'files/portadas')
    if ($covers.ExitCode -eq 0) {
        $names = @($covers.Output | Where-Object { $_.Trim() -ne '' })
        Write-Host ('Conteo files/portadas: ' + $names.Count)
    }
    else {
        Write-Host 'Conteo files/portadas: 0 (directorio inexistente o sin acceso)'
    }
}
else {
    Write-Host '[--] Omitido: run-as no disponible.'
}

Write-Section 'Memoria (dumpsys meminfo: TOTAL PSS / TOTAL RSS)'
$mem = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'dumpsys', 'meminfo', $Package)
if ($mem.ExitCode -eq 0) {
    $totals = @($mem.Output | Where-Object { $_ -match 'TOTAL' })
    if ($totals.Count -eq 0) {
        Write-Host '[--] Sin lineas TOTAL (proceso no en ejecucion o salida inesperada).'
    }
    else {
        foreach ($line in $totals) { Write-Host $line.Trim() }
    }
}
else {
    Write-Host ('[--] dumpsys meminfo devolvio codigo ' + $mem.ExitCode)
}

Write-Section 'Sesion de medios (dumpsys media_session)'
$ms = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'dumpsys', 'media_session')
if ($ms.ExitCode -eq 0) {
    $lines = @($ms.Output)
    $show = [bool[]]::new($lines.Count)
    $hits = 0
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if (($lines[$i] -match [regex]::Escape($Package)) -or ($lines[$i] -match 'AudioService') -or ($lines[$i] -match 'com\.ryanheise')) {
            $hits++
            $start = [Math]::Max(0, $i - 8)
            $end = [Math]::Min($lines.Count - 1, $i + 25)
            for ($j = $start; $j -le $end; $j++) { $show[$j] = $true }
        }
    }
    if ($hits -eq 0) {
        Write-Host ('[--] Sin coincidencias para ' + $Package + ' ni AudioService en media_session.')
    }
    else {
        for ($j = 0; $j -lt $lines.Count; $j++) {
            if ($show[$j]) { Write-Host $lines[$j] }
        }
    }
}
else {
    Write-Host ('[--] dumpsys media_session devolvio codigo ' + $ms.ExitCode)
}

Write-Section 'Firma del APK release (laboratorio)'
$repoRoot = Get-LabRoot
$apk = Join-Path $repoRoot 'build\app\outputs\flutter-apk\app-release.apk'
if (-not (Test-Path -LiteralPath $apk -PathType Leaf)) {
    Write-Host ('[--] No existe: ' + $apk)
    Write-Host '     Genera el APK release con: flutter build apk --release'
}
else {
    $size = (Get-Item -LiteralPath $apk).Length
    Write-Host ('APK: ' + $apk + ' (' + (Format-Bytes -Bytes $size) + ')')
    $apksigner = Find-BuildTool -Name 'apksigner'
    if (-not $apksigner) {
        Write-Host '[--] apksigner no encontrado en PATH ni en build-tools del SDK.'
    }
    else {
        $out = & $apksigner verify --print-certs $apk
        $code = $LASTEXITCODE
        if ($out) {
            foreach ($line in @($out)) { Write-Host ([string]$line) }
        }
        if ($code -ne 0) {
            Write-Host ('[!!] apksigner verify devolvio codigo ' + $code)
        }
        else {
            $joined = @($out) -join "`n"
            if ($joined -match 'CN=Android Debug') {
                Write-Host '[OK] La firma coincide con la esperada: CN=Android Debug'
            }
            else {
                Write-Host '[!!] La firma NO coincide con CN=Android Debug (revisa signingConfig del build release).'
            }
        }
    }
}

Write-Host ''
exit 0
