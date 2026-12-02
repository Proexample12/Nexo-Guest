/* =====================================================================
   NexoGest · 01b_crear_base_corporativa.sql
   Crea Nexo_Corporativa con almacenamiento multarchivo (inciso 9):
     PRIMARY         -> solo objetos de sistema           (Nexo_Corporativa.mdf)
     FG_MAESTROS     -> catálogos y seguridad de la app   (1 NDF)
     FG_OPERACIONES  -> almacén, consolidado, integración (2 NDF) · DEFAULT
     FG_INDICES      -> índices no agrupados              (1 NDF)
     LOG             -> registro de transacciones         (1 LDF)

   Dónde     : Azure -> instancia VM-NEXO-LAB01\CORP (puerto 1435)
               Local -> instancia de desarrollo (VictusKZ\BD)
   Modo      : SQLCMD (en SSMS: menú Query > SQLCMD Mode)
   Variables : DataPath y LogPath (con o sin "\" final)
               Azure: DataPath = F:\CORP\Data\   LogPath = G:\CORP\Log\
   Nota      : varios archivos no mejoran el rendimiento por sí solos; aquí
               sirven para separar tipos de datos y permitir respaldos y
               mantenimiento por grupo de archivos.
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
SET NOCOUNT ON;

IF DB_ID(N'Nexo_Corporativa') IS NULL
BEGIN
    DECLARE @d nvarchar(260) = N'$(DataPath)', @l nvarchar(260) = N'$(LogPath)', @sql nvarchar(max);
    IF RIGHT(@d, 1) <> NCHAR(92) SET @d += NCHAR(92);   -- 92 = '\'
    IF RIGHT(@l, 1) <> NCHAR(92) SET @l += NCHAR(92);
    SET @sql = N'
CREATE DATABASE [Nexo_Corporativa]
ON PRIMARY
  (NAME = N''NexoCorp_Primario'',   FILENAME = N''' + @d + N'Nexo_Corporativa.mdf'',       SIZE = 32MB,  FILEGROWTH = 32MB),
FILEGROUP [FG_MAESTROS]
  (NAME = N''NexoCorp_Maestros1'',  FILENAME = N''' + @d + N'Nexo_Corp_Maestros1.ndf'',    SIZE = 64MB,  FILEGROWTH = 64MB),
FILEGROUP [FG_OPERACIONES]
  (NAME = N''NexoCorp_Operaciones1'', FILENAME = N''' + @d + N'Nexo_Corp_Operaciones1.ndf'', SIZE = 128MB, FILEGROWTH = 64MB),
  (NAME = N''NexoCorp_Operaciones2'', FILENAME = N''' + @d + N'Nexo_Corp_Operaciones2.ndf'', SIZE = 128MB, FILEGROWTH = 64MB),
FILEGROUP [FG_INDICES]
  (NAME = N''NexoCorp_Indices1'',   FILENAME = N''' + @d + N'Nexo_Corp_Indices1.ndf'',     SIZE = 64MB,  FILEGROWTH = 64MB)
LOG ON
  (NAME = N''NexoCorp_Log'',        FILENAME = N''' + @l + N'Nexo_Corporativa_log.ldf'',   SIZE = 128MB, FILEGROWTH = 64MB);';
    EXEC (@sql);

    ALTER DATABASE [Nexo_Corporativa] MODIFY FILEGROUP [FG_OPERACIONES] DEFAULT;
    ALTER DATABASE [Nexo_Corporativa] SET RECOVERY FULL;
    ALTER DATABASE [Nexo_Corporativa] SET PAGE_VERIFY CHECKSUM;
    ALTER DATABASE [Nexo_Corporativa] SET TRUSTWORTHY OFF;
    ALTER DATABASE [Nexo_Corporativa] SET DB_CHAINING OFF;
    ALTER DATABASE [Nexo_Corporativa] SET QUERY_STORE = ON;
    PRINT N'Creada Nexo_Corporativa';
END
ELSE PRINT N'Ya existía Nexo_Corporativa (sin cambios)';
GO

-- Verificación: archivos y grupos de archivos
USE [Nexo_Corporativa];
SELECT fg.name AS GrupoArchivos, fg.is_default AS PorDefecto, df.name AS ArchivoLogico,
       df.type_desc, df.physical_name, df.size * 8 / 1024 AS MB,
       CONCAT(df.growth * 8 / 1024, ' MB') AS Crecimiento
FROM sys.database_files df
LEFT JOIN sys.filegroups fg ON fg.data_space_id = df.data_space_id
ORDER BY df.type, fg.name, df.file_id;
