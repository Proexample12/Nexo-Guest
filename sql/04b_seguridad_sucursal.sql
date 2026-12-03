/* =====================================================================
   NexoGest · 04b_seguridad_sucursal.sql
   Roles, usuarios simulados y permisos de UNA base de sucursal (inciso 7).
   Se ejecuta cuatro veces, después de 04a.

   Modelo de acceso:
   - Cada empleado es un usuario de base de datos SIN login (WITHOUT LOGIN):
     no puede conectarse por SSMS. El backend se conecta con svc_app_<sede>
     y ejecuta cada operación con EXECUTE AS USER = '<empleado>' y REVERT,
     así SQL Server aplica los permisos del rol del empleado y la auditoría
     registra al empleado (USER_NAME) y la cuenta de conexión (ORIGINAL_LOGIN).
   - Los roles solo reciben EXECUTE sobre procedimientos y SELECT sobre vistas;
     ninguno escribe directamente en tablas.
   - Ningún usuario de esta sede existe en la base de otra sede.

   Modo      : SQLCMD · Variables:
               BaseDatos  = Nexo_Central | Nexo_Norte | Nexo_Sur | Nexo_Este
               SedeNombre = central | norte | sur | este
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [$(BaseDatos)];
GO
SET NOCOUNT ON;

/* ---------- Roles ---------- */
DECLARE @r sysname;
DECLARE rc CURSOR LOCAL FAST_FORWARD FOR SELECT v FROM (VALUES
    (N'rol_vendedor'), (N'rol_cajero'), (N'rol_inventario'), (N'rol_gerente_sucursal'),
    (N'rol_cxc'), (N'rol_auditor'), (N'rol_integracion')) AS t(v);
OPEN rc; FETCH NEXT FROM rc INTO @r;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF DATABASE_PRINCIPAL_ID(@r) IS NULL EXEC (N'CREATE ROLE ' + @r);
    FETCH NEXT FROM rc INTO @r;
END
CLOSE rc; DEALLOCATE rc;
GO

/* ---------- Permisos por rol ---------- */
-- Vendedor: registra ventas; consulta precios, clientes y existencias
GRANT EXECUTE ON ops.usp_RegistrarVenta   TO rol_vendedor;
GRANT SELECT  ON cat.vPrecioVigente       TO rol_vendedor;
GRANT SELECT  ON cat.ClienteReplica       TO rol_vendedor;
GRANT SELECT  ON ops.vExistencia          TO rol_vendedor;
GRANT EXECUTE ON ops.usp_RegistrarCliente TO rol_vendedor;      -- cliente nuevo en el mostrador
DENY  INSERT, UPDATE, DELETE ON cat.PrecioReplica TO rol_vendedor;     -- no modifica precios corporativos

-- Cajero: registra cobros y abonos
GRANT EXECUTE ON ops.usp_RegistrarAbono   TO rol_cajero;
GRANT SELECT  ON ops.vSaldosCliente       TO rol_cajero;
GRANT SELECT  ON ops.Venta                TO rol_cajero;

-- Inventario: recepciones, inspección de devoluciones y consulta de existencias
GRANT EXECUTE ON ops.usp_ConfirmarRecepcion     TO rol_inventario;
GRANT EXECUTE ON ops.usp_InspeccionarDevolucion TO rol_inventario;
GRANT SELECT  ON ops.vExistencia                TO rol_inventario;
GRANT SELECT  ON ops.vTrasladosEnTransito       TO rol_inventario;
GRANT SELECT  ON ops.Movimiento                 TO rol_inventario;

-- Gerente de sucursal: supervisa su sede y autoriza devoluciones
GRANT SELECT  ON SCHEMA::ops TO rol_gerente_sucursal;
GRANT SELECT  ON SCHEMA::cat TO rol_gerente_sucursal;
GRANT EXECUTE ON ops.usp_RegistrarDevolucion TO rol_gerente_sucursal;
GRANT EXECUTE ON ops.usp_RegistrarCliente    TO rol_gerente_sucursal;

-- Cuentas por cobrar: saldos y pagos (sin registrar ni anular abonos)
GRANT SELECT ON ops.vSaldosCliente TO rol_cxc;
GRANT SELECT ON ops.CuentaCobrar   TO rol_cxc;
GRANT SELECT ON ops.Abono          TO rol_cxc;

-- Auditor: consulta todo, no modifica nada
GRANT SELECT ON SCHEMA::ops   TO rol_auditor;
GRANT SELECT ON SCHEMA::cat   TO rol_auditor;
GRANT SELECT ON SCHEMA::integ TO rol_auditor;
GRANT SELECT ON SCHEMA::aud   TO rol_auditor;
GRANT VIEW DEFINITION         TO rol_auditor;
DENY  INSERT, UPDATE, DELETE, EXECUTE ON SCHEMA::ops TO rol_auditor;
DENY  INSERT, UPDATE, DELETE          ON SCHEMA::aud TO rol_auditor;

