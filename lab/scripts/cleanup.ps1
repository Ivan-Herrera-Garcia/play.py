# Laboratorio Play.py - limpieza y restauracion.
# Restaura preferencias respaldadas, borra archivos del laboratorio y opcionalmente
# desinstala el PoC o limpia lab\out.

[CmdletBinding()]
param(
    [string]$Package = 'com.example.musica_app',
    [string]$Serial,
    [string]$PrefsBackup = '',
    [string]$PrefsName = 'FlutterSharedPreferences.xml',
    [switch]$UninstallPoc,
    [switch]$CleanLocal,
    [switch]$PreserveEvidence,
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

$labRoot = Split-Path -Parent $PSScriptRoot
$outDir = Join-Path $labRoot 'out'

$adb = Resolve-Adb
$target = $null

if ($adb) {
    try {
        $target = Resolve-TargetSerial -Adb $adb -Serial $Serial
    }
    catch {
        if ($CleanLocal -and (-not $PrefsBackup) -and (-not $UninstallPoc)) {
            Write-Host ('[--] ' + $_.Exception.Message)
            Write-Host '[--] Se continua solo con la limpieza local (-CleanLocal).'
        }
        else {
            Write-Host ('[!!] ' + $_.Exception.Message)
            exit 1
        }
    }
}
else {
    if ($CleanLocal -and (-not $PrefsBackup) -and (-not $UninstallPoc)) {
        Write-Host '[--] adb no encontrado; se continua solo con la limpieza local (-CleanLocal).'
    }
    else {
        Write-Host '[!!] adb no encontrado. Revisa ANDROID_HOME / ANDROID_SDK_ROOT / %LOCALAPPDATA%\Android\Sdk o el PATH.'
        exit 1
    }
}

$prefsFile = ''
if ($PrefsBackup) {
    $candidate = $PrefsBackup
    if (Test-Path -LiteralPath $candidate -PathType Container) {
        $candidate = Join-Path $candidate $PrefsName
    }
    if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
        Write-Host ('[!!] Respaldo de preferencias no encontrado: ' + $candidate)
        exit 1
    }
    $prefsFile = (Resolve-Path -LiteralPath $candidate).Path
}

Write-Host 'Play.py lab - cleanup'
if ($target) {
    Write-Host ('Dispositivo : ' + $target)
    Write-Host ('Paquete     : ' + $Package)
}
else {
    Write-Host 'Dispositivo : (sin operaciones de dispositivo)'
}
if ($prefsFile) { Write-Host ('Restaurar   : ' + $prefsFile + ' -> shared_prefs/' + $PrefsName) }
else { Write-Host 'Restaurar   : (no se restaura respaldo de preferencias)' }
if ($target) {
    Write-Host ('Borrar      : files/playpy_lab.mp3, files/metadatos_cache_v1.json, files/portadas, /data/local/tmp/playpy_*, /sdcard/Download/PlayPyLab')
}
if ($UninstallPoc) { Write-Host 'Desinstalar : lab.playpy.poc' }
if ($CleanLocal) { Write-Host ('Limpiar     : ' + $outDir) }
if ($PreserveEvidence -and $CleanLocal) {
    Write-Host 'Preservar   : copia de out\evidence a la carpeta temporal antes de borrar'
}
elseif ($PreserveEvidence) {
    Write-Host '[--] -PreserveEvidence solo aplica junto con -CleanLocal; se ignora.'
}
Write-Host ''

if (-not (Confirm-Action -Message 'Ejecutar la limpieza indicada?' -Yes:$Yes)) {
    Write-Host 'Cancelado por el usuario. No se modifico nada.'
    exit 0
}

$failed = $false

