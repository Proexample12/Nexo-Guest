/* =====================================================================
   NexoGest · 00_inventario_instancia.sql
   Propósito : levantar el inventario real de una instancia (inciso 4)
               antes de crear objetos. SOLO LECTURA: no crea ni modifica nada.
   Ejecutar  : en SSMS, con un login DBA individual, en cada instancia del
               laboratorio (VM-NEXO-LAB01 y VM-NEXO-LAB01\CORP). Guardar la
               salida en la bitácora con fecha, responsable e instancia.
               No incluir credenciales en capturas.
   Versión   : 1.1 · 2026-12-01
   ===================================================================== */
SET NOCOUNT ON;

PRINT '--- 1. Identidad, version y edicion ---';
SELECT  SYSDATETIMEOFFSET()                        AS FechaHoraConsulta,
        ORIGINAL_LOGIN()                           AS LoginEjecutor,
        @@SERVERNAME                               AS ServidorInstancia,
        SERVERPROPERTY('MachineName')              AS Maquina,
        ISNULL(CAST(SERVERPROPERTY('InstanceName') AS sysname), 'MSSQLSERVER') AS Instancia,
        SERVERPROPERTY('ProductVersion')           AS VersionProducto,
        SERVERPROPERTY('ProductLevel')             AS Nivel,
        SERVERPROPERTY('ProductUpdateLevel')       AS CU,
        SERVERPROPERTY('Edition')                  AS Edicion,
        SERVERPROPERTY('Collation')                AS Intercalacion,
        SERVERPROPERTY('IsHadrEnabled')            AS AlwaysOn;

PRINT '--- 2. Sistema operativo y recursos ---';
SELECT  host_platform, host_distribution, host_release FROM sys.dm_os_host_info;
SELECT  cpu_count                                  AS CPU_logicas,
        physical_memory_kb / 1024                  AS MemoriaFisica_MB,
        sqlserver_start_time                       AS InicioServicio
FROM    sys.dm_os_sys_info;

PRINT '--- 3. Memoria configurada ---';
SELECT  name, value_in_use
FROM    sys.configurations
WHERE   name IN ('max server memory (MB)', 'min server memory (MB)',
                 'remote access', 'remote admin connections', 'backup compression default');

PRINT '--- 4. Rutas predeterminadas ---';
SELECT  SERVERPROPERTY('InstanceDefaultDataPath')   AS RutaDatos,
        SERVERPROPERTY('InstanceDefaultLogPath')    AS RutaLog,
        SERVERPROPERTY('InstanceDefaultBackupPath') AS RutaRespaldo;

PRINT '--- 5. Red: puerto y cifrado de esta conexion ---';
SELECT  local_net_address, local_tcp_port, net_transport, protocol_type,
        encrypt_option, auth_scheme
FROM    sys.dm_exec_connections
WHERE   session_id = @@SPID;

SELECT  ip_address, port, type_desc, state_desc
FROM    sys.dm_tcp_listener_states;

PRINT '--- 6. Servicios (motor y SQL Agent) ---';
SELECT  servicename, startup_type_desc, status_desc, service_account
FROM    sys.dm_server_services;

PRINT '--- 7. Bases, modelo de recuperacion y archivos ---';
SELECT  d.name AS Base, d.state_desc, d.recovery_model_desc, d.compatibility_level,
        d.is_trustworthy_on, d.is_db_chaining_on
FROM    sys.databases AS d
ORDER BY d.database_id;

SELECT  DB_NAME(mf.database_id) AS Base, mf.type_desc, mf.name AS ArchivoLogico,
        mf.physical_name, mf.size * 8 / 1024 AS Tamano_MB,
        CASE mf.is_percent_growth WHEN 1 THEN CONCAT(mf.growth, ' %')
             ELSE CONCAT(mf.growth * 8 / 1024, ' MB') END AS Crecimiento
FROM    sys.master_files AS mf
ORDER BY mf.database_id, mf.file_id;

PRINT '--- 8. Servidores vinculados ---';
SELECT  s.name, s.product, s.provider, s.data_source,
        s.is_data_access_enabled, s.is_rpc_out_enabled, s.is_remote_login_enabled
FROM    sys.servers AS s
WHERE   s.is_linked = 1;

PRINT '--- 9. Inicios de sesion: resumen sin secretos ---';
SELECT  type_desc, is_disabled, COUNT(*) AS Cantidad
FROM    sys.server_principals
WHERE   type IN ('S', 'U', 'G')
GROUP BY type_desc, is_disabled;

SELECT  name, is_disabled AS sa_deshabilitado
FROM    sys.server_principals
WHERE   principal_id = 1;   -- cuenta sa (aunque se haya renombrado)

SELECT  p.name AS MiembroSysadmin
FROM    sys.server_role_members AS rm
JOIN    sys.server_principals   AS r ON r.principal_id = rm.role_principal_id
JOIN    sys.server_principals   AS p ON p.principal_id = rm.member_principal_id
WHERE   r.name = 'sysadmin';

PRINT '--- 10. Auditorias configuradas ---';
SELECT  name, type_desc, is_state_enabled FROM sys.server_audits;
