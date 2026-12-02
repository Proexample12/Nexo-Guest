/* =====================================================================
   NexoGest · pruebas/P03_integracion_y_reintento_local.sql
   Flujo completo usando los servidores vinculados (05a–05d), sin atajos:
     D1 catálogo -> despacho -> D2 tránsito -> recepción -> venta
     -> C1 consolidación -> C2 saldo -> consulta técnica Q1
   Prueba 4 del enunciado: se interrumpe SOLO la integración (login de
   integración deshabilitado), la sucursal sigue vendiendo, se restablece
   y la venta llega una sola vez. Además se simula una confirmación perdida.

   ⚠ SOLO PARA LA INSTANCIA LOCAL DE DESARROLLO (enlaces en bucle).
   ⚠ BORRA los datos de Nexo_Norte y Nexo_Corporativa al empezar.
   Versión: 1.0 · 2026-12-01
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF @@SERVERNAME NOT LIKE N'%\BD' BEGIN RAISERROR(N'Esta prueba es solo para la instancia local de desarrollo.', 16, 1); RETURN; END
IF OBJECT_ID('tempdb..#R') IS NOT NULL DROP TABLE #R;
CREATE TABLE #R (Paso int IDENTITY, Comprobacion nvarchar(120), Esperado nvarchar(40), Obtenido nvarchar(300));

/* ---------- 0. Bases vacías ---------- */
DELETE Nexo_Norte.aud.Operacion; DELETE Nexo_Norte.integ.EventoPendiente; DELETE Nexo_Norte.integ.CatalogoAplicado;
DELETE Nexo_Norte.ops.Movimiento; DELETE Nexo_Norte.ops.Devolucion; DELETE Nexo_Norte.ops.Abono; DELETE Nexo_Norte.ops.CuentaCobrar;
DELETE Nexo_Norte.ops.LineaVenta; DELETE Nexo_Norte.ops.Venta; DELETE Nexo_Norte.ops.LineaPedido; DELETE Nexo_Norte.ops.Pedido;
DELETE Nexo_Norte.ops.LineaTrasladoLocal; DELETE Nexo_Norte.ops.TrasladoLocal; DELETE Nexo_Norte.ops.Existencia;
DELETE Nexo_Norte.cat.PrecioReplica; DELETE Nexo_Norte.cat.ProductoReplica; DELETE Nexo_Norte.cat.ClienteReplica;
DELETE Nexo_Norte.seg.UsuarioAppReplica;
DELETE Nexo_Corporativa.aud.Operacion; DELETE Nexo_Corporativa.integ.EventoAplicado; DELETE Nexo_Corporativa.integ.EventoRecibido;
DELETE Nexo_Corporativa.integ.BitacoraIntegracion; DELETE Nexo_Corporativa.cons.SaldoPorSede;
DELETE Nexo_Corporativa.cons.AbonoConsolidado; DELETE Nexo_Corporativa.cons.DevolucionConsolidada;
DELETE Nexo_Corporativa.cons.DetalleConsolidado; DELETE Nexo_Corporativa.cons.VentaConsolidada;
DELETE Nexo_Corporativa.alm.MovimientoAlmacen; DELETE Nexo_Corporativa.alm.LineaTraslado; DELETE Nexo_Corporativa.alm.Traslado;
DELETE Nexo_Corporativa.alm.ExistenciaAlmacen; DELETE Nexo_Corporativa.alm.LineaEntrada; DELETE Nexo_Corporativa.alm.EntradaProveedor;
DELETE Nexo_Corporativa.cat.Precio; DELETE Nexo_Corporativa.cat.Producto; DELETE Nexo_Corporativa.cat.Cliente;
DELETE Nexo_Corporativa.cat.Proveedor; DELETE Nexo_Corporativa.cat.Categoria;
IF EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'lnk_cor_integra' AND is_disabled = 1)
    ALTER LOGIN [lnk_cor_integra] ENABLE;

/* ---------- 1. Catálogo y entrada de 20 escobas ---------- */
INSERT Nexo_Corporativa.cat.Categoria (Nombre) VALUES (N'Limpieza');
INSERT Nexo_Corporativa.cat.Proveedor (Nombre) VALUES (N'Proveedor de prueba');
DECLARE @Cat int = (SELECT CategoriaId FROM Nexo_Corporativa.cat.Categoria), @Prov int = (SELECT ProveedorId FROM Nexo_Corporativa.cat.Proveedor);
DECLARE @P01 int, @Desde datetime2(3) = DATEADD(MINUTE, -5, SYSUTCDATETIME()), @Cli uniqueidentifier, @J nvarchar(max);
EXEC Nexo_Corporativa.cat.usp_GuardarProducto @ProductoId = @P01 OUTPUT, @CategoriaId = @Cat, @Codigo = 'P01', @Nombre = N'Escoba';
EXEC Nexo_Corporativa.cat.usp_GuardarPrecio @ProductoId = @P01, @Lista = 'Minorista', @Importe = 250, @Desde = @Desde;
EXEC Nexo_Corporativa.cat.usp_GuardarCliente @ClienteId = @Cli OUTPUT, @Nombre = N'Consumidor final', @Tipo = 'Minorista';
SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Cantidad":20}]');
EXEC Nexo_Corporativa.alm.usp_RegistrarEntrada @ProveedorId = @Prov, @Lineas = @J;

