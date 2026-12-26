# Laboratorio Play.py - inyecta una cola de reproduccion en una build debug propia.
# Solo debe usarse en emulador o dispositivo propio con la app compilada en debug.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Mp3,
    [string]$Package = 'com.example.musica_app',
    [string]$Serial,
    [switch]$Yes
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '_common.ps1')

function Assert-AdbOk {
    param(
        [Parameter(Mandatory = $true)]$Result,
        [Parameter(Mandatory = $true)][string]$Message
    )
    if ($Result.ExitCode -ne 0) {
        throw ($Message + ' (codigo ' + $Result.ExitCode + ')')
    }
}

function ConvertTo-FlutterStringList {
    # shared_preferences_android 2.5.x usa: prefijo + '!' + JSON crudo.
    # Versiones antiguas usaban: prefijo + base64(JSON). Si la clave existente
    # ya esta en formato base64(JSON) valido, se respeta ese formato.
    param(
        [Parameter(Mandatory = $true)][string]$Json,
        [string]$Existing
    )
    $prefix = 'VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu'
    if ($Existing -and $Existing.StartsWith($prefix) -and (-not $Existing.StartsWith($prefix + '!'))) {
        $tail = $Existing.Substring($prefix.Length)
        try {
            $bytes = [Convert]::FromBase64String($tail)
            $decoded = [System.Text.Encoding]::UTF8.GetString($bytes)
            if ($decoded.TrimStart().StartsWith('[')) {
                $b64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($Json))
                $script:listFormat = 'legacy (prefijo + base64(JSON))'
                return $prefix + $b64
            }
        }
        catch { }
    }
    $script:listFormat = 'actual (prefijo + ! + JSON)'
    return $prefix + '!' + $Json
}

function Remove-MapEntry {
    param($Map, [string]$Key)
    $nodes = @($Map.SelectNodes('*') | Where-Object { $_.GetAttribute('name') -eq $Key })
    foreach ($n in $nodes) { [void]$Map.RemoveChild($n) }
}

function Set-MapString {
    param($Xml, $Map, [string]$Key, [string]$Value)
    Remove-MapEntry -Map $Map -Key $Key
    $el = $Xml.CreateElement('string')
    $el.SetAttribute('name', $Key)
    $el.InnerText = $Value
    [void]$Map.AppendChild($el)
}

function Set-MapPrimitive {
    param($Xml, $Map, [string]$Key, [string]$Type, [string]$Value)
    Remove-MapEntry -Map $Map -Key $Key
    $el = $Xml.CreateElement($Type)
    $el.SetAttribute('name', $Key)
    $el.SetAttribute('value', $Value)
    [void]$Map.AppendChild($el)
}

# --- Validaciones previas (sin modificar nada) ---
if (-not (Test-Path -LiteralPath $Mp3 -PathType Leaf)) {
    Write-Host ('[!!] No existe el MP3 indicado: ' + $Mp3)
    exit 1
}
$mp3Full = (Resolve-Path -LiteralPath $Mp3).Path

$adb = Resolve-Adb
if (-not $adb) {
    Write-Host '[!!] adb no encontrado. Revisa ANDROID_HOME / ANDROID_SDK_ROOT / %LOCALAPPDATA%\Android\Sdk o el PATH.'
    exit 1
}

try {
    $target = Resolve-TargetSerial -Adb $adb -Serial $Serial
}
catch {
    Write-Host ('[!!] ' + $_.Exception.Message)
    exit 1
}

$pmPath = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'pm', 'path', $Package)
if ($pmPath.ExitCode -ne 0 -or (($pmPath.Output -join "`n") -notmatch 'package:')) {
    Write-Host ('[!!] El paquete ' + $Package + ' no esta instalado en ' + $target + '.')
    exit 1
}

$runAsCheck = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'id')
if ($runAsCheck.ExitCode -ne 0) {
    Write-Host '[!!] run-as fallo. Este laboratorio requiere una build DEBUG propia (flutter run); no funciona con builds release.'
    exit 1
}

$prefsLs = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'ls', 'shared_prefs')
$hasPrefs = $false
if ($prefsLs.ExitCode -eq 0) {
    foreach ($line in $prefsLs.Output) {
        if ($line.Trim() -eq 'FlutterSharedPreferences.xml') { $hasPrefs = $true }
    }
}
$needBootstrap = -not $hasPrefs
if ($needBootstrap) {
    Write-Host '[--] No existe shared_prefs/FlutterSharedPreferences.xml; se creara un <map /> inicial.'
    Write-Host '     (Tambien puedes evitarlo reproduciendo una pista local en la app antes de inyectar).'
}

$devicePath = '/data/data/' + $Package + '/files/playpy_lab.mp3'

Write-Host 'Play.py lab - inject-queue'
Write-Host ('Paquete     : ' + $Package)
Write-Host ('Serial      : ' + $target)
Write-Host ('MP3 origen  : ' + $mp3Full)
Write-Host ('Destino app : ' + $devicePath)
if ($needBootstrap) { Write-Host 'Bootstrap   : shared_prefs/FlutterSharedPreferences.xml (<map />)' }
Write-Host 'Cambios     : cola=[playpy_lab.mp3], titulo=PlayPy Lab, indice=0, posicion=0, aleatorio=false, repetir=0'
Write-Host ''

