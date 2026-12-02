<#
  NexoGest · herramientas/prueba_R4.ps1                    (inciso 8.3 · prueba 4)
  Pérdida temporal de la integración entre sucursal y corporativo, seguida de la
  reanudación de la consolidación SIN duplicar operaciones.

    1. Se interrumpe SOLO la integración: login lnk_cor_integra deshabilitado en la
       instancia de sucursales y cierre de sus conexiones abiertas (KILL). La base de
       la sucursal y la aplicación siguen disponibles.
    2. vend.norte01 registra una venta en Nexo_Norte (queda pendiente).
    3. La consolidación de Norte falla y lo deja en la bitácora; la venta no llega.
    4. Se restablece el login, se consolida dos veces: la venta queda UNA sola vez.
    5. El resultado se guarda en NexoDBA.dbo.PruebaRecuperacion de la instancia corporativa.

  Uso en la VM (PowerShell como Administrador):
    powershell -ExecutionPolicy Bypass -File herramientas\prueba_R4.ps1 -Responsable "Nombre Apellido"
  En una PC de desarrollo con todo en una instancia:
    ... -Suc 'localhost\BD' -Corp 'localhost\BD' -Responsable "Nombre"
#>
param(
    [string]$Suc = 'tcp:localhost,1433',
    [string]$Corp = 'tcp:localhost,1435',
    [Parameter(Mandatory = $true)][string]$Responsable
)
$ErrorActionPreference = 'Stop'
Remove-Item Env:SQLCMDUSER -ErrorAction SilentlyContinue
Remove-Item Env:SQLCMDPASSWORD -ErrorAction SilentlyContinue
$tmp = Join-Path $env:TEMP 'nexogest_r4.sql'

# Ejecuta T-SQL desde un archivo temporal (evita problemas de comillas) y devuelve las líneas de salida
function Q([string]$srv, [string]$sql, [switch]$PuedeFallar) {
    Set-Content -Path $tmp -Value ("SET NOCOUNT ON;`r`n" + $sql) -Encoding UTF8
    $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $out = & sqlcmd -S $srv -E -C -b -h -1 -W -f 65001 -i $tmp 2>&1
    $codigo = $LASTEXITCODE
    $ErrorActionPreference = $eap
    if ($codigo -ne 0 -and -not $PuedeFallar) { $out | Write-Host -ForegroundColor Red; throw "Falló una instrucción en $srv." }
    return @{ Codigo = $codigo; Lineas = @($out | ForEach-Object { "$_".Trim() } | Where-Object { $_ -ne '' }) }
}
function Paso([string]$t) { Write-Host ('{0:HH:mm:ss}  {1}' -f (Get-Date), $t) -ForegroundColor Cyan }