-- Integración (cuenta remota de LS_NEXO_SUC): solo pendientes, existencias y confirmación
GRANT SELECT  ON integ.vEventosPendientes   TO rol_integracion;
GRANT SELECT  ON integ.vExistencia          TO rol_integracion;
GRANT EXECUTE ON integ.usp_ConfirmarEventos TO rol_integracion;
GO

/* ---------- Credencial para el inicio de sesión de la app ----------
   La cuenta de servicio no lee seg.UsuarioAppReplica directamente: solo puede
   pedir un usuario concreto (hash bcrypt, rol y sede) para validarlo en el backend.
   Permite iniciar sesión aunque corporativo no esté disponible. */
CREATE OR ALTER PROCEDURE seg.usp_ObtenerCredencial
    @Usuario sysname
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Usuario, NombreCompleto, HashClave, Rol, SedeId
    FROM seg.UsuarioAppReplica
    WHERE Usuario = @Usuario AND Activo = 1;
END
GO

/* ---------- Usuarios simulados (sin login) ---------- */
DECLARE @s sysname = N'$(SedeNombre)';
DECLARE @Usuarios TABLE (Usuario sysname, Rol sysname);
INSERT @Usuarios VALUES
    (N'vend.' + @s + N'01', N'rol_vendedor'),
    (N'caja.' + @s + N'01', N'rol_cajero'),
    (N'inv.'  + @s,         N'rol_inventario'),
    (N'gs.'   + @s,         N'rol_gerente_sucursal'),
    (N'cxc.'  + @s,         N'rol_cxc'),
    (N'aud.general',        N'rol_auditor');

DECLARE @u sysname, @rol sysname, @svc sysname = N'svc_app_' + @s;
DECLARE uc CURSOR LOCAL FAST_FORWARD FOR SELECT Usuario, Rol FROM @Usuarios;
OPEN uc; FETCH NEXT FROM uc INTO @u, @rol;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF DATABASE_PRINCIPAL_ID(@u) IS NULL EXEC (N'CREATE USER ' + N'[' + @u + N'] WITHOUT LOGIN;');
    IF IS_ROLEMEMBER(@rol, @u) = 0 EXEC (N'ALTER ROLE ' + @rol + N' ADD MEMBER [' + @u + N'];');
    FETCH NEXT FROM uc INTO @u, @rol;
END
CLOSE uc; DEALLOCATE uc;

/* ---------- Cuenta de servicio del backend ---------- */
IF SUSER_ID(@svc) IS NOT NULL
BEGIN
    IF DATABASE_PRINCIPAL_ID(@svc) IS NULL EXEC (N'CREATE USER [' + @svc + N'] FOR LOGIN [' + @svc + N'];');
    EXEC (N'GRANT EXECUTE ON seg.usp_ObtenerCredencial TO [' + @svc + N'];');
    -- Solo puede actuar como los empleados de esta sede; no tiene permisos propios sobre datos
    DECLARE ic CURSOR LOCAL FAST_FORWARD FOR SELECT Usuario FROM @Usuarios;
    OPEN ic; FETCH NEXT FROM ic INTO @u;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        EXEC (N'GRANT IMPERSONATE ON USER::[' + @u + N'] TO [' + @svc + N'];');
        FETCH NEXT FROM ic INTO @u;
    END
    CLOSE ic; DEALLOCATE ic;
END
ELSE PRINT N'Aviso: no existe el login ' + @svc + N' en esta instancia (ejecutar 04a primero).';

/* ---------- Cuentas remotas de integración ---------- */
IF SUSER_ID(N'lnk_cor_integra') IS NOT NULL
BEGIN
    IF DATABASE_PRINCIPAL_ID(N'lnk_cor_integra') IS NULL CREATE USER [lnk_cor_integra] FOR LOGIN [lnk_cor_integra];
    IF IS_ROLEMEMBER(N'rol_integracion', N'lnk_cor_integra') = 0 ALTER ROLE rol_integracion ADD MEMBER [lnk_cor_integra];
END
IF SUSER_ID(N'lnk_lectura_tecnica') IS NOT NULL
BEGIN
    IF DATABASE_PRINCIPAL_ID(N'lnk_lectura_tecnica') IS NULL CREATE USER [lnk_lectura_tecnica] FOR LOGIN [lnk_lectura_tecnica];
    GRANT SELECT ON integ.vExistencia TO [lnk_lectura_tecnica];
END
GO

-- Verificación: usuarios, roles y si tienen login
SELECT dp.name AS Usuario, dp.type_desc, r.name AS Rol,
       CASE WHEN dp.authentication_type_desc = 'NONE' THEN 'sin login' ELSE 'con login' END AS Acceso
FROM sys.database_principals AS dp
LEFT JOIN sys.database_role_members AS rm ON rm.member_principal_id = dp.principal_id
LEFT JOIN sys.database_principals AS r ON r.principal_id = rm.role_principal_id
WHERE dp.type IN ('S', 'U') AND dp.principal_id > 4
ORDER BY r.name, dp.name;
