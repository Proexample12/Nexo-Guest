/* =====================================================================
   NexoGest · pruebas/P05_cliente_en_sucursal_local.sql
   Cliente nuevo registrado en una sucursal:
     vend.norte01 registra un cliente en Nexo_Norte -> le vende de inmediato
     -> la consolidación lo da de alta en corporativo ANTES que su venta
     -> la distribución lo entrega a Sur con el mismo ClienteId y código
     -> en Norte deja de estar "pendiente". Además: nombre repetido y permisos.

   No borra datos: agrega un cliente y una venta de prueba (nombre único).
   ⚠ SOLO PARA LA INSTANCIA LOCAL DE DESARROLLO (usa los servidores vinculados en bucle).
   Versión: 1.0 · 2026-12-02
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF @@SERVERNAME NOT LIKE N'%\BD' BEGIN RAISERROR(N'Esta prueba es solo para la instancia local de desarrollo.', 16, 1); RETURN; END
GO
USE Nexo_Norte;   -- EXECUTE AS USER necesita estar en la base del empleado
GO

DECLARE @R TABLE (Paso int IDENTITY, Comprobacion nvarchar(120), Esperado nvarchar(60), Obtenido nvarchar(60));
DECLARE @Nombre nvarchar(120) = N'Ferretería de prueba P05 ' + LEFT(CONVERT(varchar(36), NEWID()), 8);
DECLARE @Id uniqueidentifier, @Cod varchar(30), @VentaId uniqueidentifier, @Num varchar(12), @Lineas nvarchar(max),
        @Prod int, @Err nvarchar(400);

/* ---------- 1. Norte registra el cliente ---------- */
EXECUTE AS USER = N'vend.norte01';
    EXEC Nexo_Norte.ops.usp_RegistrarCliente @Nombre = @Nombre, @Tipo = 'Minorista', @IpOrigen = '127.0.0.1',
         @ClienteId = @Id OUTPUT, @Codigo = @Cod OUTPUT;
REVERT;
INSERT @R VALUES (N'Código con prefijo de la sede', N'NOR-C-…', @Cod);
INSERT @R SELECT N'En Norte, pendiente de corporativo', N'1900-01-01',
       CONVERT(varchar(10), ModificadoUTC, 23) FROM Nexo_Norte.cat.ClienteReplica WHERE ClienteId = @Id;
INSERT @R SELECT N'Aviso Cliente pendiente en Norte', N'1', CAST(COUNT(*) AS varchar)
       FROM Nexo_Norte.integ.EventoPendiente WHERE OperacionId = @Id AND Tipo = 'Cliente' AND ConfirmadoUTC IS NULL;
INSERT @R SELECT N'Corporativo todavía no lo tiene', N'0', CAST(COUNT(*) AS varchar)
       FROM Nexo_Corporativa.cat.Cliente WHERE ClienteId = @Id;

/* ---------- 2. Se le vende de inmediato ---------- */
SELECT TOP (1) @Prod = e.ProductoId
FROM Nexo_Norte.ops.Existencia AS e JOIN Nexo_Norte.cat.vPrecioVigente AS p ON p.ProductoId = e.ProductoId AND p.Lista = 'Minorista'
WHERE e.Disponible >= 1 ORDER BY e.Disponible DESC;
SET @Lineas = N'[{"ProductoId":' + CAST(@Prod AS nvarchar) + N',"Cantidad":1}]';
EXECUTE AS USER = N'vend.norte01';
    EXEC Nexo_Norte.ops.usp_RegistrarVenta @ClienteId = @Id, @Tipo = 'Contado', @Lineas = @Lineas,
         @VentaId = @VentaId OUTPUT, @NumeroComprobante = @Num OUTPUT;
REVERT;
INSERT @R VALUES (N'Venta registrada al cliente nuevo', N'NOR-…', @Num);

