<#
  NexoGest · herramientas/instalar_local.ps1
  Instala el laboratorio completo en UNA instancia local de SQL Server 2022 o superior
  (PC de desarrollo): scripts 01 a 08 en orden, con las cinco bases en la misma
  instancia y los servidores vinculados en bucle hacia ella misma.

  ⚠ Los scripts 07 BORRAN los datos de las bases Nexo_* y cargan los de prueba.
  ⚠ Los Jobs se crean deshabilitados (se lanzan a mano con sp_start_job).

  Requisitos: sqlcmd, autenticación de Windows con permisos sysadmin, modo mixto
  habilitado (para las cuentas de servicio) y SQL Server Agent en ejecución.

  Uso:
    powershell -ExecutionPolicy Bypass -File herramientas\instalar_local.ps1 -Instancia localhost\BD
  Pide el HASH bcrypt de la contraseña de prueba (py -3 herramientas\generar_hash.py).
  Después: herramientas\iniciar_local.ps1 para abrir la aplicación.
#>
param(
    [string]$Instancia = 'localhost',
    [string]$Hash
)
$ErrorActionPreference = 'Stop'
Remove-Item Env:SQLCMDUSER -ErrorAction SilentlyContinue
Remove-Item Env:SQLCMDPASSWORD -ErrorAction SilentlyContinue
$raiz = Split-Path -Parent $PSScriptRoot
$dirSql = Join-Path $raiz 'sql'
$sucursales = @(
    @{ Base = 'Nexo_Central'; Sede = 1; Cod = 'CEN'; Nombre = 'central' },
    @{ Base = 'Nexo_Norte';   Sede = 2; Cod = 'NOR'; Nombre = 'norte' },
    @{ Base = 'Nexo_Sur';     Sede = 3; Cod = 'SUR'; Nombre = 'sur' },
    @{ Base = 'Nexo_Este';    Sede = 4; Cod = 'EST'; Nombre = 'este' }
)

function Ejecutar([string]$archivo, [string[]]$vars = @()) {
    $nombres = @()
    foreach ($v in $vars) {
        $i = $v.IndexOf('='); $n = $v.Substring(0, $i)
        [Environment]::SetEnvironmentVariable($n, $v.Substring($i + 1), 'Process'); $nombres += $n
    }
    $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $salida = & sqlcmd -S $Instancia -E -C -b -f 65001 -i (Join-Path $dirSql $archivo) 2>&1; $codigo = $LASTEXITCODE }
    finally {
        $ErrorActionPreference = $eap
        foreach ($n in $nombres) { [Environment]::SetEnvironmentVariable($n, $null, 'Process') }
    }
    if ($codigo -ne 0) { $salida | Select-Object -Last 20 | ForEach-Object { Write-Host $_ -ForegroundColor Red }; throw "Falló $archivo." }
    $visibles = ($vars | ForEach-Object { if ($_ -match '^(Clave\w*|HashClavePrueba)=') { ($_ -split '=')[0] + '=***' } else { $_ } }) -join ' '
    Write-Host ("OK  {0}  {1}" -f $archivo, $visibles) -ForegroundColor Green
}
function Valor([string]$consulta) {
    $r = & sqlcmd -S $Instancia -E -C -b -h -1 -W -Q "SET NOCOUNT ON; $consulta"
    if ($LASTEXITCODE -ne 0) { throw "No se pudo consultar $Instancia." }
    return ($r | Where-Object { $_.Trim() -ne '' } | Select-Object -First 1).Trim()
}
function NuevaClave { [guid]::NewGuid().ToString('N') + 'Aa9' }

