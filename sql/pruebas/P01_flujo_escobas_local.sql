/* =====================================================================
   NexoGest · pruebas/P01_flujo_escobas_local.sql
   Prueba del flujo completo con el ejemplo del Word:
     el almacén despacha 10 escobas a Norte -> en tránsito no se pueden vender
     -> Norte confirma 10 -> vende 1 -> quedan 9 -> corporativo recibe la venta
     una sola vez aunque se reenvíe -> SaldoPorSede muestra 9, no 8.
   Incluye crédito de C$1,000 con abono de C$300 (saldo 700) y abono excesivo.

   ⚠ SOLO PARA LA INSTANCIA LOCAL DE DESARROLLO (las cinco bases juntas).
   ⚠ BORRA los datos de Nexo_Norte y Nexo_Corporativa al empezar.
   Los pasos marcados [SIM-05] simulan con consultas entre bases lo que en el
   laboratorio hará el script 05 con servidores vinculados y Jobs.
   Versión: 1.0 · 2026-12-01
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF @@SERVERNAME NOT LIKE N'%\BD' BEGIN RAISERROR(N'Esta prueba es solo para la instancia local de desarrollo.', 16, 1); RETURN; END

DECLARE @R TABLE (Paso int IDENTITY, Comprobacion nvarchar(120), Esperado nvarchar(40), Obtenido nvarchar(40));

/* ---------- 0. Dejar las bases vacías ---------- */
DELETE Nexo_Norte.aud.Operacion; DELETE Nexo_Norte.integ.EventoPendiente; DELETE Nexo_Norte.integ.CatalogoAplicado;
DELETE Nexo_Norte.ops.Movimiento; DELETE Nexo_Norte.ops.Devolucion; DELETE Nexo_Norte.ops.Abono; DELETE Nexo_Norte.ops.CuentaCobrar;
DELETE Nexo_Norte.ops.LineaVenta; DELETE Nexo_Norte.ops.Venta; DELETE Nexo_Norte.ops.LineaPedido; DELETE Nexo_Norte.ops.Pedido;
DELETE Nexo_Norte.ops.LineaTrasladoLocal; DELETE Nexo_Norte.ops.TrasladoLocal; DELETE Nexo_Norte.ops.Existencia;
DELETE Nexo_Norte.cat.PrecioReplica; DELETE Nexo_Norte.cat.ProductoReplica; DELETE Nexo_Norte.cat.ClienteReplica;

DELETE Nexo_Corporativa.aud.Operacion; DELETE Nexo_Corporativa.integ.EventoAplicado; DELETE Nexo_Corporativa.integ.EventoRecibido;
DELETE Nexo_Corporativa.integ.BitacoraIntegracion; DELETE Nexo_Corporativa.cons.SaldoPorSede;
DELETE Nexo_Corporativa.cons.AbonoConsolidado; DELETE Nexo_Corporativa.cons.DevolucionConsolidada;
DELETE Nexo_Corporativa.cons.DetalleConsolidado; DELETE Nexo_Corporativa.cons.VentaConsolidada;
DELETE Nexo_Corporativa.alm.MovimientoAlmacen; DELETE Nexo_Corporativa.alm.LineaTraslado; DELETE Nexo_Corporativa.alm.Traslado;
DELETE Nexo_Corporativa.alm.ExistenciaAlmacen; DELETE Nexo_Corporativa.alm.LineaEntrada; DELETE Nexo_Corporativa.alm.EntradaProveedor;
DELETE Nexo_Corporativa.cat.Precio; DELETE Nexo_Corporativa.cat.Producto; DELETE Nexo_Corporativa.cat.Cliente;
DELETE Nexo_Corporativa.cat.Proveedor; DELETE Nexo_Corporativa.cat.Categoria;

