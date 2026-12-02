/* =====================================================================
   NexoGest · 01a_crear_bases_sucursales.sql
   Crea las cuatro bases de sucursal: Nexo_Central, Nexo_Norte, Nexo_Sur,
   Nexo_Este. Un archivo de datos y uno de log por base (el multarchivo
   se demuestra en Nexo_Corporativa, script 01b).

   Dónde     : Azure -> instancia predeterminada VM-NEXO-LAB01 (sucursales)
               Local -> instancia de desarrollo (VictusKZ\BD)
   Modo      : SQLCMD (en SSMS: menú Query > SQLCMD Mode)
   Variables : DataPath y LogPath (con o sin "\" final)
               Azure: DataPath = F:\data\   LogPath = G:\log\
   Idempotente: si la base ya existe, no la toca.
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
SET NOCOUNT ON;

DECLARE @bases TABLE (Nombre sysname PRIMARY KEY);
INSERT @bases VALUES (N'Nexo_Central'), (N'Nexo_Norte'), (N'Nexo_Sur'), (N'Nexo_Este');

DECLARE @data nvarchar(260) = N'$(DataPath)', @log nvarchar(260) = N'$(LogPath)',
        @db sysname, @sql nvarchar(max);
IF RIGHT(@data, 1) <> NCHAR(92) SET @data += NCHAR(92);   -- 92 = '\'
IF RIGHT(@log, 1)  <> NCHAR(92) SET @log  += NCHAR(92);

DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT Nombre FROM @bases;
OPEN c; FETCH NEXT FROM c INTO @db;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF DB_ID(@db) IS NULL
    BEGIN
        SET @sql = N'CREATE DATABASE ' + QUOTENAME(@db) + N'
ON PRIMARY (NAME = ' + QUOTENAME(@db + N'_Datos') + N', FILENAME = ''' + @data + @db + N'.mdf'',
            SIZE = 64MB, FILEGROWTH = 64MB)
LOG ON     (NAME = ' + QUOTENAME(@db + N'_Log') + N',   FILENAME = ''' + @log + @db + N'_log.ldf'',
            SIZE = 64MB, FILEGROWTH = 64MB);';
        EXEC (@sql);

        SET @sql = N'ALTER DATABASE ' + QUOTENAME(@db) + N' SET RECOVERY FULL;
ALTER DATABASE ' + QUOTENAME(@db) + N' SET PAGE_VERIFY CHECKSUM;
ALTER DATABASE ' + QUOTENAME(@db) + N' SET TRUSTWORTHY OFF;
ALTER DATABASE ' + QUOTENAME(@db) + N' SET DB_CHAINING OFF;
ALTER DATABASE ' + QUOTENAME(@db) + N' SET QUERY_STORE = ON;';
        EXEC (@sql);
        PRINT N'Creada ' + @db;
    END
    ELSE PRINT N'Ya existía ' + @db + N' (sin cambios)';
    FETCH NEXT FROM c INTO @db;
END
CLOSE c; DEALLOCATE c;

-- Verificación
SELECT d.name AS Base, d.recovery_model_desc, mf.type_desc, mf.physical_name, mf.size * 8 / 1024 AS MB
FROM sys.databases d JOIN sys.master_files mf ON mf.database_id = d.database_id
WHERE d.name IN (N'Nexo_Central', N'Nexo_Norte', N'Nexo_Sur', N'Nexo_Este')
ORDER BY d.name, mf.file_id;
