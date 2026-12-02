<#
  NexoGest · herramientas/desplegar_azure.ps1
  Despliega el laboratorio DENTRO de la VM de Azure (VM-NEXO-LAB01):
    -Bases  : scripts 01 a 07 en las dos instancias (sucursales :1433 y CORP :1435)
    -Web    : aplicación NexoGest en HTTPS (443) como tarea programada de Windows
    -Respaldos : NexoDBA, Jobs de respaldo (08a/08b) y primer respaldo completo
  Sin parámetros hace las tres cosas.

  Secretos:
  - Las claves de lnk_cor_integra, lnk_suc_lee_corp y svc_app_* se generan al azar aquí.
    Nadie necesita conocerlas: se asignan con ALTER LOGIN y se pasan a quien las usa.
  - Las de la web quedan en C:\NexoGest\secretos.properties con acceso solo para
    SYSTEM y Administradores. No se muestran ni se escriben en el registro del despliegue.
  - El único dato que se pide es el HASH bcrypt de la contraseña de prueba de los
    usuarios de la app (generarlo en tu PC con herramientas\generar_hash.py).

  Uso (PowerShell como Administrador, dentro de la VM, en la carpeta descomprimida):
    powershell -ExecutionPolicy Bypass -File herramientas\desplegar_azure.ps1
    powershell -ExecutionPolicy Bypass -File herramientas\desplegar_azure.ps1 -Bases
    powershell -ExecutionPolicy Bypass -File herramientas\desplegar_azure.ps1 -Web
    powershell -ExecutionPolicy Bypass -File herramientas\desplegar_azure.ps1 -Respaldos
#>
#Requires -RunAsAdministrator
param([switch]$Bases, [switch]$Web, [switch]$Respaldos)
$ErrorActionPreference = 'Stop'
if (-not $Bases -and -not $Web -and -not $Respaldos) { $Bases = $true; $Web = $true; $Respaldos = $true }

$raiz   = Split-Path -Parent $PSScriptRoot
$dirSql = Join-Path $raiz 'sql'
$SUC    = 'tcp:localhost,1433'
$CORP   = 'tcp:localhost,1435'
$destino = 'C:\NexoGest'
New-Item -ItemType Directory -Force $destino | Out-Null
$registro = Join-Path $destino 'despliegue.log'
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
function Ocultar([string[]]$vars) {
    ($vars | ForEach-Object { if ($_ -match '^(Clave\w*|HashClavePrueba)=') { ($_ -split '=')[0] + '=***' } else { $_ } }) -join ' '
}
function Ejecutar([string]$srv, [string]$archivo, [string[]]$vars = @()) {
    # Las variables de sqlcmd se pasan como variables de entorno del proceso: sqlcmd las lee
    # como $(Variable) sin problemas de comillas con rutas (F:\data) ni con caracteres especiales.
    $nombres = @()
    foreach ($v in $vars) {
        $i = $v.IndexOf('=')
        $n = $v.Substring(0, $i)
        [Environment]::SetEnvironmentVariable($n, $v.Substring($i + 1), 'Process')
        $nombres += $n
    }
    $a = @('-S', $srv, '-E', '-C', '-b', '-f', '65001', '-i', (Join-Path $dirSql $archivo))
    try { $salida = & sqlcmd @a 2>&1 }
    finally { foreach ($n in $nombres) { [Environment]::SetEnvironmentVariable($n, $null, 'Process') } }
    if ($LASTEXITCODE -ne 0) {
        $salida | Select-Object -Last 20 | ForEach-Object { Write-Host $_ -ForegroundColor Red }
        Registrar "ERROR $archivo en $srv $(Ocultar $vars)"
        throw "Falló $archivo en $srv. Corrige y vuelve a ejecutar: los scripts se pueden repetir."
    }
    Registrar "OK    $archivo  [$srv]  $(Ocultar $vars)"
}
function Sql([string]$srv, [string]$consulta) {
    & sqlcmd -S $srv -E -C -b -Q $consulta | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Falló una instrucción en $srv." }
}
function NuevaClave { [guid]::NewGuid().ToString('N') + 'Aa9' }
function CarpetaParaServicio([string]$ruta, [string]$cuenta) {
    New-Item -ItemType Directory -Force $ruta | Out-Null
    & icacls $ruta /grant "${cuenta}:(OI)(CI)F" | Out-Null
}

if (-not (Get-Command sqlcmd -ErrorAction SilentlyContinue)) { throw 'No se encontró sqlcmd en la VM.' }
Registrar "=== Despliegue NexoGest (Bases=$Bases, Web=$Web) por $env:USERNAME ==="

