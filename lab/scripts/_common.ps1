# Funciones comunes del laboratorio Play.py.
# Compatible con Windows PowerShell 5.1. Solo ASCII.

$ErrorActionPreference = 'Continue'

function Get-LabRoot {
    # lab\scripts\_common.ps1 -> lab -> raiz del repo
    return (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
}

function Get-SdkRoots {
    $roots = @()
    if ($env:ANDROID_HOME) { $roots += $env:ANDROID_HOME }
    if ($env:ANDROID_SDK_ROOT) { $roots += $env:ANDROID_SDK_ROOT }
    if ($env:LOCALAPPDATA) { $roots += (Join-Path $env:LOCALAPPDATA 'Android\Sdk') }
    $roots += 'C:\Android\Sdk'
    return @($roots | Where-Object { $_ } | Select-Object -Unique)
}

function Resolve-Adb {
    $candidates = @()
    $cmd = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($null -eq $cmd) { $cmd = Get-Command adb -ErrorAction SilentlyContinue }
    if ($null -ne $cmd) { $candidates += $cmd.Source }
    foreach ($root in @(Get-SdkRoots)) {
        $candidates += (Join-Path $root 'platform-tools\adb.exe')
    }
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c -PathType Leaf)) { return $c }
    }
    return $null
}

function Get-SdkRoot {
    foreach ($root in @(Get-SdkRoots)) {
        if ($root -and (Test-Path -LiteralPath $root -PathType Container)) { return $root }
    }
    return $null
}

function Find-BuildTool {
    param([Parameter(Mandatory = $true)][string]$Name)

    $cmd = Get-Command ($Name + '.bat') -ErrorAction SilentlyContinue
    if ($null -eq $cmd) { $cmd = Get-Command ($Name + '.exe') -ErrorAction SilentlyContinue }
    if ($null -eq $cmd) { $cmd = Get-Command $Name -ErrorAction SilentlyContinue }
    if ($null -ne $cmd) { return $cmd.Source }

    $sdk = Get-SdkRoot
    if ($sdk) {
        $bt = Join-Path $sdk 'build-tools'
        if (Test-Path -LiteralPath $bt -PathType Container) {
            $dirs = @(Get-ChildItem -LiteralPath $bt -Directory | Sort-Object {
                try { [version]($_.Name -replace '[^0-9.].*$', '') } catch { [version]'0.0' }
            } -Descending)
            foreach ($d in $dirs) {
                foreach ($ext in @('.bat', '.exe', '')) {
                    $p = Join-Path $d.FullName ($Name + $ext)
                    if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
                }
            }
        }
    }
    return $null
}

function Invoke-Adb {
    param(
        [Parameter(Mandatory = $true)][string]$Adb,
        [string[]]$Arguments = @()
    )

    $global:LASTEXITCODE = 0
    $raw = & $Adb @Arguments
    $code = $LASTEXITCODE
    $lines = @()
    if ($null -ne $raw) {
        foreach ($item in @($raw)) { $lines += [string]$item }
    }
    return [pscustomobject]@{ Output = $lines; ExitCode = $code }
}

function Invoke-AdbTarget {
    param(
        [Parameter(Mandatory = $true)][string]$Adb,
        [Parameter(Mandatory = $true)][string]$Serial,
        [string[]]$Arguments = @()
    )

    $full = @('-s', $Serial) + $Arguments
    return Invoke-Adb -Adb $Adb -Arguments $full
}

function Get-AdbDevices {
    param([Parameter(Mandatory = $true)][string]$Adb)

    $r = Invoke-Adb -Adb $Adb -Arguments @('devices')
    if ($r.ExitCode -ne 0) { return @() }
    $list = @()
    foreach ($line in $r.Output) {
        if ($line -match '^(\S+)\s+device(\s|$)') { $list += $Matches[1] }
    }
    return $list
}

function Resolve-TargetSerial {
    param(
        [Parameter(Mandatory = $true)][string]$Adb,
        [string]$Serial
    )

    if ($Serial) { return $Serial }
    if ($env:ANDROID_SERIAL) { return $env:ANDROID_SERIAL }

    $devices = @(Get-AdbDevices -Adb $Adb)
    if ($devices.Count -eq 0) {
        throw 'No hay dispositivos en estado device. Conecta un emulador o usa -Serial.'
    }
    if ($devices.Count -gt 1) {
        throw ('Hay varios dispositivos conectados: ' + ($devices -join ', ') + '. Usa -Serial o define ANDROID_SERIAL.')
    }
    return $devices[0]
}

function Invoke-CmdCapture {
    # Ejecuta una linea mediante cmd /s /c y captura stdout+stderr ya combinados por cmd.
    param([Parameter(Mandatory = $true)][string]$CommandLine)

    $raw = & cmd.exe /s /c $CommandLine
    $code = $LASTEXITCODE
    $lines = @()
    if ($null -ne $raw) {
        foreach ($item in @($raw)) { $lines += [string]$item }
    }
    return [pscustomobject]@{ Output = $lines; ExitCode = $code }
}

function Confirm-Action {
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        [switch]$Yes
    )

    if ($Yes) { return $true }
    $answer = Read-Host ($Message + ' [s/N]')
    return ($answer -match '^(s|si|y|yes)$')
}

function Format-Bytes {
    param([long]$Bytes)
    if ($Bytes -ge 1048576) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1024) { return ('{0:N2} KB' -f ($Bytes / 1KB)) }
    return ('{0} B' -f $Bytes)
}
