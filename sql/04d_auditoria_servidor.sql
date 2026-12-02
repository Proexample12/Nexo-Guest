/* =====================================================================
   NexoGest · 04d_auditoria_servidor.sql
   SQL Server Audit (inciso 7): accesos y cambios de privilegios a nivel de
   servidor, y operaciones críticas en cada base Nexo_* de esta instancia.
   Complementa aud.Operacion, que registra al empleado de la aplicación.

   Modo      : SQLCMD · Variable RutaAuditoria (carpeta existente donde la
               cuenta del servicio SQL puede escribir):
               Azure SUC : F:\Auditoria\       Azure CORP: F:\CORP\Auditoria\
   Consulta  : SELECT event_time, action_id, server_principal_name,
                      database_name, object_name, statement
               FROM sys.fn_get_audit_file(N'<RutaAuditoria>*.sqlaudit', DEFAULT, DEFAULT)
               ORDER BY event_time DESC;
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [master];
SET NOCOUNT ON;

IF NOT EXISTS (SELECT 1 FROM sys.server_audits WHERE name = N'NexoGest_Auditoria')
BEGIN
    CREATE SERVER AUDIT [NexoGest_Auditoria]
        TO FILE (FILEPATH = N'$(RutaAuditoria)', MAXSIZE = 50 MB, MAX_ROLLOVER_FILES = 10)
        WITH (ON_FAILURE = CONTINUE);
    ALTER SERVER AUDIT [NexoGest_Auditoria] WITH (STATE = ON);
END

IF NOT EXISTS (SELECT 1 FROM sys.server_audit_specifications WHERE name = N'NexoGest_Servidor')
BEGIN
    CREATE SERVER AUDIT SPECIFICATION [NexoGest_Servidor]
    FOR SERVER AUDIT [NexoGest_Auditoria]
        ADD (SUCCESSFUL_LOGIN_GROUP),              -- quién entra y cuándo
        ADD (FAILED_LOGIN_GROUP),                  -- intentos fallidos
        ADD (SERVER_ROLE_MEMBER_CHANGE_GROUP),     -- alguien entra o sale de sysadmin, etc.
        ADD (SERVER_PRINCIPAL_CHANGE_GROUP),       -- altas y bajas de logins
        ADD (LOGIN_CHANGE_PASSWORD_GROUP),
        ADD (AUDIT_CHANGE_GROUP)                   -- cambios a la propia auditoría
    WITH (STATE = ON);
END

-- Especificación por base: cambios de permisos y operaciones críticas
DECLARE @db sysname, @sql nvarchar(max), @esp nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT name FROM sys.databases WHERE name IN (N'Nexo_Central', N'Nexo_Norte', N'Nexo_Sur', N'Nexo_Este', N'Nexo_Corporativa');
OPEN c; FETCH NEXT FROM c INTO @db;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @esp = CASE WHEN @db = N'Nexo_Corporativa'
        THEN N'ADD (INSERT, UPDATE, DELETE ON OBJECT::cat.Precio BY public),
               ADD (UPDATE, DELETE ON SCHEMA::cons BY public),'
        ELSE N'ADD (UPDATE, DELETE ON SCHEMA::ops BY public),
               ADD (UPDATE ON OBJECT::cat.PrecioReplica BY public),' END;
    SET @sql = N'IF NOT EXISTS (SELECT 1 FROM sys.database_audit_specifications WHERE name = N''NexoGest_BD'')
CREATE DATABASE AUDIT SPECIFICATION [NexoGest_BD] FOR SERVER AUDIT [NexoGest_Auditoria]
    ADD (DATABASE_ROLE_MEMBER_CHANGE_GROUP),
    ADD (DATABASE_PERMISSION_CHANGE_GROUP),
    ADD (DATABASE_PRINCIPAL_CHANGE_GROUP),
    ADD (SCHEMA_OBJECT_PERMISSION_CHANGE_GROUP),
    ' + @esp + N'
    ADD (DELETE ON SCHEMA::aud BY public)
WITH (STATE = ON);';
    SET @sql = N'USE ' + QUOTENAME(@db) + N'; ' + @sql;
    EXEC (@sql);
    PRINT N'Auditoría de base activa en ' + @db;
    FETCH NEXT FROM c INTO @db;
END
CLOSE c; DEALLOCATE c;

SELECT a.name AS Auditoria, a.is_state_enabled, f.log_file_path FROM sys.server_audits a
JOIN sys.server_file_audits f ON f.audit_id = a.audit_id;