if ($target -and $adb) {
    # Forzar detencion para que la app no conservar cache en memoria.
    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'am', 'force-stop', $Package)
    if ($r.ExitCode -ne 0) {
        Write-Host ('[--] am force-stop devolvio codigo ' + $r.ExitCode + ' (puede que la app no este instalada).')
    }

    $runAs = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'id')
    $canRunAs = ($runAs.ExitCode -eq 0)
    if (-not $canRunAs) {
        Write-Host '[--] run-as no disponible para este paquete (no es debug o no esta instalado).'
    }

    if ($prefsFile) {
        if (-not $canRunAs) {
            Write-Host '[!!] No se puede restaurar el respaldo sin run-as.'
            $failed = $true
        }
        else {
            $restoreOk = $false
            try {
                $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('push', $prefsFile, '/data/local/tmp/playpy_restore.xml')
                Assert-AdbOk -Result $r -Message 'adb push del respaldo fallo'

                $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'mkdir', '-p', 'shared_prefs')
                if ($r.ExitCode -ne 0) {
                    Write-Host ('[--] mkdir shared_prefs devolvio codigo ' + $r.ExitCode + '; se intenta escribir igualmente.')
                }

                $remoteCopy = "run-as $Package sh -c 'cat /data/local/tmp/playpy_restore.xml > shared_prefs/$PrefsName'"
                $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', $remoteCopy)
                Assert-AdbOk -Result $r -Message 'La restauracion de shared_prefs fallo'

                $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'ls', '-l', ('shared_prefs/' + $PrefsName))
                Assert-AdbOk -Result $r -Message 'No se pudo verificar el archivo restaurado'

                $restoreOk = $true
                Write-Host ('[OK] Preferencias restauradas: shared_prefs/' + $PrefsName)
            }
            catch {
                Write-Host ('[!!] ' + $_.Exception.Message)
                Write-Host ('[!!] El respaldo sigue disponible en: ' + $prefsFile)
                $failed = $true
            }
            if ($restoreOk) {
                $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'rm', '-f', '/data/local/tmp/playpy_restore.xml')
                if ($r.ExitCode -ne 0) {
                    Write-Host ('[--] No se pudo borrar /data/local/tmp/playpy_restore.xml (codigo ' + $r.ExitCode + ').')
                }
            }
        }
    }

    if ($canRunAs) {
        $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'rm', '-f', 'files/playpy_lab.mp3')
        if ($r.ExitCode -ne 0) {
            Write-Host ('[--] run-as rm files/playpy_lab.mp3 devolvio codigo ' + $r.ExitCode + '.')
        }
        else {
            Write-Host '[OK] Borrado files/playpy_lab.mp3 (si existia).'
        }

        $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'rm', '-f', 'files/metadatos_cache_v1.json')
        if ($r.ExitCode -ne 0) {
            Write-Host ('[--] run-as rm files/metadatos_cache_v1.json devolvio codigo ' + $r.ExitCode + '.')
        }
        else {
            Write-Host '[OK] Borrado files/metadatos_cache_v1.json (si existia).'
        }

        $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'run-as', $Package, 'rm', '-rf', 'files/portadas')
        if ($r.ExitCode -ne 0) {
            Write-Host ('[--] run-as rm files/portadas devolvio codigo ' + $r.ExitCode + '.')
        }
        else {
            Write-Host '[OK] Borrado files/portadas (si existia).'
        }
    }

    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'rm', '-f', '/data/local/tmp/playpy_*')
    if ($r.ExitCode -ne 0) {
        Write-Host ('[--] No se pudieron limpiar temporales de /data/local/tmp (codigo ' + $r.ExitCode + ').')
    }

    $r = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('shell', 'rm', '-rf', '/sdcard/Download/PlayPyLab')
    if ($r.ExitCode -ne 0) {
        Write-Host ('[--] No se pudo borrar /sdcard/Download/PlayPyLab (codigo ' + $r.ExitCode + ').')
    }
    else {
        Write-Host '[OK] Limpiado /sdcard/Download/PlayPyLab (si existia).'
    }

    if ($UninstallPoc) {
        $un = Invoke-AdbTarget -Adb $adb -Serial $target -Arguments @('uninstall', 'lab.playpy.poc')
        if ($un.ExitCode -eq 0) {
            Write-Host '[OK] PoC desinstalado (lab.playpy.poc).'
        }
        else {
            Write-Host '[--] No se pudo desinstalar lab.playpy.poc (puede que no estuviera instalado).'
        }
    }
}

if ($CleanLocal) {
    $preserveFailed = $false
    if ($PreserveEvidence) {
        $evidenceDir = Join-Path $outDir 'evidence'
        if (Test-Path -LiteralPath $evidenceDir -PathType Container) {
            $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
            $dest = Join-Path ([IO.Path]::GetTempPath()) ('playpy-evidence-' + $stamp)
            try {
                Copy-Item -LiteralPath $evidenceDir -Destination $dest -Recurse -ErrorAction Stop
                Write-Host ('[OK] Evidencia preservada en: ' + $dest)
            }
            catch {
                $preserveFailed = $true
                Write-Host ('[!!] No se pudo preservar la evidencia: ' + $_.Exception.Message)
                Write-Host ('[!!] No se borra ' + $outDir + ' para no perderla.')
            }
        }
        else {
            Write-Host '[--] No hay out\evidence que preservar.'
        }
    }

    if ($preserveFailed) {
        $failed = $true
    }
    elseif (Test-Path -LiteralPath $outDir -PathType Container) {
        try {
            Remove-Item -LiteralPath $outDir -Recurse -Force -ErrorAction Stop
            Write-Host ('[OK] Borrado local: ' + $outDir)
        }
        catch {
            Write-Host ('[!!] No se pudo borrar ' + $outDir + ': ' + $_.Exception.Message)
            $failed = $true
        }
    }
    else {
        Write-Host ('[OK] No existia ' + $outDir + '; nada que borrar.')
    }
}

Write-Host ''
if ($failed) {
    Write-Host '[!!] La limpieza termino con errores. Revisa los mensajes anteriores.'
    exit 1
}
Write-Host '[OK] Limpieza completada.'
exit 0