/* ---------- 2. D1: Norte trae el catálogo por LS_NEXO_COR ---------- */
DECLARE @f int;
EXEC Nexo_Norte.integ.usp_TraerCatalogo @Filas = @f OUTPUT;
INSERT #R SELECT N'D1: producto P01 copiado a Norte', '1', CAST(COUNT(*) AS nvarchar(10)) FROM Nexo_Norte.cat.ProductoReplica WHERE Codigo = 'P01';
EXEC Nexo_Norte.integ.usp_TraerCatalogo @Filas = @f OUTPUT;   -- repetir no duplica
INSERT #R SELECT N'D1 repetido: precios en Norte', '1', CAST(COUNT(*) AS nvarchar(10)) FROM Nexo_Norte.cat.PrecioReplica;

/* ---------- 3. Despacho de 10 y D2: llega a Norte en tránsito ---------- */
DECLARE @Tr uniqueidentifier, @n int;
SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Cantidad":10}]');
EXEC Nexo_Corporativa.alm.usp_CrearTraslado @DestinoId = 2, @Lineas = @J, @TrasladoId = @Tr OUTPUT;
EXEC Nexo_Corporativa.alm.usp_Despachar @TrasladoId = @Tr;
EXEC Nexo_Norte.integ.usp_TraerDespachos @Nuevos = @n OUTPUT;
EXEC Nexo_Norte.integ.usp_TraerDespachos @Nuevos = @n OUTPUT;  -- repetir no duplica
INSERT #R SELECT N'D2: Norte ve 10 en tránsito', '10', CAST(EnTransito AS nvarchar(10)) FROM Nexo_Norte.ops.vExistencia WHERE ProductoId = @P01;
INSERT #R SELECT N'D2 repetido: traslados en Norte', '1', CAST(COUNT(*) AS nvarchar(10)) FROM Nexo_Norte.ops.TrasladoLocal;

/* ---------- 4. Recepción y venta en Norte ---------- */
DECLARE @V1 uniqueidentifier, @V2 uniqueidentifier, @Num varchar(12), @Err nvarchar(300);
SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Recibido":10}]');
EXEC Nexo_Norte.ops.usp_ConfirmarRecepcion @TrasladoId = @Tr, @Lineas = @J;
SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Cantidad":1}]');
EXEC Nexo_Norte.ops.usp_RegistrarVenta @ClienteId = @Cli, @Tipo = 'Contado', @Lineas = @J, @VentaId = @V1 OUTPUT, @NumeroComprobante = @Num OUTPUT;

/* ---------- 5. C1 + C2 por LS_NEXO_SUC ---------- */
EXEC Nexo_Corporativa.integ.usp_ConsolidarSede @SedeId = 2;
INSERT #R SELECT TOP (1) N'C1: corrida OK con 2 aplicados', 'OK 2', CONCAT(Resultado, ' ', Aplicados) FROM Nexo_Corporativa.integ.BitacoraIntegracion ORDER BY CorridaId DESC;
INSERT #R SELECT N'C1: avisos pendientes en Norte', '0', CAST(COUNT(*) AS nvarchar(10)) FROM Nexo_Norte.integ.vEventosPendientes;
INSERT #R SELECT N'C2: saldo de Norte en corporativo', '9', CAST(Disponible AS nvarchar(10)) FROM Nexo_Corporativa.cons.SaldoPorSede WHERE SedeId = 2 AND ProductoId = @P01;
INSERT #R SELECT N'Conciliación: recibido confirmado', '10', CAST(RecibidoConfirmado AS nvarchar(10)) FROM Nexo_Corporativa.alm.LineaTraslado WHERE TrasladoId = @Tr;

/* ---------- 6. Q1: consulta técnica desde la sucursal hacia corporativo ---------- */
INSERT #R SELECT N'Q1: existencia del almacén vista desde Norte', '10', CAST(Disponible AS nvarchar(10)) FROM Nexo_Norte.corp.vExistenciaAlmacen WHERE Codigo = 'P01';

/* ---------- 7. PRUEBA 4: interrumpir SOLO la integración ---------- */
ALTER LOGIN [lnk_cor_integra] DISABLE;
DECLARE @kill nvarchar(max) = N'';                       -- cerrar conexiones del enlace que siguen abiertas
SELECT @kill += N'KILL ' + CAST(session_id AS nvarchar(10)) + N'; ' FROM sys.dm_exec_sessions WHERE login_name = N'lnk_cor_integra';
EXEC (@kill);