/* ---------- 1. Catálogo corporativo ---------- */
INSERT Nexo_Corporativa.cat.Categoria (Nombre) VALUES (N'Limpieza');
INSERT Nexo_Corporativa.cat.Proveedor (Nombre) VALUES (N'Proveedor de prueba');
DECLARE @Cat int = (SELECT CategoriaId FROM Nexo_Corporativa.cat.Categoria WHERE Nombre = N'Limpieza');
DECLARE @Prov int = (SELECT ProveedorId FROM Nexo_Corporativa.cat.Proveedor);
DECLARE @P01 int, @Desde datetime2(3) = DATEADD(MINUTE, -5, SYSUTCDATETIME());
EXEC Nexo_Corporativa.cat.usp_GuardarProducto @ProductoId = @P01 OUTPUT, @CategoriaId = @Cat, @Codigo = 'P01', @Nombre = N'Escoba';
EXEC Nexo_Corporativa.cat.usp_GuardarPrecio @ProductoId = @P01, @Lista = 'Minorista', @Importe = 250, @Desde = @Desde;
EXEC Nexo_Corporativa.cat.usp_GuardarPrecio @ProductoId = @P01, @Lista = 'Mayorista', @Importe = 200, @Desde = @Desde;
DECLARE @CliFinal uniqueidentifier, @CliCredito uniqueidentifier;
EXEC Nexo_Corporativa.cat.usp_GuardarCliente @ClienteId = @CliFinal OUTPUT,   @Nombre = N'Consumidor final', @Tipo = 'Minorista';
EXEC Nexo_Corporativa.cat.usp_GuardarCliente @ClienteId = @CliCredito OUTPUT, @Nombre = N'Comercial La Esquina', @Tipo = 'Mayorista';

/* ---------- 2. Entrada de proveedor: 20 escobas al almacén ---------- */
DECLARE @J nvarchar(max) = CONCAT(N'[{"ProductoId":', @P01, N',"Cantidad":20}]');
EXEC Nexo_Corporativa.alm.usp_RegistrarEntrada @ProveedorId = @Prov, @Lineas = @J;

/* ---------- 3. [SIM-05] Distribución del catálogo a Norte ---------- */
INSERT Nexo_Norte.cat.ProductoReplica (ProductoId, CategoriaId, Codigo, Nombre, Activo, ModificadoUTC)
SELECT ProductoId, CategoriaId, Codigo, Nombre, Activo, ModificadoUTC FROM Nexo_Corporativa.integ.vCatalogoProducto;
INSERT Nexo_Norte.cat.PrecioReplica (PrecioId, ProductoId, Lista, Desde, Importe, ModificadoUTC)
SELECT PrecioId, ProductoId, Lista, Desde, Importe, ModificadoUTC FROM Nexo_Corporativa.integ.vCatalogoPrecio;
INSERT Nexo_Norte.cat.ClienteReplica (ClienteId, Codigo, Nombre, Tipo, Activo, ModificadoUTC)
SELECT ClienteId, Codigo, Nombre, Tipo, Activo, ModificadoUTC FROM Nexo_Corporativa.integ.vCatalogoCliente;

/* ---------- 4. Almacén despacha 10 escobas a Norte ---------- */
DECLARE @Tr uniqueidentifier;
SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Cantidad":10}]');
EXEC Nexo_Corporativa.alm.usp_CrearTraslado @DestinoId = 2, @Lineas = @J, @TrasladoId = @Tr OUTPUT;
EXEC Nexo_Corporativa.alm.usp_Despachar @TrasladoId = @Tr;
INSERT @R SELECT N'Almacén después del despacho', '10', CAST(Disponible AS nvarchar(40))
          FROM Nexo_Corporativa.alm.ExistenciaAlmacen WHERE ProductoId = @P01;

/* ---------- 5. [SIM-05] El despacho llega a Norte como "en tránsito" ---------- */
INSERT Nexo_Norte.ops.TrasladoLocal (TrasladoId, Estado, FechaDespachoUTC)
SELECT DISTINCT TrasladoId, 'Despachado', FechaDespachoUTC FROM Nexo_Corporativa.integ.vDespachosPendientes WHERE DestinoId = 2;
INSERT Nexo_Norte.ops.LineaTrasladoLocal (TrasladoId, ProductoId, Solicitado, Despachado)
SELECT TrasladoId, ProductoId, Solicitado, Despachado FROM Nexo_Corporativa.integ.vDespachosPendientes WHERE DestinoId = 2;
INSERT @R SELECT N'Norte: en tránsito', '10', CAST(EnTransito AS nvarchar(40)) FROM Nexo_Norte.ops.vExistencia WHERE ProductoId = @P01;
INSERT @R SELECT N'Norte: disponible para vender', '0', CAST(Disponible AS nvarchar(40)) FROM Nexo_Norte.ops.vExistencia WHERE ProductoId = @P01;

