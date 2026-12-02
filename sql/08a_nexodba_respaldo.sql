/* =====================================================================
   NexoGest · 08a_nexodba_respaldo.sql
   Base utilitaria NexoDBA (una por instancia) con:
     dbo.usp_Respaldar         FULL | DIFF | LOG con CHECKSUM y compresión;
                               el FULL se verifica con RESTORE VERIFYONLY
     dbo.usp_LimpiarRespaldos  retención por días (.bak y .trn)
     dbo.usp_RestaurarCadena   restaura completo + último diferencial + logs,
                               opcionalmente hasta un instante (STOPAT),
                               SIEMPRE con otro nombre: nunca reemplaza la original
     dbo.PruebaRecuperacion    bitácora de las pruebas R1–R4 (inciso 8.3)
   Se ejecuta en cada instancia (sucursales y CORP). No requiere variables.
   Versión: 1.0 · 2026-12-02
   ===================================================================== */
:on error exit
SET NOCOUNT ON;
USE [master];
IF DB_ID(N'NexoDBA') IS NULL
BEGIN
    CREATE DATABASE [NexoDBA];
    ALTER DATABASE [NexoDBA] SET RECOVERY SIMPLE;     -- solo herramientas y bitácora; se respalda completo a diario
    PRINT N'Creada NexoDBA';
END
GO
USE [NexoDBA];
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF OBJECT_ID(N'dbo.PruebaRecuperacion') IS NULL
CREATE TABLE dbo.PruebaRecuperacion (
    PruebaId       int IDENTITY(1,1) NOT NULL CONSTRAINT PK_PruebaRecuperacion PRIMARY KEY,
    Prueba         varchar(4)     NOT NULL CONSTRAINT CK_PruebaRecuperacion_Prueba CHECK (Prueba IN ('R1', 'R2', 'R3', 'R4')),
    Escenario      nvarchar(200)  NOT NULL,
    Responsable    nvarchar(120)  NOT NULL,
    Instancia      sysname        NOT NULL CONSTRAINT DF_PruebaRecuperacion_Instancia DEFAULT (@@SERVERNAME),
    BaseOrigen     sysname        NULL,
    BaseDestino    sysname        NULL,
    Inicio         datetime2(0)   NOT NULL,
    Fin            datetime2(0)   NOT NULL,
    DuracionSeg    AS DATEDIFF(SECOND, Inicio, Fin),
    RespaldoUsado  nvarchar(max)  NULL,
    PerdidaDatos   nvarchar(400)  NULL,
    Validacion     nvarchar(max)  NULL,
    Resultado      varchar(10)    NOT NULL CONSTRAINT CK_PruebaRecuperacion_Resultado CHECK (Resultado IN ('Correcta', 'Fallida')),
    EjecutadoPor   sysname        NOT NULL CONSTRAINT DF_PruebaRecuperacion_Login DEFAULT (ORIGINAL_LOGIN())
);
GO

/* ---------------- Respaldar ---------------- */
CREATE OR ALTER PROCEDURE dbo.usp_Respaldar
    @Tipo       varchar(4),            -- FULL | DIFF | LOG
    @Bases      nvarchar(max),         -- lista separada por comas
    @Ruta       nvarchar(260),         -- carpeta raíz; se crea una subcarpeta por base
    @SoloCopia  bit = 0                -- COPY_ONLY: no altera la cadena de respaldos
