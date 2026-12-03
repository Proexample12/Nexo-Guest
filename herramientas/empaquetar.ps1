<#
  NexoGest · herramientas/empaquetar.ps1
  Compila la aplicación y arma dist\NexoGest_despliegue.zip para copiar a la VM de Azure:
    sql\*.sql · sql\pruebas\R*.sql · herramientas (despliegue y pruebas) · app\nexogest.jar
  Uso:  powershell -ExecutionPolicy Bypass -File herramientas\empaquetar.ps1
#>
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot

$mvn = (Get-Command mvn -ErrorAction SilentlyContinue).Source
if (-not $mvn) {
    $m = @(Get-ChildItem "$env:USERPROFILE\.m2\wrapper\dists" -Recurse -Filter mvn.cmd -ErrorAction SilentlyContinue) +
         @(Get-ChildItem "$env:ProgramFiles\JetBrains" -Recurse -Filter mvn.cmd -ErrorAction SilentlyContinue)
    $mvn = ($m | Sort-Object FullName -Descending | Select-Object -First 1).FullName
}
if (-not $mvn) { throw 'No se encontró Maven. Instálalo o compila app/ desde IntelliJ.' }
Push-Location (Join-Path $raiz 'app')
try { & $mvn -q -DskipTests package; if ($LASTEXITCODE -ne 0) { throw 'La compilación falló.' } } finally { Pop-Location }

$tmp = Join-Path $env:TEMP 'nexogest_paquete\NexoGest'
if (Test-Path (Split-Path $tmp)) { Remove-Item (Split-Path $tmp) -Recurse -Force }
New-Item -ItemType Directory -Force "$tmp\sql\pruebas", "$tmp\herramientas", "$tmp\app" | Out-Null
Copy-Item "$raiz\sql\*.sql" "$tmp\sql\"
Copy-Item "$raiz\sql\pruebas\R*.sql" "$tmp\sql\pruebas\"
Copy-Item "$raiz\herramientas\desplegar_azure.ps1", "$raiz\herramientas\actualizar_azure.ps1", "$raiz\herramientas\pruebas_recuperacion.ps1", "$raiz\herramientas\prueba_R4.ps1" "$tmp\herramientas\"
Copy-Item "$raiz\app\target\nexogest.jar", "$raiz\app\LEEME.md" "$tmp\app\"

New-Item -ItemType Directory -Force "$raiz\dist" | Out-Null
$zip = Join-Path $raiz 'dist\NexoGest_despliegue.zip'
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path $tmp -DestinationPath $zip
Remove-Item (Split-Path $tmp) -Recurse -Force
Write-Host "Paquete listo: $zip" -ForegroundColor Green