# Rutas predeterminadas de la instancia
$datos = Valor "SELECT CAST(SERVERPROPERTY('InstanceDefaultDataPath') AS nvarchar(260));"
$log = Valor "SELECT CAST(SERVERPROPERTY('InstanceDefaultLogPath') AS nvarchar(260));"
$respaldo = (Valor "SELECT CAST(SERVERPROPERTY('InstanceDefaultBackupPath') AS nvarchar(260));").TrimEnd('\') + '\NexoGest\'
$auditoria = (Split-Path -Parent ($log.TrimEnd('\'))) + '\Log\'
Write-Host "Instancia $Instancia · datos $datos · log $log · respaldos $respaldo"

if (-not $Hash) {
    Write-Host 'Pega el HASH bcrypt de la contraseña de prueba (py -3 herramientas\generar_hash.py):' -ForegroundColor Cyan
    $Hash = (Read-Host 'Hash').Trim()
}
if ($Hash -notmatch '^\$2[ab]\$\d\d\$.{53}$') { throw 'Eso no parece un hash bcrypt de 60 caracteres.' }

Ejecutar '01a_crear_bases_sucursales.sql' @("DataPath=$datos", "LogPath=$log")
Ejecutar '01b_crear_base_corporativa.sql' @("DataPath=$datos", "LogPath=$log")
foreach ($s in $sucursales) { Ejecutar '02a_esquema_sucursal.sql' @("BaseDatos=$($s.Base)", "SedeId=$($s.Sede)", "SedeCodigo=$($s.Cod)") }
Ejecutar '02b_esquema_corporativo.sql'
foreach ($s in $sucursales) { Ejecutar '03a_procedimientos_sucursal.sql' @("BaseDatos=$($s.Base)") }
Ejecutar '03b_procedimientos_corporativo.sql'
Ejecutar '04a_logins_instancia.sql' @('Instancia=LOCAL')
foreach ($s in $sucursales) { Ejecutar '04b_seguridad_sucursal.sql' @("BaseDatos=$($s.Base)", "SedeNombre=$($s.Nombre)") }
Ejecutar '04c_seguridad_corporativo.sql'
Ejecutar '04d_auditoria_servidor.sql' @("RutaAuditoria=$auditoria")

$k1 = NuevaClave; $k2 = NuevaClave
& sqlcmd -S $Instancia -E -C -b -Q "ALTER LOGIN [lnk_suc_lee_corp] WITH PASSWORD = N'$k1'; ALTER LOGIN [lnk_cor_integra] WITH PASSWORD = N'$k2';" | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'No se pudieron asignar las claves de integración.' }
Ejecutar '05a_enlace_hacia_corporativo.sql' @("DestinoCORP=$Instancia", "ClaveLnkSucLeeCorp=$k1")
Ejecutar '05b_enlace_hacia_sucursales.sql' @("DestinoSUC=$Instancia", "ClaveLnkCorIntegra=$k2")
Remove-Variable k1, k2
foreach ($s in $sucursales) { Ejecutar '05c_distribucion_sucursal.sql' @("BaseDatos=$($s.Base)") }
Ejecutar '05d_consolidacion_corporativa.sql'

foreach ($b in 'Nexo_Central', 'Nexo_Norte', 'Nexo_Sur', 'Nexo_Este', 'Nexo_Corporativa') { Ejecutar '06a_procedimiento_mantenimiento.sql' @("BaseDatos=$b") }
Ejecutar '06b_jobs.sql' @('Instancia=LOCAL', 'HabilitarJobs=0')

Ejecutar '07a_datos_corporativo.sql' @('ConfirmarBorrado=SI', "HashClavePrueba=$Hash")
foreach ($s in $sucursales) { Ejecutar '07b_datos_sucursal.sql' @("BaseDatos=$($s.Base)", "SedeNombre=$($s.Nombre)", 'ConfirmarBorrado=SI') }
Ejecutar '07c_consolidar_inicial.sql'

Ejecutar '08a_nexodba_respaldo.sql'
Ejecutar '08b_jobs_respaldo.sql' @('Instancia=LOCAL', 'HabilitarJobs=0', "RutaRespaldo=$respaldo")

Write-Host ''
Write-Host 'Instalación local completa. Para abrir la aplicación:' -ForegroundColor Cyan
Write-Host "  powershell -ExecutionPolicy Bypass -File herramientas\iniciar_local.ps1 -Instancia $Instancia -Puerto <puerto TCP de la instancia>"
