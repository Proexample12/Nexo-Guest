/* =====================================================================
   NexoGest · pruebas/P02_matriz_permisos_local.sql
   Prueba la matriz de usuarios, roles y permisos del inciso 7 (tabla 7.3):
   para cada perfil, una acción permitida y una denegada.
   Requiere: 04a–04c aplicados y los datos de P01 (escobas en Norte).
   ⚠ SOLO PARA LA INSTANCIA LOCAL DE DESARROLLO. Registra una venta, un abono,
   un traslado y un precio de prueba.
   Errores esperados: 229 = permiso denegado sobre objeto · 230 = columna
   denegada · 916 = sin acceso a la base · 15247 = sin permiso para la acción.
   Versión: 1.0 · 2026-12-01
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF @@SERVERNAME NOT LIKE N'%\BD' BEGIN RAISERROR(N'Esta prueba es solo para la instancia local de desarrollo.', 16, 1); RETURN; END
IF OBJECT_ID('tempdb..#R') IS NOT NULL DROP TABLE #R;
CREATE TABLE #R (Paso int IDENTITY, Usuario sysname, Accion nvarchar(120), Esperado nvarchar(30), Obtenido nvarchar(200));
GO

/* ===================== Nexo_Norte ===================== */
USE [Nexo_Norte];
DECLARE @r nvarchar(200), @P01 int = (SELECT ProductoId FROM cat.ProductoReplica WHERE Codigo = 'P01'),
        @Cli uniqueidentifier = (SELECT ClienteId FROM cat.ClienteReplica WHERE Nombre = N'Consumidor final'),
        @Cred uniqueidentifier = (SELECT TOP (1) VentaId FROM ops.vSaldosCliente WHERE Saldo > 0),
        @J nvarchar(max), @V uniqueidentifier, @N varchar(12);
SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Cantidad":1}]');

-- Vendedor
EXECUTE AS USER = 'vend.norte01';
BEGIN TRY EXEC ops.usp_RegistrarVenta @ClienteId = @Cli, @Tipo = 'Contado', @Lineas = @J, @VentaId = @V OUTPUT, @NumeroComprobante = @N OUTPUT; SET @r = N'Permitido'; END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SET @r = CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
REVERT; INSERT #R VALUES (N'vend.norte01', N'Registrar venta de 1 escoba', N'Permitido', @r);

EXECUTE AS USER = 'vend.norte01';
BEGIN TRY UPDATE cat.PrecioReplica SET Importe = Importe WHERE 1 = 0; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'vend.norte01', N'Modificar lista de precios', N'Error 229', @r);

INSERT #R SELECT N'(trazabilidad)', N'Cajero guardado en la venta', N'vend.norte01', Cajero FROM ops.Venta WHERE VentaId = @V;
INSERT #R SELECT TOP (1) N'(trazabilidad)', N'Cuenta de conexión en la auditoría', N'(login del DBA)', CuentaConexion
          FROM aud.Operacion WHERE OperacionId = @V;

-- Cajero
EXECUTE AS USER = 'caja.norte01';
BEGIN TRY EXEC ops.usp_RegistrarAbono @VentaId = @Cred, @Importe = 100; SET @r = N'Permitido'; END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SET @r = CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
REVERT; INSERT #R VALUES (N'caja.norte01', N'Registrar abono de C$100', N'Permitido', @r);

EXECUTE AS USER = 'caja.norte01';
BEGIN TRY EXEC (N'CREATE USER prueba_intrusa WITHOUT LOGIN'); SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'caja.norte01', N'Crear un usuario', N'Error 15247', @r);
IF DATABASE_PRINCIPAL_ID(N'prueba_intrusa') IS NOT NULL DROP USER prueba_intrusa;

-- Inventario
EXECUTE AS USER = 'inv.norte';
BEGIN TRY SELECT @r = CAST(COUNT(*) AS nvarchar(10)) FROM ops.vExistencia; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'inv.norte', N'Consultar existencias', N'Permitido', @r);

EXECUTE AS USER = 'inv.norte';
BEGIN TRY EXEC ops.usp_RegistrarVenta @ClienteId = @Cli, @Tipo = 'Contado', @Lineas = @J; SET @r = N'Permitido'; END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'inv.norte', N'Registrar una venta', N'Error 229', @r);

-- Cuentas por cobrar
EXECUTE AS USER = 'cxc.norte';
BEGIN TRY SELECT @r = CAST(SUM(Saldo) AS nvarchar(20)) FROM ops.vSaldosCliente; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'cxc.norte', N'Consultar saldos de clientes', N'Permitido', @r);

EXECUTE AS USER = 'cxc.norte';
BEGIN TRY INSERT ops.Abono (VentaId, Importe) VALUES (@Cred, 1); SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'cxc.norte', N'Insertar abono directo en la tabla', N'Error 229', @r);

-- Auditor
EXECUTE AS USER = 'aud.general';
BEGIN TRY SELECT @r = CAST(COUNT(*) AS nvarchar(10)) FROM aud.Operacion; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'aud.general', N'Consultar la bitácora', N'Permitido', @r);

EXECUTE AS USER = 'aud.general';
BEGIN TRY DELETE aud.Operacion WHERE 1 = 0; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'aud.general', N'Borrar registros de auditoría', N'Error 229', @r);

-- Cuenta de servicio del backend de Norte
EXECUTE AS LOGIN = 'svc_app_norte';
BEGIN TRY EXECUTE AS USER = 'vend.norte01'; REVERT; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'svc_app_norte', N'Actuar como vend.norte01', N'Permitido', @r);

