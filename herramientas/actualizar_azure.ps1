<#
  NexoGest · herramientas/actualizar_azure.ps1
  Actualización del 2/12/2026 en la VM de Azure SIN borrar datos:
    1. Clientes nuevos registrados en sucursal: vuelve a ejecutar 02a, 03a y 04b en las
       cuatro sucursales (:1433) y 03b en corporativo (:1435). Los scripts son repetibles.
    2. Nueva interfaz web: reinstala nexogest.jar con desplegar_azure.ps1 -Web
       (genera claves nuevas para las cuentas de servicio y reinicia la tarea NexoGest).
  NO ejecuta 01, 05, 06, 07 ni 08: no toca datos, enlaces, Jobs ni respaldos.

  Uso (PowerShell como Administrador, dentro de la VM, en la carpeta descomprimida):
    powershell -ExecutionPolicy Bypass -File herramientas\actualizar_azure.ps1
#>
#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'
$raiz   = Split-Path -Parent $PSScriptRoot
$dirSql = Join-Path $raiz 'sql'
$SUC    = 'tcp:localhost,1433'
$CORP   = 'tcp:localhost,1435'
$registro = 'C:\NexoGest\despliegue.log'
$sucursales = @(
    @{ Base = 'Nexo_Central'; Sede = 1; Cod = 'CEN'; Nombre = 'central' },
    @{ Base = 'Nexo_Norte';   Sede = 2; Cod = 'NOR'; Nombre = 'norte' },
    @{ Base = 'Nexo_Sur';     Sede = 3; Cod = 'SUR'; Nombre = 'sur' },
    @{ Base = 'Nexo_Este';    Sede = 4; Cod = 'EST'; Nombre = 'este' }
)

function Registrar([string]$texto) {
    $linea = '{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $texto
    Add-Content -Path $registro -Value $linea -Encoding UTF8
    Write-Host $linea
}
function Ejecutar([string]$srv, [string]$archivo, [string[]]$vars = @()) {
    $nombres = @()
    foreach ($v in $vars) {
        $i = $v.IndexOf('='); $n = $v.Substring(0, $i)
        [Environment]::SetEnvironmentVariable($n, $v.Substring($i + 1), 'Process'); $nombres += $n
    }
    $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $salida = & sqlcmd -S $srv -E -C -b -f 65001 -i (Join-Path $dirSql $archivo) 2>&1; $codigo = $LASTEXITCODE }
    finally { $ErrorActionPreference = $eap; foreach ($n in $nombres) { [Environment]::SetEnvironmentVariable($n, $null, 'Process') } }
    if ($codigo -ne 0) {
        $salida | Select-Object -Last 20 | ForEach-Object { Write-Host $_ -ForegroundColor Red }
        Registrar "ERROR $archivo en $srv $($vars -join ' ')"
        throw "Falló $archivo en $srv. Corrige y vuelve a ejecutar: los scripts se pueden repetir."
    }
    Registrar "OK    $archivo  [$srv]  $($vars -join ' ')"
}

if (-not (Get-Command sqlcmd -ErrorAction SilentlyContinue)) { throw 'No se encontró sqlcmd en la VM.' }
Registrar '==== Actualización: clientes en sucursal + nueva interfaz ===='

# 1. Base de datos
foreach ($s in $sucursales) { Ejecutar $SUC '02a_esquema_sucursal.sql' @("BaseDatos=$($s.Base)", "SedeId=$($s.Sede)", "SedeCodigo=$($s.Cod)") }
foreach ($s in $sucursales) { Ejecutar $SUC '03a_procedimientos_sucursal.sql' @("BaseDatos=$($s.Base)") }
Ejecutar $CORP '03b_procedimientos_corporativo.sql'
foreach ($s in $sucursales) { Ejecutar $SUC '04b_seguridad_sucursal.sql' @("BaseDatos=$($s.Base)", "SedeNombre=$($s.Nombre)") }

# Comprobación rápida: el procedimiento nuevo existe en las cuatro sucursales
foreach ($s in $sucursales) {
    $n = (& sqlcmd -S $SUC -E -C -h -1 -W -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM $($s.Base).sys.procedures WHERE name = 'usp_RegistrarCliente';" | Select-Object -First 1).Trim()
    if ($n -ne '1') { throw "usp_RegistrarCliente no quedó creado en $($s.Base)." }
}
Registrar 'OK    usp_RegistrarCliente presente en las cuatro sucursales'

# 2. Aplicación web
& (Join-Path $PSScriptRoot 'desplegar_azure.ps1') -Web
Registrar '==== Actualización terminada ===='
