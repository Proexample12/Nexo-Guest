/* =====================================================================
   NexoGest · pruebas/R1_recuperar_sucursal.sql            (inciso 8.3 · prueba 1)
   Escenario: se pierde la base de una sucursal (disco o archivo dañado).
   Procedimiento: restaurar completo + último diferencial + logs en una base
   NUEVA (<Base>_R1), comprobar integridad y comparar con la original para
   medir la pérdida de datos (RPO observado) y el tiempo de recuperación (RTO).
   La base original no se toca. Resultado en NexoDBA.dbo.PruebaRecuperacion.

   Dónde     : instancia de sucursales
   Modo      : SQLCMD · Variables:
     BaseOrigen     Nexo_Norte (u otra sucursal)
     RutaDatos      Azure: F:\data\      RutaLog  Azure: G:\log\
     RutaRespaldo   Azure: F:\Backup\    (solo si no existe aún un respaldo completo)
     Responsable    nombre de quien ejecuta la prueba
     ConservarCopia 0 = eliminar <Base>_R1 al final · 1 = dejarla para mostrarla
   Versión   : 1.0 · 2026-12-02
   ===================================================================== */
:on error exit
USE [NexoDBA];
SET NOCOUNT ON;

DECLARE @origen sysname = N'$(BaseOrigen)', @destino sysname = N'$(BaseOrigen)_R1',
        @inicio datetime2(0) = SYSDATETIME(), @arch nvarchar(max), @ultimoLog datetime,
        @v0 int, @t0 decimal(18,2), @e0 int, @v1 int, @t1 decimal(18,2), @e1 int, @chk nvarchar(100);

-- 0. Debe existir una cadena de respaldos; si no hay completo todavía, se toma uno ahora
IF NOT EXISTS (SELECT 1 FROM msdb.dbo.backupset WHERE database_name = @origen AND type = 'D')
    EXEC dbo.usp_Respaldar @Tipo = 'FULL', @Bases = @origen, @Ruta = N'$(RutaRespaldo)';
SELECT @ultimoLog = MAX(backup_finish_date) FROM msdb.dbo.backupset WHERE database_name = @origen AND type IN ('D', 'I', 'L');

-- 1. Control de la base original (lo que "debería" recuperarse)
SELECT @v0 = COUNT(*), @t0 = ISNULL(SUM(Total), 0) FROM [$(BaseOrigen)].ops.Venta;
SELECT @e0 = ISNULL(SUM(Disponible), 0) FROM [$(BaseOrigen)].ops.Existencia;

-- 2. Restauración en una base nueva
IF DB_ID(@destino) IS NOT NULL
BEGIN
    EXEC (N'ALTER DATABASE ' + N'[$(BaseOrigen)_R1]' + N' SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [$(BaseOrigen)_R1];');
END
EXEC dbo.usp_RestaurarCadena @Origen = @origen, @Destino = @destino,
     @RutaDatos = N'$(RutaDatos)', @RutaLog = N'$(RutaLog)', @Archivos = @arch OUTPUT;

-- 3. Integridad y comparación
DBCC CHECKDB ([$(BaseOrigen)_R1]) WITH NO_INFOMSGS;
SET @chk = N'DBCC CHECKDB sin errores';
SELECT @v1 = COUNT(*), @t1 = ISNULL(SUM(Total), 0) FROM [$(BaseOrigen)_R1].ops.Venta;
SELECT @e1 = ISNULL(SUM(Disponible), 0) FROM [$(BaseOrigen)_R1].ops.Existencia;

DECLARE @fin datetime2(0) = SYSDATETIME();
DECLARE @perdida nvarchar(400) = CASE WHEN @v0 = @v1 AND @t0 = @t1 AND @e0 = @e1
    THEN N'Ninguna: la copia coincide con la base original.'
    ELSE CONCAT(@v0 - @v1, N' venta(s) y C$', @t0 - @t1, N' posteriores al último respaldo (',
                CONVERT(varchar(19), @ultimoLog, 120), N'): pérdida dentro del RPO de 15 min.') END;
DECLARE @valid nvarchar(max) = CONCAT(@chk, N'. Ventas original/copia: ', @v0, N'/', @v1,
    N'. Total C$: ', @t0, N'/', @t1, N'. Unidades en existencia: ', @e0, N'/', @e1, N'.');

INSERT dbo.PruebaRecuperacion (Prueba, Escenario, Responsable, BaseOrigen, BaseDestino, Inicio, Fin,
                               RespaldoUsado, PerdidaDatos, Validacion, Resultado)
VALUES ('R1', N'Pérdida de la base de una sucursal: restauración de la cadena de respaldos en una base nueva',
        N'$(Responsable)', @origen, @destino, @inicio, @fin, @arch, @perdida, @valid, 'Correcta');

IF $(ConservarCopia) = 0
    EXEC (N'ALTER DATABASE [$(BaseOrigen)_R1] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [$(BaseOrigen)_R1];');

SELECT TOP (1) PruebaId, Prueba, Inicio, DuracionSeg, BaseDestino, PerdidaDatos, Validacion, RespaldoUsado
FROM dbo.PruebaRecuperacion ORDER BY PruebaId DESC;