AS
BEGIN
    SET NOCOUNT ON;
    IF @Tipo NOT IN ('FULL', 'DIFF', 'LOG') THROW 50600, N'Tipo de respaldo inválido (FULL, DIFF o LOG).', 1;
    IF RIGHT(@Ruta, 1) <> NCHAR(92) SET @Ruta += NCHAR(92);

    DECLARE @db sysname, @dir nvarchar(400), @arch nvarchar(500), @sql nvarchar(max), @nombre nvarchar(128),
            @sello char(15) = FORMAT(SYSDATETIME(), 'yyyyMMdd_HHmmss'), @fallas int = 0, @msg nvarchar(2000);

    DECLARE c CURSOR LOCAL FAST_FORWARD FOR
        SELECT d.name
        FROM sys.databases AS d
        JOIN STRING_SPLIT(@Bases, N',') AS s ON d.name = LTRIM(RTRIM(s.value))
        WHERE d.state_desc = N'ONLINE' AND d.is_read_only = 0
          AND (@Tipo <> 'LOG'  OR (d.recovery_model_desc <> N'SIMPLE'
               AND EXISTS (SELECT 1 FROM sys.database_recovery_status AS r
                           WHERE r.database_id = d.database_id AND r.last_log_backup_lsn IS NOT NULL)))
          AND (@Tipo <> 'DIFF' OR (d.name <> N'master'
               AND EXISTS (SELECT 1 FROM sys.master_files AS f
                           WHERE f.database_id = d.database_id AND f.differential_base_lsn IS NOT NULL)));
    OPEN c; FETCH NEXT FROM c INTO @db;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        BEGIN TRY
            SET @dir = @Ruta + @db;
            EXEC master.sys.xp_create_subdir @dir;
            SET @arch = @dir + NCHAR(92) + @db + N'_' + @Tipo + N'_' + @sello + CASE @Tipo WHEN 'LOG' THEN N'.trn' ELSE N'.bak' END;
            SET @nombre = LEFT(@db + N' ' + @Tipo + N' ' + @sello, 128);
            SET @sql = CASE @Tipo WHEN 'LOG' THEN N'BACKUP LOG ' ELSE N'BACKUP DATABASE ' END + QUOTENAME(@db)
                     + N' TO DISK = @a WITH CHECKSUM, COMPRESSION, INIT, NAME = @n'
                     + CASE WHEN @Tipo = 'DIFF' THEN N', DIFFERENTIAL' ELSE N'' END
                     + CASE WHEN @SoloCopia = 1 THEN N', COPY_ONLY' ELSE N'' END + N';';
            EXEC sys.sp_executesql @sql, N'@a nvarchar(500), @n nvarchar(128)', @a = @arch, @n = @nombre;
            IF @Tipo = 'FULL'
                EXEC sys.sp_executesql N'RESTORE VERIFYONLY FROM DISK = @a WITH CHECKSUM;', N'@a nvarchar(500)', @a = @arch;
            PRINT @Tipo + N' OK: ' + @arch;
        END TRY
        BEGIN CATCH
            SET @fallas += 1;
            PRINT @Tipo + N' FALLÓ en ' + @db + N': ' + ERROR_MESSAGE();
        END CATCH
        FETCH NEXT FROM c INTO @db;
    END
    CLOSE c; DEALLOCATE c;
    IF @fallas > 0
    BEGIN
        SET @msg = CONCAT(N'Respaldo ', @Tipo, N' con ', @fallas, N' base(s) en error.');
        THROW 50601, @msg, 1;
    END
END
GO

/* ---------------- Retención ---------------- */
CREATE OR ALTER PROCEDURE dbo.usp_LimpiarRespaldos
    @Ruta  nvarchar(260),
    @Dias  int = 7
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @antes datetime = DATEADD(DAY, -@Dias, GETDATE());
    -- 0 = archivos de respaldo; último parámetro 1 = incluir subcarpetas de primer nivel
    EXEC master.sys.xp_delete_file 0, @Ruta, N'bak', @antes, 1;
    EXEC master.sys.xp_delete_file 0, @Ruta, N'trn', @antes, 1;
    PRINT CONCAT(N'Eliminados los respaldos anteriores a ', CONVERT(varchar(19), @antes, 120), N' en ', @Ruta);
END
GO

