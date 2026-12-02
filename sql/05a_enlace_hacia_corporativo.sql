/* =====================================================================
   NexoGest · 05a_enlace_hacia_corporativo.sql
   Servidor vinculado LS_NEXO_COR, definido en la INSTANCIA DE SUCURSALES.
   Lo usan el Job de distribución (catálogos y despachos, flujos D1/D2) y
   el DBA para consultas técnicas de solo lectura (flujo Q1).
   Un servidor vinculado NO sincroniza nada por sí solo: solo da acceso.

   Modo      : SQLCMD · Variables:
     DestinoCORP         Azure: tcp:VM-NEXO-LAB01,1435   ·  Local: localhost\BD (bucle)
     ClaveLnkSucLeeCorp  clave real del login lnk_suc_lee_corp en la instancia
                         corporativa. ⚠ Pasarla al ejecutar (sqlcmd -v o :setvar
                         escrito en el momento); NO guardar el script con la clave.
   Seguridad :
   - Se elimina la asignación por defecto "todos los logins con su propia identidad".
   - Solo dos logins locales pueden usar el enlace: la cuenta del SQL Agent de esta
     instancia y el DBA que ejecuta el script. Ambos llegan como lnk_suc_lee_corp,
     que en corporativo solo puede LEER las vistas integ.* (script 04c).
   - rpc out desactivado: desde sucursales no se ejecuta nada en corporativo.
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [master];
SET NOCOUNT ON;

DECLARE @prov sysname;
DECLARE @p TABLE (Nombre sysname, Guid nvarchar(100), Descripcion nvarchar(300));
INSERT @p EXEC master.dbo.sp_enum_oledb_providers;
SELECT TOP (1) @prov = Nombre FROM @p WHERE Nombre IN (N'MSOLEDBSQL19', N'MSOLEDBSQL') ORDER BY Nombre DESC;
IF @prov IS NULL THROW 50300, N'No se encontró el proveedor Microsoft OLE DB Driver for SQL Server.', 1;

IF EXISTS (SELECT 1 FROM sys.servers WHERE name = N'LS_NEXO_COR')
    EXEC master.dbo.sp_dropserver @server = N'LS_NEXO_COR', @droplogins = 'droplogins';

EXEC master.dbo.sp_addlinkedserver
     @server = N'LS_NEXO_COR', @srvproduct = N'', @provider = @prov,
     @datasrc = N'$(DestinoCORP)',
     @provstr = N'Encrypt=yes;TrustServerCertificate=yes';     -- certificado autofirmado del laboratorio

EXEC master.dbo.sp_serveroption N'LS_NEXO_COR', N'data access', N'true';
EXEC master.dbo.sp_serveroption N'LS_NEXO_COR', N'rpc', N'false';
EXEC master.dbo.sp_serveroption N'LS_NEXO_COR', N'rpc out', N'false';
EXEC master.dbo.sp_serveroption N'LS_NEXO_COR', N'remote proc transaction promotion', N'false';
EXEC master.dbo.sp_serveroption N'LS_NEXO_COR', N'connect timeout', N'10';
EXEC master.dbo.sp_serveroption N'LS_NEXO_COR', N'query timeout', N'60';

-- Quitar la asignación por defecto (todos los logins) y mapear solo los necesarios
EXEC master.dbo.sp_droplinkedsrvlogin @rmtsrvname = N'LS_NEXO_COR', @locallogin = NULL;

DECLARE @agente sysname = (SELECT TOP (1) service_account FROM sys.dm_server_services
                           WHERE servicename LIKE N'SQL Server Agent%');
DECLARE @locales TABLE (Login sysname PRIMARY KEY);
INSERT @locales SELECT ORIGINAL_LOGIN();
IF @agente IS NOT NULL AND SUSER_ID(@agente) IS NOT NULL AND @agente <> ORIGINAL_LOGIN()
    INSERT @locales VALUES (@agente);

DECLARE @l sysname;
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT Login FROM @locales;
OPEN c; FETCH NEXT FROM c INTO @l;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC master.dbo.sp_addlinkedsrvlogin @rmtsrvname = N'LS_NEXO_COR', @useself = N'False',
         @locallogin = @l, @rmtuser = N'lnk_suc_lee_corp', @rmtpassword = N'$(ClaveLnkSucLeeCorp)';
    PRINT N'LS_NEXO_COR: ' + @l + N' -> lnk_suc_lee_corp';
    FETCH NEXT FROM c INTO @l;
END
CLOSE c; DEALLOCATE c;
IF @agente IS NULL OR SUSER_ID(@agente) IS NULL
    PRINT N'Aviso: no se encontró el login del SQL Agent; el Job no podrá usar el enlace hasta mapearlo.';

-- Prueba de conexión (falla si la clave o el destino no son correctos)
EXEC master.dbo.sp_testlinkedserver N'LS_NEXO_COR';
PRINT N'LS_NEXO_COR conectado con ' + @prov;

SELECT s.name, s.provider, s.data_source, s.is_data_access_enabled, s.is_rpc_out_enabled,
       ll.local_principal_id, SUSER_NAME(ll.local_principal_id) AS LoginLocal, ll.remote_name AS LoginRemoto
FROM sys.servers AS s JOIN sys.linked_logins AS ll ON ll.server_id = s.server_id
WHERE s.name = N'LS_NEXO_COR';