/* ---------- 3. Consolidación: cliente antes que la venta ---------- */
EXEC Nexo_Corporativa.integ.usp_ConsolidarSede @SedeId = 2;
INSERT @R SELECT N'Corporativo dio de alta el cliente', @Cod, ISNULL(MAX(Codigo), N'(no)')
       FROM Nexo_Corporativa.cat.Cliente WHERE ClienteId = @Id;
INSERT @R SELECT N'Venta consolidada una vez', N'1', CAST(COUNT(*) AS varchar)
       FROM Nexo_Corporativa.cons.VentaConsolidada WHERE VentaId = @VentaId;
INSERT @R SELECT N'Avisos de Norte confirmados', N'0', CAST(COUNT(*) AS varchar)
       FROM Nexo_Norte.integ.EventoPendiente WHERE OperacionId IN (@Id, @VentaId) AND ConfirmadoUTC IS NULL;

/* ---------- 4. Reintento: no duplica ---------- */
UPDATE Nexo_Norte.integ.EventoPendiente SET ConfirmadoUTC = NULL WHERE OperacionId IN (@Id, @VentaId);
EXEC Nexo_Corporativa.integ.usp_ConsolidarSede @SedeId = 2;
INSERT @R SELECT N'Reenvío: cliente sigue una sola vez', N'1', CAST(COUNT(*) AS varchar)
       FROM Nexo_Corporativa.cat.Cliente WHERE ClienteId = @Id;
INSERT @R SELECT N'Reenvío: venta sigue una sola vez', N'1', CAST(COUNT(*) AS varchar)
       FROM Nexo_Corporativa.cons.VentaConsolidada WHERE VentaId = @VentaId;

/* ---------- 5. Distribución: llega a Sur y Norte queda confirmado ---------- */
EXEC Nexo_Sur.integ.usp_TraerCatalogo;
EXEC Nexo_Norte.integ.usp_TraerCatalogo;
INSERT @R SELECT N'Sur recibe el cliente con el mismo código', @Cod, ISNULL(MAX(Codigo), N'(no)')
       FROM Nexo_Sur.cat.ClienteReplica WHERE ClienteId = @Id;
INSERT @R SELECT N'En Norte ya no está pendiente', N'confirmado',
       CASE WHEN MAX(ModificadoUTC) > '19000101' THEN N'confirmado' ELSE N'pendiente' END
       FROM Nexo_Norte.cat.ClienteReplica WHERE ClienteId = @Id;

/* ---------- 6. Reglas y permisos ---------- */
BEGIN TRY
    EXECUTE AS USER = N'vend.norte01';
    EXEC Nexo_Norte.ops.usp_RegistrarCliente @Nombre = @Nombre, @Tipo = 'Minorista';
    REVERT; SET @Err = N'(aceptado)';
END TRY
BEGIN CATCH
    REVERT; SET @Err = CAST(ERROR_NUMBER() AS nvarchar);
END CATCH;
INSERT @R VALUES (N'Nombre repetido en la sucursal', N'50062', @Err);

BEGIN TRY
    EXECUTE AS USER = N'caja.norte01';
    EXEC Nexo_Norte.ops.usp_RegistrarCliente @Nombre = N'No debería crearse', @Tipo = 'Minorista';
    REVERT; SET @Err = N'(aceptado)';
END TRY
BEGIN CATCH
    REVERT; SET @Err = CAST(ERROR_NUMBER() AS nvarchar);
END CATCH;
INSERT @R VALUES (N'Cajero no puede registrar clientes', N'229', @Err);

SELECT Paso, Comprobacion, Esperado, Obtenido,
       CASE WHEN Obtenido = Esperado
              OR (Esperado = N'NOR-C-…' AND Obtenido LIKE 'NOR-C-%')
              OR (Esperado = N'NOR-…'   AND Obtenido LIKE 'NOR-%') THEN 'OK' ELSE 'FALLA' END AS Resultado
FROM @R ORDER BY Paso;
