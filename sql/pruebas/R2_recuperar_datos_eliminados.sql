/* =====================================================================
   NexoGest · pruebas/R2_recuperar_datos_eliminados.sql    (inciso 8.3 · prueba 2)
   Escenario: alguien borra por error la lista de precios MAYORISTA en corporativo.
   Procedimiento:
     1. Respaldo de log previo (la cadena queda al día) y control de filas.
     2. Incidente simulado: DELETE de cat.Precio (lista Mayorista).
     3. Respaldo de log posterior (contiene el borrado).
     4. Restauración a un instante (STOPAT) justo antes del borrado en una base
        nueva (Nexo_Corporativa_R2).
     5. Reinserción de las filas faltantes en la base original y validación.
   La auditoría de servidor (04d) registra el DELETE: quién, cuándo y desde dónde.

   Dónde     : instancia corporativa
   Modo      : SQLCMD · Variables:
     RutaDatos     Azure: F:\CORP\Data\   RutaLog Azure: G:\CORP\Log\
     RutaRespaldo  Azure: F:\CORP\Backup\
     Responsable   nombre de quien ejecuta la prueba
   Versión   : 1.0 · 2026-12-02
   ===================================================================== */
:on error exit
USE [NexoDBA];
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @inicio datetime2(0) = SYSDATETIME(), @arch nvarchar(max), @antes datetime,
        @n0 int, @nBorrado int, @n1 int, @reins int;

-- 1. Cadena al día: completo si no existe y log previo
IF NOT EXISTS (SELECT 1 FROM msdb.dbo.backupset WHERE database_name = N'Nexo_Corporativa' AND type = 'D')
    EXEC dbo.usp_Respaldar @Tipo = 'FULL', @Bases = N'Nexo_Corporativa', @Ruta = N'$(RutaRespaldo)';
EXEC dbo.usp_Respaldar @Tipo = 'LOG', @Bases = N'Nexo_Corporativa', @Ruta = N'$(RutaRespaldo)';
SELECT @n0 = COUNT(*) FROM Nexo_Corporativa.cat.Precio WHERE Lista = 'Mayorista';
IF @n0 = 0 THROW 50630, N'No hay precios mayoristas que usar en la prueba.', 1;

-- 2. Incidente simulado
WAITFOR DELAY '00:00:02';
SET @antes = GETDATE();
WAITFOR DELAY '00:00:02';
DELETE Nexo_Corporativa.cat.Precio WHERE Lista = 'Mayorista';
SET @nBorrado = @@ROWCOUNT;

-- 3. Log que contiene el borrado
EXEC dbo.usp_Respaldar @Tipo = 'LOG', @Bases = N'Nexo_Corporativa', @Ruta = N'$(RutaRespaldo)';

-- 4. Restaurar a un instante anterior al borrado
IF DB_ID(N'Nexo_Corporativa_R2') IS NOT NULL
    EXEC (N'ALTER DATABASE [Nexo_Corporativa_R2] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [Nexo_Corporativa_R2];');
EXEC dbo.usp_RestaurarCadena @Origen = N'Nexo_Corporativa', @Destino = N'Nexo_Corporativa_R2',
     @RutaDatos = N'$(RutaDatos)', @RutaLog = N'$(RutaLog)', @Hasta = @antes, @Archivos = @arch OUTPUT;

-- 5. Reinsertar solo lo que falta, con sus Id originales
SET IDENTITY_INSERT Nexo_Corporativa.cat.Precio ON;
INSERT Nexo_Corporativa.cat.Precio (PrecioId, ProductoId, Lista, Desde, Importe, ModificadoUTC)
SELECT r.PrecioId, r.ProductoId, r.Lista, r.Desde, r.Importe, r.ModificadoUTC
FROM Nexo_Corporativa_R2.cat.Precio AS r
WHERE r.Lista = 'Mayorista'
  AND NOT EXISTS (SELECT 1 FROM Nexo_Corporativa.cat.Precio AS p WHERE p.PrecioId = r.PrecioId);
SET @reins = @@ROWCOUNT;
SET IDENTITY_INSERT Nexo_Corporativa.cat.Precio OFF;
SELECT @n1 = COUNT(*) FROM Nexo_Corporativa.cat.Precio WHERE Lista = 'Mayorista';

EXEC (N'ALTER DATABASE [Nexo_Corporativa_R2] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [Nexo_Corporativa_R2];');

DECLARE @fin datetime2(0) = SYSDATETIME();
INSERT dbo.PruebaRecuperacion (Prueba, Escenario, Responsable, BaseOrigen, BaseDestino, Inicio, Fin,
                               RespaldoUsado, PerdidaDatos, Validacion, Resultado)
VALUES ('R2', N'Borrado accidental de la lista de precios mayorista; recuperación a un instante (STOPAT)',
        N'$(Responsable)', N'Nexo_Corporativa', N'Nexo_Corporativa_R2 (temporal)', @inicio, @fin, @arch,
        CASE WHEN @n1 = @n0 THEN N'Ninguna: se recuperaron todas las filas borradas.'
             ELSE CONCAT(@n0 - @n1, N' fila(s) sin recuperar.') END,
        CONCAT(N'Precios mayoristas antes/borrados/reinsertados/después: ', @n0, N'/', @nBorrado, N'/', @reins, N'/', @n1,
               N'. Restaurado hasta ', CONVERT(varchar(23), @antes, 121), N'.'),
        CASE WHEN @n1 = @n0 AND @reins = @nBorrado THEN 'Correcta' ELSE 'Fallida' END);

SELECT TOP (1) PruebaId, Prueba, Inicio, DuracionSeg, PerdidaDatos, Validacion, Resultado, RespaldoUsado
FROM dbo.PruebaRecuperacion ORDER BY PruebaId DESC;