$prompt = 'Se respaldara FlutterSharedPreferences.xml y se modificara la cola de la app. Continuar?'
if ($needBootstrap) {
    $prompt = 'No existe FlutterSharedPreferences.xml: se creara un <map /> inicial, se respaldara y se modificara la cola. Continuar?'
}
if (-not (Confirm-Action -Message $prompt -Yes:$Yes)) {
    Write-Host 'Cancelado por el usuario. No se modifico nada.'
    exit 0
}

# --- Respaldo crudo con cmd /c (sin traduccion de bytes) ---
$labRoot = Split-Path -Parent $PSScriptRoot
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupDir = Join-Path $labRoot ('out\backups\' + $stamp)
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
$backupFile = Join-Path $backupDir 'FlutterSharedPreferences.xml'

if ($needBootstrap) {
    try {
        $bootstrapFile = Join-Path $backupDir 'FlutterSharedPreferences.bootstrap.xml'
        $bootstrapXml = "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>`n<map />`n"
        [IO.File]::WriteAllText($bootstrapFile, $bootstrapXml, (New-Object System.Text.UTF8Encoding($false)))

        $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('push', $bootstrapFile, '/data/local/tmp/playpy_empty_prefs.xml')
        Assert-AdbOk -Result $r -Message 'adb push del XML <map /> inicial fallo'

        $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'chmod', '644', '/data/local/tmp/playpy_empty_prefs.xml')
        Assert-AdbOk -Result $r -Message 'chmod del XML <map /> inicial fallo'

        $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'mkdir', '-p', 'shared_prefs', 'files')
        Assert-AdbOk -Result $r -Message 'run-as mkdir shared_prefs/files fallo'

        $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'cp', '/data/local/tmp/playpy_empty_prefs.xml', 'shared_prefs/FlutterSharedPreferences.xml')
        Assert-AdbOk -Result $r -Message 'No se pudo crear shared_prefs/FlutterSharedPreferences.xml inicial'

        $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'rm', '-f', '/data/local/tmp/playpy_empty_prefs.xml')
        if ($r.ExitCode -ne 0) {
            Write-Host '[--] No se pudo borrar /data/local/tmp/playpy_empty_prefs.xml.'
        }
        Write-Host '[OK] Creado shared_prefs/FlutterSharedPreferences.xml inicial (<map />).'
    }
    catch {
        Write-Host ('[!!] No se pudo preparar el XML inicial: ' + $_.Exception.Message + ' No se modifico la cola.')
        $clean = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'rm', '-f', '/data/local/tmp/playpy_empty_prefs.xml')
        if ($clean.ExitCode -ne 0) {
            Write-Host '[--] No se pudo borrar /data/local/tmp/playpy_empty_prefs.xml.'
        }
        exit 1
    }
}

$stop = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'am', 'force-stop', $Package)
if ($stop.ExitCode -ne 0) {
    Write-Host ('[--] am force-stop devolvio codigo ' + $stop.ExitCode + '; se continua.')
}

$inner = '"' + $adb + '" -s ' + $target + ' exec-out run-as ' + $Package + ' cat shared_prefs/FlutterSharedPreferences.xml > "' + $backupFile + '"'
& cmd.exe /s /c $inner
$backupCode = $LASTEXITCODE
if ($backupCode -ne 0 -or -not (Test-Path -LiteralPath $backupFile -PathType Leaf) -or (Get-Item -LiteralPath $backupFile).Length -eq 0) {
    Write-Host ('[!!] No se pudo crear el respaldo crudo (codigo ' + $backupCode + '). No se modifico nada.')
    exit 1
}
Write-Host ('Respaldo crudo creado: ' + $backupFile + ' (' + (Format-Bytes -Bytes (Get-Item -LiteralPath $backupFile).Length) + ')')

# --- Construir el XML inyectado localmente ---
$listFormat = ''
$json = ConvertTo-Json -InputObject @($devicePath) -Compress
$xml = New-Object System.Xml.XmlDocument
$xml.PreserveWhitespace = $false
try {
    $xml.Load($backupFile)
}
catch {
    Write-Host ('[!!] El respaldo no es XML valido: ' + $_.Exception.Message)
    exit 1
}
$map = $xml.DocumentElement
if ($null -eq $map -or $map.Name -ne 'map') {
    Write-Host '[!!] El archivo de preferencias no tiene la raiz <map> esperada. No se modifico nada.'
    exit 1
}

$existingList = ''
foreach ($node in @($map.SelectNodes('string'))) {
    if ($node.GetAttribute('name') -eq 'flutter.cola_rutas_audio') { $existingList = $node.InnerText }
}
$encodedList = ConvertTo-FlutterStringList -Json $json -Existing $existingList

