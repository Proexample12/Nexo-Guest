<#
  NexoGest · herramientas/iniciar_local.ps1
  Inicia la aplicación web en una PC de DESARROLLO con las cinco bases en una
  instancia local (por defecto localhost\BD, puerto TCP 14330).

  En cada ejecución:
    1. Genera claves aleatorias nuevas para svc_app_central, _norte, _sur, _este y _corp.
    2. Las asigna en la instancia local (ALTER LOGIN, con tu sesión de Windows).
    3. Compila la aplicación si hace falta y la inicia con esas claves en variables
       de entorno del proceso. Ninguna clave se guarda en disco ni se muestra.

  NO usar contra las instancias de Azure: allí el DBA define las claves una vez y
  las configura como variables de entorno del servicio (ver app/LEEME.md).

  Uso:  powershell -ExecutionPolicy Bypass -File herramientas\iniciar_local.ps1 [-Instancia localhost\BD] [-Puerto 14330] [-Reconstruir]
#>
param(
    [string]$Instancia = 'localhost\BD',
    [int]$Puerto = 14330,
    [switch]$Reconstruir
)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$app  = Join-Path $raiz 'app'
$jar  = Join-Path $app 'target\nexogest.jar'

# Variables de sqlcmd heredadas de otros proyectos impedirían usar -E
Remove-Item Env:SQLCMDUSER -ErrorAction SilentlyContinue
Remove-Item Env:SQLCMDPASSWORD -ErrorAction SilentlyContinue

function Buscar-Maven {
    $enPath = Get-Command mvn -ErrorAction SilentlyContinue
    if ($enPath) { return $enPath.Source }
    $candidatos = @()
    $candidatos += Get-ChildItem "$env:USERPROFILE\.m2\wrapper\dists" -Recurse -Filter mvn.cmd -ErrorAction SilentlyContinue
    $candidatos += Get-ChildItem "$env:ProgramFiles\JetBrains" -Recurse -Filter mvn.cmd -ErrorAction SilentlyContinue
    $m = $candidatos | Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $m) { throw 'No se encontró Maven. Instálalo o abre el proyecto app/ en IntelliJ.' }
    return $m.FullName
}

# 1-2. Claves nuevas para las cuentas de servicio
$cuentas = 'central', 'norte', 'sur', 'este', 'corp'
$claves = @{}
$sentencias = foreach ($c in $cuentas) {
    $claves[$c] = [guid]::NewGuid().ToString('N') + 'Aa9'
    "ALTER LOGIN [svc_app_$c] WITH PASSWORD = N'$($claves[$c])';"
}
& sqlcmd -S $Instancia -E -C -b -Q ($sentencias -join ' ') | Out-Null
if ($LASTEXITCODE -ne 0) { throw "No se pudieron actualizar las cuentas de servicio en $Instancia (¿se ejecutó 04a?)." }
Write-Host "Claves de servicio renovadas en $Instancia." -ForegroundColor Green

# 3. Compilar si no existe el jar o si se pide
if ($Reconstruir -or -not (Test-Path $jar)) {
    $mvn = Buscar-Maven
    Write-Host "Compilando con $mvn ..."
    Push-Location $app
    try { & $mvn -q -DskipTests package; if ($LASTEXITCODE -ne 0) { throw 'La compilación falló.' } }
    finally { Pop-Location }
}

$url = "jdbc:sqlserver://localhost:$Puerto;encrypt=true;trustServerCertificate=true"
$env:NEXO_URL_SUC  = $url
$env:NEXO_URL_CORP = $url
$env:NEXO_CLAVE_SVC_CENTRAL = $claves['central']
$env:NEXO_CLAVE_SVC_NORTE   = $claves['norte']
$env:NEXO_CLAVE_SVC_SUR     = $claves['sur']
$env:NEXO_CLAVE_SVC_ESTE    = $claves['este']
$env:NEXO_CLAVE_SVC_CORP    = $claves['corp']
Remove-Variable claves, sentencias

Write-Host 'NexoGest en http://localhost:8080  (Ctrl+C para detener)' -ForegroundColor Cyan
& java -jar $jar