EXEC Nexo_Norte.ops.usp_RegistrarVenta @ClienteId = @Cli, @Tipo = 'Contado', @Lineas = @J, @VentaId = @V2 OUTPUT, @NumeroComprobante = @Num OUTPUT;
INSERT #R SELECT N'Durante la interrupción Norte sigue vendiendo', '8', CAST(Disponible AS nvarchar(10)) FROM Nexo_Norte.ops.vExistencia WHERE ProductoId = @P01;

BEGIN TRY
    EXEC Nexo_Corporativa.integ.usp_ConsolidarSede @SedeId = 2;
    SET @Err = N'(no falló)';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    SET @Err = N'falló';
END CATCH;
INSERT #R VALUES (N'Consolidación con el enlace interrumpido', N'falló', @Err);
INSERT #R SELECT TOP (1) N'Bitácora registra el error', 'Error', Resultado FROM Nexo_Corporativa.integ.BitacoraIntegracion ORDER BY CorridaId DESC;
INSERT #R SELECT N'La venta 2 aún no está en corporativo', '0', CAST(COUNT(*) AS nvarchar(10)) FROM Nexo_Corporativa.cons.VentaConsolidada WHERE VentaId = @V2;
INSERT #R SELECT N'La venta 2 sigue pendiente en Norte', '1', CAST(COUNT(*) AS nvarchar(10)) FROM Nexo_Norte.integ.vEventosPendientes WHERE OperacionId = @V2;

/* ---------- 8. Restablecer y reintentar ---------- */
ALTER LOGIN [lnk_cor_integra] ENABLE;
EXEC Nexo_Corporativa.integ.usp_ConsolidarSede @SedeId = 2;
INSERT #R SELECT TOP (1) N'Reintento: corrida OK con 1 aplicado', 'OK 1', CONCAT(Resultado, ' ', Aplicados) FROM Nexo_Corporativa.integ.BitacoraIntegracion ORDER BY CorridaId DESC;
INSERT #R SELECT N'La venta 2 llegó una sola vez', '1', CAST(COUNT(*) AS nvarchar(10)) FROM Nexo_Corporativa.cons.VentaConsolidada WHERE VentaId = @V2;

/* ---------- 9. Confirmación perdida: corporativo aplicó, la sucursal no se enteró ---------- */
UPDATE Nexo_Norte.integ.EventoPendiente SET ConfirmadoUTC = NULL WHERE OperacionId = @V2;
EXEC Nexo_Corporativa.integ.usp_ConsolidarSede @SedeId = 2;
INSERT #R SELECT TOP (1) N'Reenvío: 0 aplicados y 1 duplicado ignorado', '0 1', CONCAT(Aplicados, ' ', Duplicados) FROM Nexo_Corporativa.integ.BitacoraIntegracion ORDER BY CorridaId DESC;
INSERT #R SELECT N'La venta 2 sigue siendo una sola fila', '1', CAST(COUNT(*) AS nvarchar(10)) FROM Nexo_Corporativa.cons.VentaConsolidada WHERE VentaId = @V2;
INSERT #R SELECT N'Avisos pendientes en Norte al final', '0', CAST(COUNT(*) AS nvarchar(10)) FROM Nexo_Norte.integ.vEventosPendientes;
INSERT #R SELECT N'Saldo final de Norte en corporativo', '8', CAST(Disponible AS nvarchar(10)) FROM Nexo_Corporativa.cons.SaldoPorSede WHERE SedeId = 2 AND ProductoId = @P01;

/* ---------- 10. D1 de un cambio de precio ---------- */
EXEC Nexo_Corporativa.cat.usp_GuardarPrecio @ProductoId = @P01, @Lista = 'Minorista', @Importe = 275;
EXEC Nexo_Norte.integ.usp_TraerCatalogo @Filas = @f OUTPUT;
INSERT #R SELECT N'Precio nuevo vigente en Norte', '275.00', CAST(Importe AS nvarchar(20)) FROM Nexo_Norte.cat.vPrecioVigente WHERE ProductoId = @P01 AND Lista = 'Minorista';

/* ---------- Resultado ---------- */
SELECT Paso, Comprobacion, Esperado, LEFT(Obtenido, 60) AS Obtenido,
       CASE WHEN Esperado = Obtenido THEN 'OK' ELSE 'REVISAR' END AS Resultado
FROM #R ORDER BY Paso;
SELECT CorridaId, Proceso, SedeId, Resultado, Leidos, Aplicados, Duplicados, LEFT(Error, 120) AS Error
FROM Nexo_Corporativa.integ.BitacoraIntegracion ORDER BY CorridaId;
