/* =====================================================================
   NexoGest · 04c_seguridad_corporativo.sql
   Roles, usuarios simulados, permisos y Row-Level Security de
   Nexo_Corporativa (inciso 7). Se ejecuta después de 04a.

   RLS: un gerente de sucursal ve en los datos consolidados solo las ventas,
   detalles y abonos de su sede (seg.UsuarioSede). El gerente general, el
   auditor y los procesos de integración ven todo. El saldo de inventario de
   otras sedes sí es visible: el negocio lo necesita para atender clientes.
   Versión: 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [Nexo_Corporativa];
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;

/* ---------- Roles ---------- */
DECLARE @r sysname;
DECLARE rc CURSOR LOCAL FAST_FORWARD FOR SELECT v FROM (VALUES
    (N'rol_almacen'), (N'rol_admin_comercial'), (N'rol_gerente_general'), (N'rol_gerente_sucursal'),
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
-- Almacén: entradas, traslados y despachos (no confirma recepciones: eso ocurre en la sucursal)
GRANT EXECUTE ON alm.usp_RegistrarEntrada  TO rol_almacen;
GRANT EXECUTE ON alm.usp_CrearTraslado     TO rol_almacen;
GRANT EXECUTE ON alm.usp_Despachar         TO rol_almacen;
GRANT SELECT  ON integ.vExistenciaAlmacen  TO rol_almacen;
GRANT SELECT  ON rpt.vTraslados            TO rol_almacen;
GRANT SELECT  ON cat.Producto              TO rol_almacen;
GRANT SELECT  ON cat.Proveedor             TO rol_almacen;
GRANT SELECT  ON cat.Sede                  TO rol_almacen;

-- Administración comercial: catálogos y listas de precios (no toca ventas)
GRANT EXECUTE ON cat.usp_GuardarProducto   TO rol_admin_comercial;
GRANT EXECUTE ON cat.usp_GuardarPrecio     TO rol_admin_comercial;
GRANT EXECUTE ON cat.usp_GuardarCliente    TO rol_admin_comercial;
GRANT SELECT  ON SCHEMA::cat               TO rol_admin_comercial;
DENY  INSERT, UPDATE, DELETE ON SCHEMA::cons TO rol_admin_comercial;

-- Gerente general: reportes consolidados de las cuatro sedes
GRANT SELECT ON SCHEMA::rpt TO rol_gerente_general;

-- Gerente de sucursal: los mismos reportes, filtrados por RLS a su sede
GRANT SELECT ON SCHEMA::rpt TO rol_gerente_sucursal;

-- Cuentas por cobrar (vista consolidada, solo lectura)
GRANT SELECT ON cons.AbonoConsolidado TO rol_cxc;
GRANT SELECT ON rpt.vVentasPorSede    TO rol_cxc;

-- Auditor: lectura completa, sin hashes de contraseñas y sin modificar nada
GRANT SELECT ON SCHEMA::cat   TO rol_auditor;
GRANT SELECT ON SCHEMA::alm   TO rol_auditor;
GRANT SELECT ON SCHEMA::cons  TO rol_auditor;
GRANT SELECT ON SCHEMA::integ TO rol_auditor;
GRANT SELECT ON SCHEMA::aud   TO rol_auditor;
GRANT SELECT ON SCHEMA::rpt   TO rol_auditor;
GRANT SELECT ON seg.BitacoraPrivilegios TO rol_auditor;
GRANT SELECT ON seg.UsuarioApp (Usuario, NombreCompleto, Rol, SedeId, Activo, ModificadoUTC) TO rol_auditor;
DENY  SELECT ON seg.UsuarioApp (HashClave) TO rol_auditor;
GRANT VIEW DEFINITION TO rol_auditor;
DENY  INSERT, UPDATE, DELETE, EXECUTE ON SCHEMA::cat  TO rol_auditor;
DENY  INSERT, UPDATE, DELETE, EXECUTE ON SCHEMA::alm  TO rol_auditor;
DENY  INSERT, UPDATE, DELETE          ON SCHEMA::cons TO rol_auditor;
DENY  INSERT, UPDATE, DELETE          ON SCHEMA::aud  TO rol_auditor;

-- Integración (cuenta remota de LS_NEXO_COR): lo que las sucursales necesitan leer
GRANT SELECT ON integ.vCatalogoProducto    TO rol_integracion;
GRANT SELECT ON integ.vCatalogoPrecio      TO rol_integracion;
GRANT SELECT ON integ.vCatalogoCliente     TO rol_integracion;
GRANT SELECT ON integ.vUsuarioApp          TO rol_integracion;
GRANT SELECT ON integ.vDespachosPendientes TO rol_integracion;
GRANT SELECT ON integ.vExistenciaAlmacen   TO rol_integracion;
GRANT SELECT ON integ.vSaldoPorSede        TO rol_integracion;
GO

/* ---------- Credencial para el inicio de sesión de la app ---------- */
CREATE OR ALTER PROCEDURE seg.usp_ObtenerCredencial
    @Usuario sysname
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Usuario, NombreCompleto, HashClave, Rol, SedeId
    FROM seg.UsuarioApp
    WHERE Usuario = @Usuario AND Activo = 1;
END
GO

/* ---------- Usuarios simulados (sin login) ---------- */
DECLARE @Usuarios TABLE (Usuario sysname, Rol sysname, SedeId tinyint NULL);
INSERT @Usuarios VALUES
    (N'gg.direccion', N'rol_gerente_general',  NULL),
    (N'com.admin',    N'rol_admin_comercial',  NULL),
    (N'alm.central',  N'rol_almacen',          NULL),
    (N'cxc.general',  N'rol_cxc',              NULL),
    (N'aud.general',  N'rol_auditor',          NULL),
    (N'gs.central',   N'rol_gerente_sucursal', 1),
    (N'gs.norte',     N'rol_gerente_sucursal', 2),
    (N'gs.sur',       N'rol_gerente_sucursal', 3),
    (N'gs.este',      N'rol_gerente_sucursal', 4);

DECLARE @u sysname, @rol sysname, @sede tinyint;
DECLARE uc CURSOR LOCAL FAST_FORWARD FOR SELECT Usuario, Rol, SedeId FROM @Usuarios;
OPEN uc; FETCH NEXT FROM uc INTO @u, @rol, @sede;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF DATABASE_PRINCIPAL_ID(@u) IS NULL EXEC (N'CREATE USER [' + @u + N'] WITHOUT LOGIN;');
    IF IS_ROLEMEMBER(@rol, @u) = 0 EXEC (N'ALTER ROLE ' + @rol + N' ADD MEMBER [' + @u + N'];');
    IF @sede IS NOT NULL AND NOT EXISTS (SELECT 1 FROM seg.UsuarioSede WHERE UsuarioBD = @u AND SedeId = @sede)
        INSERT seg.UsuarioSede (UsuarioBD, SedeId) VALUES (@u, @sede);
    IF SUSER_ID(N'svc_app_corp') IS NOT NULL
    BEGIN
        IF DATABASE_PRINCIPAL_ID(N'svc_app_corp') IS NULL CREATE USER [svc_app_corp] FOR LOGIN [svc_app_corp];
        GRANT EXECUTE ON seg.usp_ObtenerCredencial TO [svc_app_corp];
        EXEC (N'GRANT IMPERSONATE ON USER::[' + @u + N'] TO [svc_app_corp];');
    END
    FETCH NEXT FROM uc INTO @u, @rol, @sede;
END
CLOSE uc; DEALLOCATE uc;

IF SUSER_ID(N'lnk_suc_lee_corp') IS NOT NULL
BEGIN
    IF DATABASE_PRINCIPAL_ID(N'lnk_suc_lee_corp') IS NULL CREATE USER [lnk_suc_lee_corp] FOR LOGIN [lnk_suc_lee_corp];
    IF IS_ROLEMEMBER(N'rol_integracion', N'lnk_suc_lee_corp') = 0 ALTER ROLE rol_integracion ADD MEMBER [lnk_suc_lee_corp];
END
GO

/* ---------- Row-Level Security ---------- */
IF EXISTS (SELECT 1 FROM sys.security_policies WHERE name = N'pol_FiltroSede')
    DROP SECURITY POLICY seg.pol_FiltroSede;
GO
CREATE OR ALTER FUNCTION seg.fn_FiltroSede (@SedeId tinyint)
RETURNS TABLE
WITH SCHEMABINDING
AS
RETURN
    SELECT 1 AS Permitido
    WHERE IS_MEMBER(N'rol_gerente_sucursal') = 0                 -- los demás perfiles no se filtran
       OR EXISTS (SELECT 1 FROM seg.UsuarioSede AS us
                  WHERE us.UsuarioBD = USER_NAME() AND us.SedeId = @SedeId);
GO
CREATE OR ALTER FUNCTION seg.fn_FiltroSedeVenta (@VentaId uniqueidentifier)
RETURNS TABLE
WITH SCHEMABINDING
AS
RETURN
    SELECT 1 AS Permitido
    WHERE IS_MEMBER(N'rol_gerente_sucursal') = 0
       OR EXISTS (SELECT 1 FROM cons.VentaConsolidada AS v
                  JOIN seg.UsuarioSede AS us ON us.SedeId = v.SedeId
                  WHERE v.VentaId = @VentaId AND us.UsuarioBD = USER_NAME());
GO
CREATE SECURITY POLICY seg.pol_FiltroSede
    ADD FILTER PREDICATE seg.fn_FiltroSede(SedeId)        ON cons.VentaConsolidada,
    ADD FILTER PREDICATE seg.fn_FiltroSede(SedeId)        ON cons.AbonoConsolidado,
    ADD FILTER PREDICATE seg.fn_FiltroSede(SedeId)        ON cons.DevolucionConsolidada,
    ADD FILTER PREDICATE seg.fn_FiltroSedeVenta(VentaId)  ON cons.DetalleConsolidado
    WITH (STATE = ON);
GO

-- Verificación
SELECT dp.name AS Usuario, r.name AS Rol, us.SedeId,
       CASE WHEN dp.authentication_type_desc = 'NONE' THEN 'sin login' ELSE 'con login' END AS Acceso
FROM sys.database_principals AS dp
LEFT JOIN sys.database_role_members AS rm ON rm.member_principal_id = dp.principal_id
LEFT JOIN sys.database_principals AS r ON r.principal_id = rm.role_principal_id
LEFT JOIN seg.UsuarioSede AS us ON us.UsuarioBD = dp.name
WHERE dp.type IN ('S', 'U') AND dp.principal_id > 4
ORDER BY r.name, dp.name;
SELECT name AS Politica, is_enabled FROM sys.security_policies;
