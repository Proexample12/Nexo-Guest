/* =====================================================================
   NexoGest · 05b_enlace_hacia_sucursales.sql
   Servidor vinculado LS_NEXO_SUC, definido en la INSTANCIA CORPORATIVA.
   Lo usa el Job de consolidación (flujos C1/C2) y el DBA para consultas
   técnicas. Como las cuatro bases de sucursal comparten instancia en el
   laboratorio, un solo enlace las alcanza; el permiso se concede base por
   base. En la empresa habría cuatro: LS_CENTRAL, LS_NORTE, LS_SUR, LS_ESTE.

   Modo      : SQLCMD · Variables:
     DestinoSUC          Azure: tcp:VM-NEXO-LAB01,1433   ·  Local: localhost\BD (bucle)
     ClaveLnkCorIntegra  clave real del login lnk_cor_integra en la instancia de
                         sucursales. ⚠ Pasarla al ejecutar; NO guardar el script con la clave.
   Seguridad :
   - Solo la cuenta del SQL Agent de esta instancia y el DBA que ejecuta el script
     pueden usar el enlace; ambos llegan como lnk_cor_integra (rol_integracion:
     leer pendientes y existencias, ejecutar la confirmación; nada más).
   - rpc out activado solo para integ.usp_ConfirmarEventos.
   - Sin promoción a transacción distribuida: cada paso es una transacción local.
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [master];
SET NOCOUNT ON;

DECLARE @prov sysname;
DECLARE @p TABLE (Nombre sysname, Guid nvarchar(100), Descripcion nvarchar(300));
INSERT @p EXEC master.dbo.sp_enum_oledb_providers;
SELECT TOP (1) @prov = Nombre FROM @p WHERE Nombre IN (N'MSOLEDBSQL19', N'MSOLEDBSQL') ORDER BY Nombre DESC;
IF @prov IS NULL THROW 50301, N'No se encontró el proveedor Microsoft OLE DB Driver for SQL Server.', 1;

IF EXISTS (SELECT 1 FROM sys.servers WHERE name = N'LS_NEXO_SUC')
    EXEC master.dbo.sp_dropserver @server = N'LS_NEXO_SUC', @droplogins = 'droplogins';

EXEC master.dbo.sp_addlinkedserver
     @server = N'LS_NEXO_SUC', @srvproduct = N'', @provider = @prov,
     @datasrc = N'$(DestinoSUC)',
     @provstr = N'Encrypt=yes;TrustServerCertificate=yes';

EXEC master.dbo.sp_serveroption N'LS_NEXO_SUC', N'data access', N'true';
EXEC master.dbo.sp_serveroption N'LS_NEXO_SUC', N'rpc', N'false';
EXEC master.dbo.sp_serveroption N'LS_NEXO_SUC', N'rpc out', N'true';
EXEC master.dbo.sp_serveroption N'LS_NEXO_SUC', N'remote proc transaction promotion', N'false';
EXEC master.dbo.sp_serveroption N'LS_NEXO_SUC', N'connect timeout', N'10';
EXEC master.dbo.sp_serveroption N'LS_NEXO_SUC', N'query timeout', N'60';

EXEC master.dbo.sp_droplinkedsrvlogin @rmtsrvname = N'LS_NEXO_SUC', @locallogin = NULL;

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
    EXEC master.dbo.sp_addlinkedsrvlogin @rmtsrvname = N'LS_NEXO_SUC', @useself = N'False',
         @locallogin = @l, @rmtuser = N'lnk_cor_integra', @rmtpassword = N'$(ClaveLnkCorIntegra)';
    PRINT N'LS_NEXO_SUC: ' + @l + N' -> lnk_cor_integra';
    FETCH NEXT FROM c INTO @l;
END
CLOSE c; DEALLOCATE c;
IF @agente IS NULL OR SUSER_ID(@agente) IS NULL
    PRINT N'Aviso: no se encontró el login del SQL Agent; el Job no podrá usar el enlace hasta mapearlo.';

EXEC master.dbo.sp_testlinkedserver N'LS_NEXO_SUC';
PRINT N'LS_NEXO_SUC conectado con ' + @prov;

SELECT s.name, s.provider, s.data_source, s.is_data_access_enabled, s.is_rpc_out_enabled,
       SUSER_NAME(ll.local_principal_id) AS LoginLocal, ll.remote_name AS LoginRemoto
FROM sys.servers AS s JOIN sys.linked_logins AS ll ON ll.server_id = s.server_id
WHERE s.name = N'LS_NEXO_SUC';