/* ---------- 6. Intentar vender mercancía en tránsito: debe fallar ---------- */
DECLARE @Venta uniqueidentifier, @Num varchar(12), @Err nvarchar(400);
SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Cantidad":1}]');
BEGIN TRY
    EXEC Nexo_Norte.ops.usp_RegistrarVenta @ClienteId = @CliFinal, @Tipo = 'Contado', @Lineas = @J,
         @VentaId = @Venta OUTPUT, @NumeroComprobante = @Num OUTPUT;
    SET @Err = N'(se permitió)';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    SET @Err = CONCAT(N'Error ', ERROR_NUMBER());
END CATCH;
INSERT @R VALUES (N'Vender 1 escoba en tránsito', N'Error 50016', @Err);

/* ---------- 7. Norte confirma la recepción de 10 ---------- */
SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Recibido":10}]');
EXEC Nexo_Norte.ops.usp_ConfirmarRecepcion @TrasladoId = @Tr, @Lineas = @J;
INSERT @R SELECT N'Norte: disponible tras recibir', '10', CAST(Disponible AS nvarchar(40)) FROM Nexo_Norte.ops.vExistencia WHERE ProductoId = @P01;

/* ---------- 8. Norte vende 1 escoba: quedan 9 ---------- */
SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Cantidad":1}]');
SET @Venta = NULL;
EXEC Nexo_Norte.ops.usp_RegistrarVenta @ClienteId = @CliFinal, @Tipo = 'Contado', @Lineas = @J,
     @VentaId = @Venta OUTPUT, @NumeroComprobante = @Num OUTPUT;
INSERT @R SELECT N'Norte: disponible tras vender 1', '9', CAST(Disponible AS nvarchar(40)) FROM Nexo_Norte.ops.vExistencia WHERE ProductoId = @P01;
INSERT @R VALUES (N'Comprobante legible de la venta', N'NOR-…', @Num);

/* ---------- 9. [SIM-05] Consolidación: leer pendientes, aplicar, confirmar ---------- */
DECLARE @Ap int, @Du int, @Er int, @UE nvarchar(2000), @Lista nvarchar(max);
INSERT Nexo_Corporativa.integ.EventoRecibido (EventoId, SedeId, OperacionId, Tipo, Contenido, CreadoUTC)
SELECT EventoId, SedeId, OperacionId, Tipo, Contenido, CreadoUTC FROM Nexo_Norte.integ.vEventosPendientes;
EXEC Nexo_Corporativa.integ.usp_AplicarEventosRecibidos @Aplicados = @Ap OUTPUT, @Duplicados = @Du OUTPUT, @Errores = @Er OUTPUT, @UltimoError = @UE OUTPUT;
INSERT @R VALUES (N'1ª consolidación: aplicados (recepción + venta)', '2', CAST(@Ap AS nvarchar(40)));
INSERT @R VALUES (N'1ª consolidación: errores', '0', CONCAT(@Er, ' ', @UE));

-- La confirmación "se pierde" (simulamos la falla): NO se ejecuta usp_ConfirmarEventos todavía.
-- 2ª corrida: corporativo vuelve a leer los mismos avisos pendientes
INSERT Nexo_Corporativa.integ.EventoRecibido (EventoId, SedeId, OperacionId, Tipo, Contenido, CreadoUTC)
SELECT EventoId, SedeId, OperacionId, Tipo, Contenido, CreadoUTC FROM Nexo_Norte.integ.vEventosPendientes;
EXEC Nexo_Corporativa.integ.usp_AplicarEventosRecibidos @Aplicados = @Ap OUTPUT, @Duplicados = @Du OUTPUT, @Errores = @Er OUTPUT, @UltimoError = @UE OUTPUT;
INSERT @R VALUES (N'Reintento: aplicados', '0', CAST(@Ap AS nvarchar(40)));
INSERT @R VALUES (N'Reintento: duplicados ignorados', '2', CAST(@Du AS nvarchar(40)));
INSERT @R SELECT N'Filas de esa venta en corporativo', '1', CAST(COUNT(*) AS nvarchar(40))
          FROM Nexo_Corporativa.cons.VentaConsolidada WHERE VentaId = @Venta;