EXECUTE AS LOGIN = 'svc_app_norte';
BEGIN TRY EXECUTE AS USER = 'dbo'; REVERT; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'svc_app_norte', N'Actuar como dbo', N'Error 15517', @r);

EXECUTE AS LOGIN = 'svc_app_norte';
BEGIN TRY SELECT TOP (1) @r = name FROM Nexo_Sur.sys.objects; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'svc_app_norte', N'Entrar a Nexo_Sur', N'Error 916', @r);

-- Cuenta de integración (destino de LS_NEXO_SUC)
EXECUTE AS LOGIN = 'lnk_cor_integra';
BEGIN TRY SELECT @r = CAST(COUNT(*) AS nvarchar(10)) FROM integ.vEventosPendientes; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'lnk_cor_integra', N'Leer avisos pendientes', N'Permitido', @r);

EXECUTE AS LOGIN = 'lnk_cor_integra';
BEGIN TRY SELECT @r = CAST(COUNT(*) AS nvarchar(10)) FROM ops.Venta; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'lnk_cor_integra', N'Leer la tabla de ventas', N'Error 229', @r);
GO

/* ===================== Nexo_Corporativa ===================== */
USE [Nexo_Corporativa];
DECLARE @r nvarchar(200), @n int, @P01 int = (SELECT ProductoId FROM cat.Producto WHERE Codigo = 'P01'), @J nvarchar(max);

EXECUTE AS USER = 'gg.direccion';
BEGIN TRY SELECT @n = COUNT(*) FROM rpt.vVentasPorSede; SET @r = CAST(@n AS nvarchar(10)); END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'gg.direccion', N'Reporte de ventas de todas las sedes', N'> 0 filas', @r);

EXECUTE AS USER = 'gg.direccion';
BEGIN TRY SELECT @n = COUNT(*) FROM cons.VentaConsolidada; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'gg.direccion', N'Leer la tabla consolidada sin pasar por reportes', N'Error 229', @r);

EXECUTE AS USER = 'gg.direccion';
BEGIN TRY UPDATE cat.Precio SET Importe = Importe WHERE 1 = 0; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'gg.direccion', N'Modificar precios', N'Error 229', @r);

EXECUTE AS USER = 'gs.norte';
BEGIN TRY SELECT @n = COUNT(*) FROM rpt.vVentasPorSede; SET @r = CAST(@n AS nvarchar(10)); END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'gs.norte', N'Reporte de ventas: ve su sede', N'> 0 filas', @r);

EXECUTE AS USER = 'gs.sur';
BEGIN TRY SELECT @n = COUNT(*) FROM rpt.vVentasPorSede; SET @r = CAST(@n AS nvarchar(10)); END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'gs.sur', N'Reporte de ventas: no ve las de Norte (RLS)', N'0', @r);

EXECUTE AS USER = 'com.admin';
BEGIN TRY EXEC cat.usp_GuardarPrecio @ProductoId = @P01, @Lista = 'Minorista', @Importe = 260; SET @r = N'Permitido'; END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SET @r = CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
REVERT; INSERT #R VALUES (N'com.admin', N'Publicar un precio nuevo con vigencia', N'Permitido', @r);

EXECUTE AS USER = 'com.admin';
BEGIN TRY UPDATE cons.VentaConsolidada SET Total = Total WHERE 1 = 0; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'com.admin', N'Modificar una venta consolidada', N'Error 229', @r);

SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Cantidad":2}]');
EXECUTE AS USER = 'alm.central';
BEGIN TRY EXEC alm.usp_CrearTraslado @DestinoId = 3, @Lineas = @J; SET @r = N'Permitido'; END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SET @r = CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
REVERT; INSERT #R VALUES (N'alm.central', N'Crear traslado a Sur', N'Permitido', @r);

EXECUTE AS USER = 'alm.central';
BEGIN TRY EXEC cat.usp_GuardarPrecio @ProductoId = @P01, @Lista = 'Minorista', @Importe = 1; SET @r = N'Permitido'; END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'alm.central', N'Cambiar precios', N'Error 229', @r);

EXECUTE AS USER = 'aud.general';
BEGIN TRY SELECT TOP (1) @r = Usuario FROM seg.UsuarioApp; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'aud.general', N'Ver usuarios de la app (sin hash)', N'Permitido', @r);

EXECUTE AS USER = 'aud.general';
BEGIN TRY SELECT TOP (1) @r = HashClave FROM seg.UsuarioApp; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'aud.general', N'Ver hashes de contraseñas', N'Error 230', @r);

EXECUTE AS LOGIN = 'svc_app_corp';
BEGIN TRY SELECT TOP (1) @r = name FROM Nexo_Norte.sys.objects; SET @r = N'Permitido'; END TRY
BEGIN CATCH SET @r = CONCAT(N'Error ', ERROR_NUMBER()); END CATCH;
REVERT; INSERT #R VALUES (N'svc_app_corp', N'Entrar a Nexo_Norte', N'Error 916', @r);
GO

/* ===================== Resultado ===================== */
SELECT Paso, Usuario, Accion, Esperado, LEFT(Obtenido, 80) AS Obtenido,
       CASE WHEN Obtenido = Esperado
              OR (Esperado = N'> 0 filas' AND TRY_CAST(Obtenido AS int) > 0)
              OR (Esperado = N'(login del DBA)' AND Obtenido NOT LIKE N'svc%' AND Obtenido NOT LIKE N'%.%')
            THEN 'OK' ELSE 'REVISAR' END AS Resultado
FROM #R ORDER BY Paso;
