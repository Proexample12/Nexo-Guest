/* =====================================================================
   NexoGest · pruebas/R3_restaurar_corporativo_otra_instancia.sql   (inciso 8.3 · prueba 3)
   Escenario: la instancia corporativa (CORP) no está disponible o su base se
   corrompió. Se restaura el último respaldo COMPLETO de Nexo_Corporativa en
   OTRA instancia (la de sucursales) como Nexo_Corporativa_R3, con sus seis
   archivos y cuatro grupos de archivos.
   Valida: integridad (CHECKDB), grupos de archivos, conteos, y lista los usuarios
   huérfanos (cuyos logins no existen en esta instancia) que habría que volver a
   asociar con ALTER USER ... WITH LOGIN antes de reconectar la aplicación.

   Dónde     : instancia de sucursales (la que NO es la corporativa)
   Requisito : la cuenta del servicio SQL de esta instancia debe poder LEER la
               carpeta de respaldos de CORP (desplegar_azure.ps1 -Respaldos lo concede).
   Modo      : SQLCMD · Variables:
     CarpetaRespaldos  Azure: F:\CORP\Backup\Nexo_Corporativa\
     RutaDatos         Azure: F:\data\     RutaLog  Azure: G:\log\
     Responsable       nombre de quien ejecuta la prueba
     ConservarCopia    0 = eliminar al final · 1 = dejarla para mostrarla
   Versión   : 1.0 · 2026-12-02
   ===================================================================== */
:on error exit
USE [NexoDBA];
SET NOCOUNT ON;

DECLARE @inicio datetime2(0) = SYSDATETIME(), @carpeta nvarchar(260) = N'$(CarpetaRespaldos)',
        @datos nvarchar(260) = N'$(RutaDatos)', @log nvarchar(260) = N'$(RutaLog)',
        @arch nvarchar(260), @sql nvarchar(max);
IF RIGHT(@carpeta, 1) <> NCHAR(92) SET @carpeta += NCHAR(92);
IF RIGHT(@datos, 1)   <> NCHAR(92) SET @datos   += NCHAR(92);
IF RIGHT(@log, 1)     <> NCHAR(92) SET @log     += NCHAR(92);

-- 1. Último respaldo completo disponible en la carpeta de CORP
CREATE TABLE #f (subdirectory nvarchar(512), depth int, isfile bit);
INSERT #f EXEC master.sys.xp_dirtree @carpeta, 1, 1;
SELECT TOP (1) @arch = @carpeta + subdirectory FROM #f
WHERE isfile = 1 AND subdirectory LIKE N'Nexo[_]Corporativa[_]FULL[_]%.bak'
ORDER BY subdirectory DESC;
IF @arch IS NULL THROW 50640, N'No se encontró un respaldo completo de Nexo_Corporativa en la carpeta indicada.', 1;

-- 2. Restaurar en esta instancia con todos sus archivos reubicados
IF DB_ID(N'Nexo_Corporativa_R3') IS NOT NULL
    EXEC (N'ALTER DATABASE [Nexo_Corporativa_R3] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [Nexo_Corporativa_R3];');
SET @sql = N'RESTORE DATABASE [Nexo_Corporativa_R3] FROM DISK = @a WITH CHECKSUM, RECOVERY,
  MOVE N''NexoCorp_Primario''     TO N''' + @datos + N'Nexo_Corporativa_R3.mdf'',
  MOVE N''NexoCorp_Maestros1''    TO N''' + @datos + N'Nexo_Corporativa_R3_Maestros1.ndf'',
  MOVE N''NexoCorp_Operaciones1'' TO N''' + @datos + N'Nexo_Corporativa_R3_Operaciones1.ndf'',
  MOVE N''NexoCorp_Operaciones2'' TO N''' + @datos + N'Nexo_Corporativa_R3_Operaciones2.ndf'',
  MOVE N''NexoCorp_Indices1''     TO N''' + @datos + N'Nexo_Corporativa_R3_Indices1.ndf'',
  MOVE N''NexoCorp_Log''          TO N''' + @log   + N'Nexo_Corporativa_R3_log.ldf'';';
EXEC sys.sp_executesql @sql, N'@a nvarchar(260)', @a = @arch;

-- 3. Validaciones
DBCC CHECKDB ([Nexo_Corporativa_R3]) WITH NO_INFOMSGS;
DECLARE @fg int, @arc int, @prod int, @ventas int, @usuariosApp int, @huerfanos nvarchar(max);
SELECT @fg = COUNT(*) FROM Nexo_Corporativa_R3.sys.filegroups;
SELECT @arc = COUNT(*) FROM Nexo_Corporativa_R3.sys.database_files;
SELECT @prod = COUNT(*) FROM Nexo_Corporativa_R3.cat.Producto;
SELECT @ventas = COUNT(*) FROM Nexo_Corporativa_R3.cons.VentaConsolidada;
SELECT @usuariosApp = COUNT(*) FROM Nexo_Corporativa_R3.seg.UsuarioApp;
SELECT @huerfanos = STRING_AGG(dp.name, N', ')
FROM Nexo_Corporativa_R3.sys.database_principals AS dp
LEFT JOIN sys.server_principals AS sp ON sp.sid = dp.sid
WHERE dp.type = 'S' AND dp.authentication_type_desc = N'INSTANCE' AND sp.sid IS NULL;

DECLARE @fin datetime2(0) = SYSDATETIME();
INSERT dbo.PruebaRecuperacion (Prueba, Escenario, Responsable, BaseOrigen, BaseDestino, Inicio, Fin,
                               RespaldoUsado, PerdidaDatos, Validacion, Resultado)
VALUES ('R3', N'Base corporativa no disponible: restauración del respaldo completo en otra instancia',
        N'$(Responsable)', N'Nexo_Corporativa', N'Nexo_Corporativa_R3 en ' + @@SERVERNAME, @inicio, @fin, @arch,
        N'Operaciones posteriores al respaldo completo: se recuperan reconsolidando desde las sucursales (los avisos siguen pendientes allí).',
        CONCAT(N'DBCC CHECKDB sin errores. Grupos de archivos: ', @fg, N'. Archivos: ', @arc,
               N'. Productos: ', @prod, N'. Ventas consolidadas: ', @ventas, N'. Usuarios de la app: ', @usuariosApp,
               N'. Usuarios a reasociar con su login: ', ISNULL(@huerfanos, N'ninguno'), N'.'),
        CASE WHEN @fg = 4 AND @arc = 6 AND @prod > 0 THEN 'Correcta' ELSE 'Fallida' END);

IF $(ConservarCopia) = 0
    EXEC (N'ALTER DATABASE [Nexo_Corporativa_R3] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [Nexo_Corporativa_R3];');

SELECT TOP (1) PruebaId, Prueba, Inicio, DuracionSeg, BaseDestino, Validacion, Resultado, RespaldoUsado
FROM dbo.PruebaRecuperacion ORDER BY PruebaId DESC;