-- Ahora sí confirma en Norte
SET @Lista = (SELECT JSON_QUERY('[' + STRING_AGG('"' + CAST(EventoId AS varchar(36)) + '"', ',') + ']')
              FROM Nexo_Corporativa.integ.EventoAplicado);
EXEC Nexo_Norte.integ.usp_ConfirmarEventos @EventosJson = @Lista;
INSERT @R SELECT N'Avisos pendientes en Norte tras confirmar', '0', CAST(COUNT(*) AS nvarchar(40)) FROM Nexo_Norte.integ.vEventosPendientes;

/* ---------- 10. [SIM-05] Saldo por sede: se reemplaza, no se descuenta ---------- */
MERGE Nexo_Corporativa.cons.SaldoPorSede AS s
USING (SELECT SedeId, ProductoId, Disponible, ActualizadoUTC FROM Nexo_Norte.integ.vExistencia) AS e
   ON s.SedeId = e.SedeId AND s.ProductoId = e.ProductoId
WHEN MATCHED THEN UPDATE SET Disponible = e.Disponible, ActualizadoUTC = e.ActualizadoUTC
WHEN NOT MATCHED THEN INSERT (SedeId, ProductoId, Disponible, ActualizadoUTC) VALUES (e.SedeId, e.ProductoId, e.Disponible, e.ActualizadoUTC);
INSERT @R SELECT N'Corporativo: saldo de Norte', '9', CAST(Disponible AS nvarchar(40)) FROM Nexo_Corporativa.cons.SaldoPorSede WHERE SedeId = 2 AND ProductoId = @P01;
INSERT @R SELECT N'Conciliación: recibido confirmado del traslado', '10', CAST(RecibidoConfirmado AS nvarchar(40))
          FROM Nexo_Corporativa.alm.LineaTraslado WHERE TrasladoId = @Tr;

/* ---------- 11. Crédito: venta de C$1,000, abono de C$300 ---------- */
DECLARE @VentaCred uniqueidentifier;
SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Cantidad":5}]');     -- 5 × 200 (lista mayorista) = 1,000
EXEC Nexo_Norte.ops.usp_RegistrarVenta @ClienteId = @CliCredito, @Tipo = 'Credito', @Lineas = @J,
     @VentaId = @VentaCred OUTPUT, @NumeroComprobante = @Num OUTPUT;
EXEC Nexo_Norte.ops.usp_RegistrarAbono @VentaId = @VentaCred, @Importe = 300;
INSERT @R SELECT N'Crédito: importe original', '1000.00', CAST(ImporteInicial AS nvarchar(40)) FROM Nexo_Norte.ops.vSaldosCliente WHERE VentaId = @VentaCred;
INSERT @R SELECT N'Crédito: saldo tras abono de 300', '700.00', CAST(Saldo AS nvarchar(40)) FROM Nexo_Norte.ops.vSaldosCliente WHERE VentaId = @VentaCred;
BEGIN TRY
    EXEC Nexo_Norte.ops.usp_RegistrarAbono @VentaId = @VentaCred, @Importe = 800;
    SET @Err = N'(se permitió)';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    SET @Err = CONCAT(N'Error ', ERROR_NUMBER());
END CATCH;
INSERT @R VALUES (N'Abono de 800 sobre saldo de 700', N'Error 50022', @Err);

/* ---------- 12. Auditoría: quién, qué, cuándo, desde qué sede ---------- */
INSERT @R SELECT N'Registros de auditoría en Norte', '4 o mas', CAST(COUNT(*) AS nvarchar(40)) FROM Nexo_Norte.aud.Operacion;

/* ---------- Resultado ---------- */
SELECT Paso, Comprobacion, Esperado, Obtenido,
       CASE WHEN Esperado = Obtenido OR (Esperado LIKE N'Error%' AND Obtenido = Esperado)
                 OR (Esperado = N'NOR-…' AND Obtenido LIKE 'NOR-%')
                 OR (Esperado = N'4 o mas' AND TRY_CAST(Obtenido AS int) >= 4)
                 OR (Esperado = '0' AND Obtenido LIKE '0 %')
            THEN 'OK' ELSE 'REVISAR' END AS Resultado
FROM @R ORDER BY Paso;