/* ---------------- Restaurar una cadena (siempre con otro nombre) ---------------- */
CREATE OR ALTER PROCEDURE dbo.usp_RestaurarCadena
    @Origen     sysname,
    @Destino    sysname,
    @RutaDatos  nvarchar(260),
    @RutaLog    nvarchar(260),
    @Hasta      datetime = NULL,          -- NULL = lo más reciente; con valor = recuperación a un instante (STOPAT)
    @Archivos   nvarchar(max) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    IF @Destino = @Origen THROW 50610, N'La restauración de prueba usa OTRO nombre; nunca reemplaza la base original.', 1;
    IF DB_ID(@Destino) IS NOT NULL THROW 50611, N'La base destino ya existe; elimínela antes de restaurar.', 1;
    IF RIGHT(@RutaDatos, 1) <> NCHAR(92) SET @RutaDatos += NCHAR(92);
    IF RIGHT(@RutaLog, 1)   <> NCHAR(92) SET @RutaLog   += NCHAR(92);
    DECLARE @lim datetime = ISNULL(@Hasta, GETDATE());

    -- 1. Último respaldo completo terminado antes del límite
    DECLARE @fullId int, @fullCk numeric(25,0), @baseLast numeric(25,0), @fullArch nvarchar(260);
    SELECT TOP (1) @fullId = bs.backup_set_id, @fullCk = bs.checkpoint_lsn, @baseLast = bs.last_lsn,
                   @fullArch = mf.physical_device_name
    FROM msdb.dbo.backupset AS bs
    JOIN msdb.dbo.backupmediafamily AS mf ON mf.media_set_id = bs.media_set_id
    WHERE bs.database_name = @Origen AND bs.type = 'D' AND bs.backup_finish_date <= @lim
    ORDER BY bs.backup_finish_date DESC;
    IF @fullId IS NULL THROW 50612, N'No hay un respaldo completo anterior al instante pedido.', 1;

    -- 2. Diferencial más reciente basado en ese completo
    DECLARE @difArch nvarchar(260), @difLast numeric(25,0);
    SELECT TOP (1) @difArch = mf.physical_device_name, @difLast = bs.last_lsn
    FROM msdb.dbo.backupset AS bs
    JOIN msdb.dbo.backupmediafamily AS mf ON mf.media_set_id = bs.media_set_id
    WHERE bs.database_name = @Origen AND bs.type = 'I' AND bs.differential_base_lsn = @fullCk
      AND bs.backup_finish_date <= @lim
    ORDER BY bs.backup_finish_date DESC;
    IF @difArch IS NOT NULL SET @baseLast = @difLast;

    -- 3. Logs posteriores, hasta el que contiene el instante pedido
    DECLARE @L TABLE (Orden int IDENTITY, Archivo nvarchar(260));
    DECLARE @la nvarchar(260), @lf datetime, @alcanzado bit = 0;
    DECLARE lg CURSOR LOCAL FAST_FORWARD FOR
        SELECT mf.physical_device_name, bs.backup_finish_date
        FROM msdb.dbo.backupset AS bs
        JOIN msdb.dbo.backupmediafamily AS mf ON mf.media_set_id = bs.media_set_id
        WHERE bs.database_name = @Origen AND bs.type = 'L' AND bs.last_lsn > @baseLast
        ORDER BY bs.first_lsn;
    OPEN lg; FETCH NEXT FROM lg INTO @la, @lf;
    WHILE @@FETCH_STATUS = 0 AND @alcanzado = 0
    BEGIN
        IF @Hasta IS NULL AND @lf > @lim BREAK;
        INSERT @L (Archivo) VALUES (@la);
        IF @Hasta IS NOT NULL AND @lf >= @Hasta SET @alcanzado = 1;
        FETCH NEXT FROM lg INTO @la, @lf;
    END
    CLOSE lg; DEALLOCATE lg;

    -- 4. Reubicar los archivos con el nombre de la base destino
    DECLARE @move nvarchar(max);
    SELECT @move = STRING_AGG(CAST(N'MOVE N''' + bf.logical_name + N''' TO N'''
                    + CASE WHEN bf.file_type = 'L' THEN @RutaLog ELSE @RutaDatos END
                    + @Destino + N'_' + bf.logical_name
                    + CASE WHEN bf.file_type = 'L' THEN N'.ldf' WHEN bf.file_number = 1 THEN N'.mdf' ELSE N'.ndf' END
                    + N'''' AS nvarchar(max)), N', ')
    FROM msdb.dbo.backupfile AS bf
    WHERE bf.backup_set_id = @fullId AND bf.file_type IN ('D', 'L');

    -- 5. Restaurar
    DECLARE @sql nvarchar(max);
    SET @sql = N'RESTORE DATABASE ' + QUOTENAME(@Destino) + N' FROM DISK = @a WITH ' + @move + N', NORECOVERY, CHECKSUM;';
    EXEC sys.sp_executesql @sql, N'@a nvarchar(260)', @a = @fullArch;
    SET @Archivos = N'COMPLETO: ' + @fullArch;

    IF @difArch IS NOT NULL
    BEGIN
        SET @sql = N'RESTORE DATABASE ' + QUOTENAME(@Destino) + N' FROM DISK = @a WITH NORECOVERY, CHECKSUM;';
        EXEC sys.sp_executesql @sql, N'@a nvarchar(260)', @a = @difArch;
        SET @Archivos += NCHAR(10) + N'DIFERENCIAL: ' + @difArch;
    END

    DECLARE @i int = 1, @n int = (SELECT COUNT(*) FROM @L);
    WHILE @i <= @n
    BEGIN
        SELECT @la = Archivo FROM @L WHERE Orden = @i;
        SET @sql = N'RESTORE LOG ' + QUOTENAME(@Destino) + N' FROM DISK = @a WITH NORECOVERY, CHECKSUM'
                 + CASE WHEN @Hasta IS NOT NULL THEN N', STOPAT = @h' ELSE N'' END + N';';
        EXEC sys.sp_executesql @sql, N'@a nvarchar(260), @h datetime', @a = @la, @h = @Hasta;
        SET @Archivos += NCHAR(10) + N'LOG: ' + @la;
        SET @i += 1;
    END

    SET @sql = N'RESTORE DATABASE ' + QUOTENAME(@Destino) + N' WITH RECOVERY;';
    EXEC (@sql);
    IF @Hasta IS NOT NULL SET @Archivos += NCHAR(10) + N'STOPAT: ' + CONVERT(varchar(23), @Hasta, 121);
END
GO
PRINT N'08a aplicado en ' + @@SERVERNAME;