# =====================================================================
if ($Bases) {
    Write-Host ''
    Write-Host 'Pega el HASH bcrypt de la contraseña de prueba de los usuarios de la app' -ForegroundColor Cyan
    Write-Host '(en tu PC: py -3 herramientas\generar_hash.py). No pegues la contraseña, solo el hash.'
    $hash = (Read-Host 'Hash').Trim()
    if ($hash -notmatch '^\$2[ab]\$\d\d\$.{53}$') { throw 'Eso no parece un hash bcrypt de 60 caracteres.' }
    $sa = Read-Host '¿Deshabilitar la cuenta sa en ambas instancias? (s/n)'

    # Carpetas de auditoría con permiso para cada servicio SQL
    CarpetaParaServicio 'F:\Auditoria'      'NT Service\MSSQLSERVER'
    CarpetaParaServicio 'F:\CORP\Auditoria' 'NT Service\MSSQL$CORP'

    # 01 · Bases
    Ejecutar $SUC  '01a_crear_bases_sucursales.sql' @('DataPath=F:\data', 'LogPath=G:\log')
    Ejecutar $CORP '01b_crear_base_corporativa.sql' @('DataPath=F:\CORP\Data', 'LogPath=G:\CORP\Log')
    # 02 · Esquemas  ·  03 · Procedimientos
    foreach ($s in $sucursales) { Ejecutar $SUC '02a_esquema_sucursal.sql' @("BaseDatos=$($s.Base)", "SedeId=$($s.Sede)", "SedeCodigo=$($s.Cod)") }
    Ejecutar $CORP '02b_esquema_corporativo.sql'
    foreach ($s in $sucursales) { Ejecutar $SUC '03a_procedimientos_sucursal.sql' @("BaseDatos=$($s.Base)") }
    Ejecutar $CORP '03b_procedimientos_corporativo.sql'
    # 04 · Seguridad y auditoría
    Ejecutar $SUC  '04a_logins_instancia.sql' @('Instancia=SUC')
    Ejecutar $CORP '04a_logins_instancia.sql' @('Instancia=CORP')
    foreach ($s in $sucursales) { Ejecutar $SUC '04b_seguridad_sucursal.sql' @("BaseDatos=$($s.Base)", "SedeNombre=$($s.Nombre)") }
    Ejecutar $CORP '04c_seguridad_corporativo.sql'
    Ejecutar $SUC  '04d_auditoria_servidor.sql' @('RutaAuditoria=F:\Auditoria\')
    Ejecutar $CORP '04d_auditoria_servidor.sql' @('RutaAuditoria=F:\CORP\Auditoria\')
    if ($sa -match '^[sS]') {
        Sql $SUC  'ALTER LOGIN [sa] DISABLE;'
        Sql $CORP 'ALTER LOGIN [sa] DISABLE;'
        Registrar 'OK    sa deshabilitado en ambas instancias'
    }
    # 05 · Servidores vinculados con claves de integración nuevas
    $kCorIntegra = NuevaClave; $kSucLee = NuevaClave
    Sql $SUC  "ALTER LOGIN [lnk_cor_integra] WITH PASSWORD = N'$kCorIntegra';"
    Sql $CORP "ALTER LOGIN [lnk_suc_lee_corp] WITH PASSWORD = N'$kSucLee';"
    Registrar 'OK    claves de integración renovadas (no se registran)'
    Ejecutar $SUC  '05a_enlace_hacia_corporativo.sql' @('DestinoCORP=tcp:localhost,1435', "ClaveLnkSucLeeCorp=$kSucLee")
    Ejecutar $CORP '05b_enlace_hacia_sucursales.sql' @('DestinoSUC=tcp:localhost,1433', "ClaveLnkCorIntegra=$kCorIntegra")
    Remove-Variable kCorIntegra, kSucLee
    foreach ($s in $sucursales) { Ejecutar $SUC '05c_distribucion_sucursal.sql' @("BaseDatos=$($s.Base)") }
    Ejecutar $CORP '05d_consolidacion_corporativa.sql'
    # 06 · Mantenimiento y Jobs (habilitados)
    foreach ($s in $sucursales) { Ejecutar $SUC '06a_procedimiento_mantenimiento.sql' @("BaseDatos=$($s.Base)") }
    Ejecutar $CORP '06a_procedimiento_mantenimiento.sql' @('BaseDatos=Nexo_Corporativa')
    Ejecutar $SUC  '06b_jobs.sql' @('Instancia=SUC', 'HabilitarJobs=1')
    Ejecutar $CORP '06b_jobs.sql' @('Instancia=CORP', 'HabilitarJobs=1')
    # 07 · Datos de prueba
    Ejecutar $CORP '07a_datos_corporativo.sql' @('ConfirmarBorrado=SI', "HashClavePrueba=$hash")
    foreach ($s in $sucursales) { Ejecutar $SUC '07b_datos_sucursal.sql' @("BaseDatos=$($s.Base)", "SedeNombre=$($s.Nombre)", 'ConfirmarBorrado=SI') }
    Ejecutar $CORP '07c_consolidar_inicial.sql'
    Registrar '=== Bases listas ==='
}

# =====================================================================
if ($Web) {
    $java = (Get-Command java -ErrorAction SilentlyContinue).Source
    if (-not $java) { throw 'Falta Java 17 en la VM. Instala Temurin 17 (JDK) y ejecuta de nuevo con -Web.' }
    $keytool = Join-Path (Split-Path $java) 'keytool.exe'
    $jarOrigen = Join-Path $raiz 'app\nexogest.jar'                       # paquete de empaquetar.ps1
    if (-not (Test-Path $jarOrigen)) { $jarOrigen = Join-Path $raiz 'app\target\nexogest.jar' }   # repositorio compilado
    if (-not (Test-Path $jarOrigen)) { throw 'No se encontró nexogest.jar: compila la aplicación (mvn package) o usa el paquete de empaquetar.ps1.' }

    # Detener la tarea si ya existía
    if (Get-ScheduledTask -TaskName 'NexoGest' -ErrorAction SilentlyContinue) {
        Stop-ScheduledTask -TaskName 'NexoGest' -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName 'NexoGest' -Confirm:$false
    }
    Get-CimInstance Win32_Process -Filter "Name = 'java.exe'" | Where-Object { $_.CommandLine -like '*nexogest.jar*' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    Copy-Item $jarOrigen (Join-Path $destino 'nexogest.jar') -Force

    # Claves nuevas para las cuentas de servicio
    $k = @{}
    foreach ($c in 'central', 'norte', 'sur', 'este') { $k[$c] = NuevaClave; Sql $SUC "ALTER LOGIN [svc_app_$c] WITH PASSWORD = N'$($k[$c])';" }
    $k['corp'] = NuevaClave; Sql $CORP "ALTER LOGIN [svc_app_corp] WITH PASSWORD = N'$($k['corp'])';"
    Registrar 'OK    claves de servicio renovadas (no se registran)'

    # Certificado autofirmado del laboratorio (el navegador mostrará un aviso)
    $ks = NuevaClave
    $p12 = Join-Path $destino 'nexogest.p12'
    if (Test-Path $p12) { Remove-Item $p12 -Force }
    # keytool escribe mensajes informativos por stderr: se juzga solo por su código de salida
    $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & $keytool -genkeypair -alias nexogest -keyalg RSA -keysize 2048 -validity 180 -storetype PKCS12 `
        -keystore $p12 -storepass $ks -dname 'CN=VM-NEXO-LAB01, O=NexoGest Laboratorio UAM' `
        -ext 'SAN=dns:localhost,dns:VM-NEXO-LAB01' 2>&1 | Out-Null
    $codigoKeytool = $LASTEXITCODE
    $ErrorActionPreference = $eap
    if ($codigoKeytool -ne 0 -or -not (Test-Path $p12)) { throw 'No se pudo generar el certificado.' }

    # Configuración secreta: solo SYSTEM y Administradores
    $secretos = Join-Path $destino 'secretos.properties'
    @(
        '# Generado por desplegar_azure.ps1 - NO copiar ni subir a Git',
        'nexo.bd.url-sucursales=jdbc:sqlserver://localhost:1433;encrypt=true;trustServerCertificate=true',
        'nexo.bd.url-corporativo=jdbc:sqlserver://localhost:1435;encrypt=true;trustServerCertificate=true',
        "nexo.bd.clave.central=$($k['central'])",
        "nexo.bd.clave.norte=$($k['norte'])",
        "nexo.bd.clave.sur=$($k['sur'])",
        "nexo.bd.clave.este=$($k['este'])",
        "nexo.bd.clave.corp=$($k['corp'])",
        'server.port=443',
        'server.ssl.key-store=file:C:/NexoGest/nexogest.p12',
        'server.ssl.key-store-type=PKCS12',
        'server.ssl.key-alias=nexogest',
        "server.ssl.key-store-password=$ks",
        'logging.file.name=C:/NexoGest/nexogest.log'
    ) | Set-Content -Path $secretos -Encoding ASCII
    Remove-Variable k, ks
    & icacls $secretos /inheritance:r /grant:r 'SYSTEM:(R)' 'BUILTIN\Administrators:(F)' | Out-Null
    & icacls $p12 /inheritance:r /grant:r 'SYSTEM:(R)' 'BUILTIN\Administrators:(F)' | Out-Null
    Registrar 'OK    secretos.properties y certificado creados (acceso: SYSTEM y Administradores)'

    # Tarea programada: inicia con Windows, como SYSTEM, se reinicia si falla
    $accion = New-ScheduledTaskAction -Execute $java -WorkingDirectory $destino `
        -Argument '-jar C:\NexoGest\nexogest.jar --spring.config.import=file:C:/NexoGest/secretos.properties'
    $disparo = New-ScheduledTaskTrigger -AtStartup
    $quien = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $ajustes = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
    Register-ScheduledTask -TaskName 'NexoGest' -Action $accion -Trigger $disparo -Principal $quien -Settings $ajustes `
        -Description 'Aplicación web NexoGest (HTTPS 443)' | Out-Null
    Start-ScheduledTask -TaskName 'NexoGest'
    Registrar 'OK    tarea programada NexoGest iniciada'

    # Firewall de Windows dentro de la VM (el NSG de Azure sigue decidiendo quién llega)
    if (-not (Get-NetFirewallRule -DisplayName 'NexoGest HTTPS' -ErrorAction SilentlyContinue)) {
        New-NetFirewallRule -DisplayName 'NexoGest HTTPS' -Direction Inbound -Protocol TCP -LocalPort 443 -Action Allow | Out-Null
        Registrar 'OK    regla de Windows Firewall para TCP 443 (dentro de la VM)'
    }

    # Verificación local con curl.exe (incluido en Windows): -k acepta el certificado autofirmado,
    # que Invoke-WebRequest de PowerShell 5.1 rechaza aunque la web funcione
    $ok = $false
    for ($i = 0; $i -lt 30 -and -not $ok; $i++) {
        $codigo = & curl.exe -k -s -o NUL -w '%{http_code}' --max-time 5 'https://localhost/login'
        if ($codigo -eq '200') { $ok = $true } else { Start-Sleep -Seconds 3 }
    }
    if ($ok) { Registrar '=== Web lista en https://localhost (dentro de la VM) ===' }
    else { Registrar 'AVISO la web no respondió en 90 s; revisa C:\NexoGest\nexogest.log' }
}
# =====================================================================
if ($Respaldos) {
    # Carpetas: cada instancia escribe en la suya; la de sucursales además LEE la de CORP (prueba R3)
    CarpetaParaServicio 'F:\Backup'      'NT Service\MSSQLSERVER'
    CarpetaParaServicio 'F:\CORP\Backup' 'NT Service\MSSQL$CORP'
    & icacls 'F:\CORP\Backup' /grant 'NT Service\MSSQLSERVER:(OI)(CI)RX' | Out-Null
    Registrar 'OK    permisos de carpetas de respaldo (F:\Backup, F:\CORP\Backup)'

    Ejecutar $SUC  '08a_nexodba_respaldo.sql'
    Ejecutar $CORP '08a_nexodba_respaldo.sql'
    Ejecutar $SUC  '08b_jobs_respaldo.sql' @('Instancia=SUC',  'HabilitarJobs=1', 'RutaRespaldo=F:\Backup\')
    Ejecutar $CORP '08b_jobs_respaldo.sql' @('Instancia=CORP', 'HabilitarJobs=1', 'RutaRespaldo=F:\CORP\Backup\')

    # Primer respaldo completo y primer log: así la cadena existe desde ya
    Sql $SUC  "EXEC NexoDBA.dbo.usp_Respaldar @Tipo = 'FULL', @Bases = N'Nexo_Central,Nexo_Norte,Nexo_Sur,Nexo_Este,NexoDBA,master,msdb', @Ruta = N'F:\Backup\';"
    Sql $CORP "EXEC NexoDBA.dbo.usp_Respaldar @Tipo = 'FULL', @Bases = N'Nexo_Corporativa,NexoDBA,master,msdb', @Ruta = N'F:\CORP\Backup\';"
    Sql $SUC  "EXEC NexoDBA.dbo.usp_Respaldar @Tipo = 'LOG', @Bases = N'Nexo_Central,Nexo_Norte,Nexo_Sur,Nexo_Este', @Ruta = N'F:\Backup\';"
    Sql $CORP "EXEC NexoDBA.dbo.usp_Respaldar @Tipo = 'LOG', @Bases = N'Nexo_Corporativa', @Ruta = N'F:\CORP\Backup\';"
    Registrar '=== Respaldos listos: completo y log iniciales verificados; Jobs habilitados ==='
}

Write-Host ''
Write-Host "Registro del despliegue: $registro" -ForegroundColor Green