$inicio = Get-Date
$validacion = New-Object System.Collections.Generic.List[string]
try {
    # 0. Producto con existencia en Norte
    $prod = (Q $Suc "SELECT TOP (1) CAST(ProductoId AS varchar(10)) FROM Nexo_Norte.ops.Existencia WHERE Disponible > 0 ORDER BY Disponible DESC;").Lineas[0]
    if (-not $prod) { throw 'Norte no tiene existencias para la prueba.' }

    # 1. Interrumpir SOLO la integración
    Paso 'Deshabilitando lnk_cor_integra y cerrando sus conexiones abiertas'
    Q $Suc @"
ALTER LOGIN [lnk_cor_integra] DISABLE;
DECLARE @k nvarchar(max) = N'';
SELECT @k += N'KILL ' + CAST(session_id AS nvarchar(10)) + N'; ' FROM sys.dm_exec_sessions WHERE login_name = N'lnk_cor_integra';
EXEC (@k);
"@ | Out-Null

    # 2. La sucursal sigue vendiendo
    Paso 'Registrando una venta en Norte como vend.norte01'
    $venta = (Q $Suc @"
USE Nexo_Norte;
DECLARE @c uniqueidentifier = (SELECT ClienteId FROM cat.ClienteReplica WHERE Codigo = 'CLI-000000'),
        @id uniqueidentifier, @n varchar(12);
EXECUTE AS USER = 'vend.norte01';
EXEC ops.usp_RegistrarVenta @ClienteId = @c, @Tipo = 'Contado',
     @Lineas = N'[{"ProductoId":$prod,"Cantidad":1}]', @IpOrigen = 'prueba-R4',
     @VentaId = @id OUTPUT, @NumeroComprobante = @n OUTPUT;
REVERT;
SELECT CAST(@id AS varchar(36)) + '|' + @n;
"@).Lineas[-1].Split('|')
    $ventaId = $venta[0]; $numero = $venta[1]
    $validacion.Add("Venta $numero registrada en Norte durante la interrupción")

    # 3. La consolidación falla y no aplica nada
    Paso 'Consolidando Norte con la integración interrumpida (debe fallar)'
    $r = Q $Corp 'EXEC Nexo_Corporativa.integ.usp_ConsolidarSede @SedeId = 2;' -PuedeFallar
    $error1 = (Q $Corp "SELECT TOP (1) ISNULL(LEFT(Error, 150), '') FROM Nexo_Corporativa.integ.BitacoraIntegracion WHERE SedeId = 2 ORDER BY CorridaId DESC;").Lineas[0]
    $enCorp1 = (Q $Corp "SELECT COUNT(*) FROM Nexo_Corporativa.cons.VentaConsolidada WHERE VentaId = '$ventaId';").Lineas[0]
    $pend1 = (Q $Suc "SELECT COUNT(*) FROM Nexo_Norte.integ.vEventosPendientes WHERE OperacionId = '$ventaId';").Lineas[0]
    $validacion.Add("Consolidación interrumpida: código $($r.Codigo), bitácora '$error1', venta en corporativo=$enCorp1, pendiente en Norte=$pend1")
    if ($r.Codigo -eq 0 -or $enCorp1 -ne '0' -or $pend1 -ne '1') { throw 'La interrupción no se comportó como se esperaba.' }
}
finally {
    # 4. Restablecer siempre la integración
    Paso 'Restableciendo lnk_cor_integra'
    Q $Suc 'ALTER LOGIN [lnk_cor_integra] ENABLE;' | Out-Null
}

Paso 'Consolidando de nuevo (debe aplicar la venta una vez)'
Q $Corp 'EXEC Nexo_Corporativa.integ.usp_ConsolidarSede @SedeId = 2;' | Out-Null
Paso 'Consolidando otra vez (no debe duplicar)'
Q $Corp 'EXEC Nexo_Corporativa.integ.usp_ConsolidarSede @SedeId = 2;' | Out-Null
$enCorp2 = (Q $Corp "SELECT COUNT(*) FROM Nexo_Corporativa.cons.VentaConsolidada WHERE VentaId = '$ventaId';").Lineas[0]
$pend2 = (Q $Suc "SELECT COUNT(*) FROM Nexo_Norte.integ.vEventosPendientes WHERE OperacionId = '$ventaId';").Lineas[0]
$validacion.Add("Tras restablecer y consolidar dos veces: venta en corporativo=$enCorp2, pendiente en Norte=$pend2")
$ok = ($enCorp2 -eq '1' -and $pend2 -eq '0')
$fin = Get-Date

# 5. Registrar la prueba
$texto = ($validacion -join '. ').Replace("'", "''")
$resp = $Responsable.Replace("'", "''")
Q $Corp @"
INSERT NexoDBA.dbo.PruebaRecuperacion (Prueba, Escenario, Responsable, BaseOrigen, BaseDestino, Inicio, Fin,
       RespaldoUsado, PerdidaDatos, Validacion, Resultado)
VALUES ('R4', N'Pérdida temporal de la integración sucursal-corporativo y reanudación sin duplicados',
        N'$resp', N'Nexo_Norte', N'Nexo_Corporativa', '$($inicio.ToString('yyyy-MM-dd HH:mm:ss'))', '$($fin.ToString('yyyy-MM-dd HH:mm:ss'))',
        N'No aplica (no se restaura un respaldo)',
        N'Ninguna: la venta quedó pendiente en la sucursal y se consolidó al restablecer el enlace.',
        N'$texto', '$(if ($ok) { 'Correcta' } else { 'Fallida' })');
"@ | Out-Null

Write-Host ''
$validacion | ForEach-Object { Write-Host " - $_" }
if ($ok) { Write-Host 'R4 CORRECTA: la venta llegó una sola vez.' -ForegroundColor Green }
else { Write-Host 'R4 FALLIDA: revisar la bitácora de integración.' -ForegroundColor Red }
Remove-Item $tmp -ErrorAction SilentlyContinue
