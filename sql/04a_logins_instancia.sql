/* =====================================================================
   NexoGest · 04a_logins_instancia.sql
   Inicios de sesión (nivel servidor) de cuentas de servicio e integración.
   NO contiene contraseñas: cada login se crea con una clave aleatoria que
   nadie conoce. Después, el DBA asigna la clave real desde SSMS, sin
   guardarla en ningún archivo:
       ALTER LOGIN [svc_app_norte] WITH PASSWORD = N'...';
   y la registra solo en el gestor de contraseñas del equipo y en las
   variables de entorno del backend.

   Modo      : SQLCMD · Variable Instancia:
               SUC   -> instancia de sucursales (VM-NEXO-LAB01)
               CORP  -> instancia corporativa  (VM-NEXO-LAB01\CORP)
               LOCAL -> instancia de desarrollo con las cinco bases
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [master];
SET NOCOUNT ON;

DECLARE @inst varchar(5) = '$(Instancia)';
IF @inst NOT IN ('SUC', 'CORP', 'LOCAL') THROW 50200, N'Instancia debe ser SUC, CORP o LOCAL.', 1;

DECLARE @L TABLE (Nombre sysname, Instancia varchar(5), Base sysname, Proposito nvarchar(120));
INSERT @L VALUES
 (N'svc_app_central',     'SUC',  N'Nexo_Central',     N'Backend: operaciones de la sucursal Central'),
 (N'svc_app_norte',       'SUC',  N'Nexo_Norte',       N'Backend: operaciones de la sucursal Norte'),
 (N'svc_app_sur',         'SUC',  N'Nexo_Sur',         N'Backend: operaciones de la sucursal Sur'),
 (N'svc_app_este',        'SUC',  N'Nexo_Este',        N'Backend: operaciones de la sucursal Este'),
 (N'lnk_cor_integra',     'SUC',  N'Nexo_Central',     N'Destino de LS_NEXO_SUC: leer pendientes y confirmar'),
 (N'lnk_lectura_tecnica', 'SUC',  N'Nexo_Central',     N'Destino de LS_NEXO_SUC para consultas técnicas de solo lectura'),
 (N'svc_app_corp',        'CORP', N'Nexo_Corporativa', N'Backend: catálogos, almacén y reportes'),
 (N'lnk_suc_lee_corp',    'CORP', N'Nexo_Corporativa', N'Destino de LS_NEXO_COR: leer catálogos y despachos');

DECLARE @n sysname, @db sysname, @sql nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT Nombre, Base FROM @L WHERE Instancia = @inst OR @inst = 'LOCAL';
OPEN c; FETCH NEXT FROM c INTO @n, @db;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF SUSER_ID(@n) IS NULL
    BEGIN
        -- clave aleatoria desconocida; cumple la política de complejidad de Windows
        SET @sql = N'CREATE LOGIN ' + QUOTENAME(@n) + N' WITH PASSWORD = N'''
                 + REPLACE(CONVERT(nvarchar(36), NEWID()), N'-', N'') + N'Aa9!' + N''', '
                 + N'DEFAULT_DATABASE = ' + QUOTENAME(@db) + N', CHECK_POLICY = ON, CHECK_EXPIRATION = OFF;';
        EXEC (@sql);
        PRINT N'Login creado: ' + @n + N' (asignar la clave real con ALTER LOGIN)';
    END
    ELSE PRINT N'Ya existía: ' + @n;
    FETCH NEXT FROM c INTO @n, @db;
END
CLOSE c; DEALLOCATE c;

/* En las instancias del laboratorio (NO en una PC personal), además:
       ALTER LOGIN [sa] DISABLE;
   Los DBA usan logins individuales con autenticación de Windows o SQL. */

SELECT name AS Login, type_desc, is_disabled, default_database_name, create_date
FROM sys.server_principals
WHERE name LIKE N'svc[_]app[_]%' OR name LIKE N'lnk[_]%'
ORDER BY name;
