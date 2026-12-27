# Laboratorio Play.py - genera un MP3 de prueba con caratula PNG gigante.
# Requiere ffmpeg con libmp3lame.

[CmdletBinding()]
param(
    [ValidateRange(64, 16384)][int]$Size = 6000,
    [string]$OutDir = '',
    [switch]$Force
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '_common.ps1')

if (-not $OutDir) {
    $OutDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'out\big-cover'
}
if (-not [System.IO.Path]::IsPathRooted($OutDir)) {
    $OutDir = Join-Path (Get-Location).Path $OutDir
}
$OutDir = [System.IO.Path]::GetFullPath($OutDir)

$ff = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue
if ($null -eq $ff) { $ff = Get-Command ffmpeg -ErrorAction SilentlyContinue }
if ($null -eq $ff) {
    Write-Host '[!!] ffmpeg no encontrado en PATH. Instalalo y vuelve a intentar (Lab 3).'
    exit 1
}
$ffmpeg = $ff.Source
$ver = & $ffmpeg -version
if ($LASTEXITCODE -ne 0) {
    Write-Host ('[!!] ffmpeg existe pero no se pudo ejecutar: ' + $ffmpeg)
    exit 1
}

$tone = Join-Path $OutDir 'tone.mp3'
$cover = Join-Path $OutDir ('cover_' + $Size + '.png')
$big = Join-Path $OutDir 'big_cover.mp3'

$existing = @(@($tone, $cover, $big) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
if ($existing.Count -gt 0 -and -not $Force) {
    Write-Host '[!!] Ya existen archivos de salida. Usa -Force para sobrescribirlos:'
    foreach ($f in $existing) { Write-Host ('     ' + $f) }
    exit 1
}

if (-not (Test-Path -LiteralPath $OutDir -PathType Container)) {
    New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
}

Write-Host ('ffmpeg: ' + $ffmpeg)
Write-Host ('Salida: ' + $OutDir)
Write-Host ('Tamano de caratula: ' + $Size + 'x' + $Size)
Write-Host ''

# 1) Tono de 10 s a 440 Hz, MP3 128 kbps.
& $ffmpeg -y -hide_banner -loglevel error -f lavfi -i 'sine=frequency=440:duration=10' -ac 1 -codec:a libmp3lame -b:a 128k $tone
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $tone -PathType Leaf)) {
    Write-Host ('[!!] ffmpeg fallo al crear tone.mp3 (codigo ' + $LASTEXITCODE + ').')
    exit 1
}

# 2) Imagen PNG solida roja del tamano pedido.
$colorSrc = 'color=c=red:s=' + $Size + 'x' + $Size + ':d=1'
& $ffmpeg -y -hide_banner -loglevel error -f lavfi -i $colorSrc -frames:v 1 $cover
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $cover -PathType Leaf)) {
    Write-Host ('[!!] ffmpeg fallo al crear la caratula (codigo ' + $LASTEXITCODE + ').')
    exit 1
}

# 3) Incrusta APIC (PNG) en ID3v2.3 sin recodificar audio ni imagen.
& $ffmpeg -y -hide_banner -loglevel error -i $tone -i $cover -map 0:a -map 1:v -c copy -id3v2_version 3 -disposition:v attached_pic -metadata:s:v 'title=Album cover' -metadata:s:v 'comment=Cover (front)' $big
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $big -PathType Leaf)) {
    Write-Host ('[!!] ffmpeg fallo al incrustar la caratula (codigo ' + $LASTEXITCODE + ').')
    exit 1
}

Write-Host ('Tono    : ' + $tone + ' (' + (Format-Bytes -Bytes (Get-Item -LiteralPath $tone).Length) + ')')
Write-Host ('Portada : ' + $cover + ' (' + (Format-Bytes -Bytes (Get-Item -LiteralPath $cover).Length) + ', ' + $Size + 'x' + $Size + ')')
Write-Host ('MP3 big : ' + $big + ' (' + (Format-Bytes -Bytes (Get-Item -LiteralPath $big).Length) + ')')
Write-Host ''
Write-Host 'Siguiente paso sugerido (Lab 3):'
Write-Host ('  powershell -ExecutionPolicy Bypass -File .\lab\scripts\inject-queue.ps1 -Mp3 "' + $big + '"')
exit 0
