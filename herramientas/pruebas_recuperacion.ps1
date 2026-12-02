<#
  NexoGest · herramientas/pruebas_recuperacion.ps1
  Ejecuta en la VM de Azure las cuatro pruebas obligatorias del inciso 8.3 y deja
  cada resultado en NexoDBA.dbo.PruebaRecuperacion (fecha, responsable, respaldo
  usado, duración, pérdida de datos, validación y resultado).

    R1  Recuperar la base de una sucursal          (instancia de sucursales)
    R2  Recuperar datos eliminados (STOPAT)        (instancia CORP)
    R3  Restaurar corporativo en OTRA instancia    (en la instancia de sucursales)
    R4  Reanudar la consolidación sin duplicados   (ambas instancias)

  Requiere: desplegar_azure.ps1 -Respaldos ya ejecutado.
  Uso (PowerShell como Administrador, en la carpeta del paquete):
    powershell -ExecutionPolicy Bypass -File herramientas\pruebas_recuperacion.ps1 -Responsable "Nombre Apellido"
    ... -Prueba R2 -Responsable "Nombre"            (solo una prueba)
    ... -Prueba R3 -ConservarCopia -Responsable "…"  (deja Nexo_Corporativa_R3 para mostrarla en la defensa)
#>
#Requires -RunAsAdministrator
param(
    [Parameter(Mandatory = $true)][string]$Responsable,
    [ValidateSet('R1', 'R2', 'R3', 'R4', 'Todas')][string]$Prueba = 'Todas',
    [string]$Sucursal = 'Nexo_Norte',
    [switch]$ConservarCopia
)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$dirPruebas = Join-Path $raiz 'sql\pruebas'
$SUC = 'tcp:localhost,1433'; $CORP = 'tcp:localhost,1435'
$conservar = if ($ConservarCopia) { '1' } else { '0' }

function Prueba-Sql([string]$srv, [string]$archivo, [hashtable]$vars) {
    foreach ($k in $vars.Keys) { [Environment]::SetEnvironmentVariable($k, $vars[$k], 'Process') }
    try {
        $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        $out = & sqlcmd -S $srv -E -C -b -W -s ' | ' -f 65001 -i (Join-Path $dirPruebas $archivo) 2>&1
        $codigo = $LASTEXITCODE; $ErrorActionPreference = $eap
    }
    finally { foreach ($k in $vars.Keys) { [Environment]::SetEnvironmentVariable($k, $null, 'Process') } }
    $out | Where-Object { "$_" -notmatch '^(Processed|RESTORE|Changed database)' } | ForEach-Object { Write-Host "  $_" }
    if ($codigo -ne 0) { throw "La prueba $archivo terminó con error." }
}
function Titulo([string]$t) { Write-Host ''; Write-Host "=== $t ===" -ForegroundColor Cyan }

if ($Prueba -in 'R1', 'Todas') {
    Titulo "R1 · Recuperar $Sucursal"
    Prueba-Sql $SUC 'R1_recuperar_sucursal.sql' @{ BaseOrigen = $Sucursal; RutaDatos = 'F:\data\'; RutaLog = 'G:\log\';
        RutaRespaldo = 'F:\Backup\'; Responsable = $Responsable; ConservarCopia = $conservar }
}
if ($Prueba -in 'R2', 'Todas') {
    Titulo 'R2 · Recuperar datos eliminados (lista de precios mayorista)'
    Prueba-Sql $CORP 'R2_recuperar_datos_eliminados.sql' @{ RutaDatos = 'F:\CORP\Data\'; RutaLog = 'G:\CORP\Log\';
        RutaRespaldo = 'F:\CORP\Backup\'; Responsable = $Responsable }
}
if ($Prueba -in 'R3', 'Todas') {
    Titulo 'R3 · Restaurar Nexo_Corporativa en la instancia de sucursales'
    Prueba-Sql $SUC 'R3_restaurar_corporativo_otra_instancia.sql' @{ CarpetaRespaldos = 'F:\CORP\Backup\Nexo_Corporativa\';
        RutaDatos = 'F:\data\'; RutaLog = 'G:\log\'; Responsable = $Responsable; ConservarCopia = $conservar }
}
if ($Prueba -in 'R4', 'Todas') {
    Titulo 'R4 · Interrupción de la integración y reanudación'
    & (Join-Path $PSScriptRoot 'prueba_R4.ps1') -Suc $SUC -Corp $CORP -Responsable $Responsable
}

Titulo 'Bitácora de pruebas'
foreach ($srv in $SUC, $CORP) {
    & sqlcmd -S $srv -E -C -W -s ' | ' -Q "SET NOCOUNT ON; SELECT PruebaId, Prueba, Inicio, DuracionSeg AS Seg, Resultado, LEFT(PerdidaDatos, 70) AS Perdida, Responsable FROM NexoDBA.dbo.PruebaRecuperacion ORDER BY PruebaId;"
}