Set-MapString -Xml $xml -Map $map -Key 'flutter.cola_rutas_audio' -Value $encodedList
Set-MapString -Xml $xml -Map $map -Key 'flutter.titulo_biblioteca_audio' -Value 'PlayPy Lab'
Set-MapPrimitive -Xml $xml -Map $map -Key 'flutter.rep_indice' -Type 'long' -Value '0'
Set-MapPrimitive -Xml $xml -Map $map -Key 'flutter.rep_posicion_ms' -Type 'long' -Value '0'
Set-MapPrimitive -Xml $xml -Map $map -Key 'flutter.rep_aleatorio' -Type 'boolean' -Value 'false'
Set-MapPrimitive -Xml $xml -Map $map -Key 'flutter.rep_repetir' -Type 'long' -Value '0'

$injectedFile = Join-Path $backupDir 'FlutterSharedPreferences.injected.xml'
$settings = New-Object System.Xml.XmlWriterSettings
$settings.Encoding = New-Object System.Text.UTF8Encoding($false)
$settings.Indent = $true
$settings.IndentChars = '    '
$settings.NewLineChars = "`n"
$settings.NewLineHandling = [System.Xml.NewLineHandling]::Replace
$writer = [System.Xml.XmlWriter]::Create($injectedFile, $settings)
try {
    $xml.Save($writer)
}
finally {
    $writer.Close()
}

$restoreCmd = 'powershell -ExecutionPolicy Bypass -File "' + (Join-Path $PSScriptRoot 'cleanup.ps1') + '" -Package ' + $Package
if ($target) { $restoreCmd += ' -Serial ' + $target }
$restoreCmd += ' -PrefsBackup "' + $backupDir + '" -Yes'

# --- Aplicar cambios en el dispositivo ---
$failed = $false
$failMessage = ''
try {
    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'mkdir', '-p', 'files')
    Assert-AdbOk -Result $r -Message 'run-as mkdir files fallo'

    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('push', $mp3Full, '/data/local/tmp/playpy_lab.mp3')
    Assert-AdbOk -Result $r -Message 'adb push del MP3 fallo'

    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'chmod', '644', '/data/local/tmp/playpy_lab.mp3')
    Assert-AdbOk -Result $r -Message 'chmod del MP3 temporal fallo'

    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'cp', '/data/local/tmp/playpy_lab.mp3', 'files/playpy_lab.mp3')
    Assert-AdbOk -Result $r -Message 'run-as cp del MP3 fallo'

    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'ls', '-l', 'files/playpy_lab.mp3')
    Assert-AdbOk -Result $r -Message 'No se verifico files/playpy_lab.mp3'

    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('push', $injectedFile, '/data/local/tmp/playpy_prefs.xml')
    Assert-AdbOk -Result $r -Message 'adb push del XML inyectado fallo'

    $remoteCopy = "run-as $Package sh -c 'cat /data/local/tmp/playpy_prefs.xml > shared_prefs/FlutterSharedPreferences.xml'"
    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', $remoteCopy)
    Assert-AdbOk -Result $r -Message 'La copia del XML a shared_prefs fallo'

    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'cat', 'shared_prefs/FlutterSharedPreferences.xml')
    Assert-AdbOk -Result $r -Message 'No se pudo releer FlutterSharedPreferences.xml'
    if ((($r.Output -join "`n") -notmatch 'PlayPy Lab')) {
        throw 'El XML reescrito no contiene la marca PlayPy Lab'
    }
}
catch {
    $failed = $true
    $failMessage = $_.Exception.Message
}
finally {
    $clean = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'rm', '-f', '/data/local/tmp/playpy_lab.mp3', '/data/local/tmp/playpy_prefs.xml')
    if ($clean.ExitCode -ne 0) {
        Write-Host ('[--] No se pudieron limpiar los temporales de /data/local/tmp (codigo ' + $clean.ExitCode + ').')
    }
}

if ($failed) {
    Write-Host ''
    Write-Host ('[!!] La inyeccion fallo: ' + $failMessage)
    Write-Host ('[!!] Respaldo disponible en: ' + $backupFile)
    Write-Host ('[!!] Restaura con: ' + $restoreCmd)
    exit 1
}

# --- Lanzar la app ---
$launch = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'monkey', '-p', $Package, '-c', 'android.intent.category.LAUNCHER', '1')
if ($launch.ExitCode -ne 0) {
    Write-Host ('[--] monkey devolvio codigo ' + $launch.ExitCode + '. Abre la app manualmente.')
}
else {
    Write-Host 'App lanzada con monkey.'
}

Write-Host ''
Write-Host '[OK] Cola inyectada y temporales de /data/local/tmp eliminados.'
Write-Host ('Formato de lista : ' + $listFormat)
Write-Host ('Respaldo crudo   : ' + $backupFile)
Write-Host ('XML inyectado    : ' + $injectedFile)
Write-Host ('MP3 en la app    : files/playpy_lab.mp3')
Write-Host ''
Write-Host 'Comando de restauracion:'
Write-Host ('  ' + $restoreCmd)
exit 0
