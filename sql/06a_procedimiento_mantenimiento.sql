/* =====================================================================
   NexoGest · 06a_procedimiento_mantenimiento.sql
   Crea dba.usp_MantenimientoIndices en UNA base Nexo_*. Lo llama el Job
   semanal de mantenimiento (06b/06c). Se ejecuta una vez por base.
   Criterio (inciso 8 del entregable · mantenimiento y optimización):
     fragmentación >= 30 % y >= 100 páginas -> REBUILD
     fragmentación >= 10 % y >= 100 páginas -> REORGANIZE
     después, estadísticas actualizadas (sp_updatestats)
   Registra cada acción en dba.BitacoraMantenimiento como evidencia.
   Modo      : SQLCMD · Variable BaseDatos
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [$(BaseDatos)];
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF SCHEMA_ID(N'dba') IS NULL EXEC (N'CREATE SCHEMA dba');
GO
IF OBJECT_ID(N'dba.BitacoraMantenimiento') IS NULL
CREATE TABLE dba.BitacoraMantenimiento (
    Id              bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_BitacoraMantenimiento PRIMARY KEY,
    FechaUTC        datetime2(3)   NOT NULL CONSTRAINT DF_BitacoraMantenimiento_Fecha DEFAULT (SYSUTCDATETIME()),
    Objeto          nvarchar(300)  NOT NULL,
    Accion          varchar(20)    NOT NULL,
    Fragmentacion   decimal(5,2)   NULL,
    Paginas         bigint         NULL,
    DuracionMs      int            NULL
);
GO
CREATE OR ALTER PROCEDURE dba.usp_MantenimientoIndices
    @UmbralReorganizar decimal(5,2) = 10,
    @UmbralReconstruir decimal(5,2) = 30,
    @MinPaginas        int = 100
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @obj nvarchar(300), @accion varchar(20), @frag decimal(5,2), @pag bigint,
            @sql nvarchar(max), @t0 datetime2(3);

    DECLARE c CURSOR LOCAL FAST_FORWARD FOR
        SELECT QUOTENAME(i.name) + N' ON ' + QUOTENAME(SCHEMA_NAME(o.schema_id)) + N'.' + QUOTENAME(o.name),
               CASE WHEN ps.avg_fragmentation_in_percent >= @UmbralReconstruir THEN 'REBUILD' ELSE 'REORGANIZE' END,
               CAST(ps.avg_fragmentation_in_percent AS decimal(5,2)), ps.page_count
        FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, 'LIMITED') AS ps
        JOIN sys.indexes AS i ON i.object_id = ps.object_id AND i.index_id = ps.index_id
        JOIN sys.objects AS o ON o.object_id = ps.object_id
        WHERE o.is_ms_shipped = 0 AND i.name IS NOT NULL
          AND ps.avg_fragmentation_in_percent >= @UmbralReorganizar
          AND ps.page_count >= @MinPaginas;
    OPEN c; FETCH NEXT FROM c INTO @obj, @accion, @frag, @pag;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @t0 = SYSUTCDATETIME();
        SET @sql = N'ALTER INDEX ' + @obj + N' ' + @accion + N';';
        EXEC (@sql);
        INSERT dba.BitacoraMantenimiento (Objeto, Accion, Fragmentacion, Paginas, DuracionMs)
        VALUES (@obj, @accion, @frag, @pag, DATEDIFF(MILLISECOND, @t0, SYSUTCDATETIME()));
        FETCH NEXT FROM c INTO @obj, @accion, @frag, @pag;
    END
    CLOSE c; DEALLOCATE c;

    SET @t0 = SYSUTCDATETIME();
    EXEC sys.sp_updatestats;
    INSERT dba.BitacoraMantenimiento (Objeto, Accion, DuracionMs)
    VALUES (DB_NAME(), 'ESTADISTICAS', DATEDIFF(MILLISECOND, @t0, SYSUTCDATETIME()));
END
GO
PRINT N'06a aplicado en $(BaseDatos)';
