/* =====================================================================
   NexoGest · 03b_procedimientos_corporativo.sql
   Vistas y procedimientos de Nexo_Corporativa:
     cat.*   catálogos maestros (solo Administración comercial)
     alm.*   entradas de proveedor y despachos del almacén
     integ.* vistas que leen las sucursales y aplicación de eventos sin duplicar
     rpt.*   vistas de reportes para la aplicación
   La LECTURA remota de sucursales (servidor vinculado) va en el script 05.
   Formato de @Lineas (JSON): [{"ProductoId":1,"Cantidad":10}, ...]
   Versión: 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [Nexo_Corporativa];
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF OBJECT_ID(N'cat.SeqCliente') IS NULL
    CREATE SEQUENCE cat.SeqCliente AS int START WITH 1 INCREMENT BY 1 NO CYCLE;
GO

/* ======================= Catálogos ======================= */
CREATE OR ALTER PROCEDURE cat.usp_GuardarProducto
    @ProductoId   int = NULL OUTPUT,          -- NULL = nuevo
    @CategoriaId  int,
    @Codigo       varchar(30),
    @Nombre       nvarchar(120),
    @Activo       bit = 1,
    @IpOrigen     varchar(45) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRANSACTION;
        IF @ProductoId IS NULL
        BEGIN
            INSERT cat.Producto (CategoriaId, Codigo, Nombre, Activo) VALUES (@CategoriaId, @Codigo, @Nombre, @Activo);
            SET @ProductoId = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            UPDATE cat.Producto SET CategoriaId = @CategoriaId, Codigo = @Codigo, Nombre = @Nombre,
                                    Activo = @Activo, ModificadoUTC = SYSUTCDATETIME()
            WHERE ProductoId = @ProductoId;
            IF @@ROWCOUNT = 0 THROW 50100, N'El producto no existe.', 1;
        END
        INSERT aud.Operacion (Tipo, Objeto, SedeId, IpOrigen, Resultado)
        VALUES ('GuardarProducto', N'cat.Producto', 9, @IpOrigen, CONCAT('ProductoId=', @ProductoId));
    COMMIT TRANSACTION;
END
GO

CREATE OR ALTER PROCEDURE cat.usp_GuardarPrecio      -- nunca modifica precios anteriores: agrega una vigencia nueva
    @ProductoId  int,
    @Lista       varchar(20),
    @Importe     decimal(14,2),
    @Desde       datetime2(3) = NULL,
    @IpOrigen    varchar(45) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRANSACTION;
        INSERT cat.Precio (ProductoId, Lista, Desde, Importe)
        VALUES (@ProductoId, @Lista, ISNULL(@Desde, SYSUTCDATETIME()), @Importe);
        INSERT aud.Operacion (Tipo, Objeto, SedeId, IpOrigen, Resultado)
        VALUES ('GuardarPrecio', N'cat.Precio', 9, @IpOrigen, CONCAT('ProductoId=', @ProductoId, ' ', @Lista, '=', @Importe));
    COMMIT TRANSACTION;
END
GO

CREATE OR ALTER PROCEDURE cat.usp_GuardarCliente
    @ClienteId  uniqueidentifier = NULL OUTPUT,   -- NULL = nuevo
    @Nombre     nvarchar(120),
    @Tipo       varchar(10),
    @Activo     bit = 1,
    @Codigo     varchar(30) = NULL OUTPUT,
    @IpOrigen   varchar(45) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @n int;
    DECLARE @Ids TABLE (ClienteId uniqueidentifier);
    BEGIN TRANSACTION;
        IF @ClienteId IS NULL
        BEGIN
            SET @n = NEXT VALUE FOR cat.SeqCliente;
            SET @Codigo = 'CLI-' + RIGHT('000000' + CAST(@n AS varchar(10)), 6);   -- código corporativo único
            INSERT cat.Cliente (Codigo, Nombre, Tipo, Activo) OUTPUT inserted.ClienteId INTO @Ids
            VALUES (@Codigo, @Nombre, @Tipo, @Activo);
            SELECT @ClienteId = ClienteId FROM @Ids;
        END
        ELSE
        BEGIN
            UPDATE cat.Cliente SET Nombre = @Nombre, Tipo = @Tipo, Activo = @Activo, ModificadoUTC = SYSUTCDATETIME()
            WHERE ClienteId = @ClienteId;
            IF @@ROWCOUNT = 0 THROW 50101, N'El cliente no existe.', 1;
            SELECT @Codigo = Codigo FROM cat.Cliente WHERE ClienteId = @ClienteId;
        END
        INSERT aud.Operacion (OperacionId, Tipo, Objeto, SedeId, IpOrigen, Resultado)
        VALUES (@ClienteId, 'GuardarCliente', N'cat.Cliente', 9, @IpOrigen, @Codigo);
    COMMIT TRANSACTION;
END
GO

/* ======================= Almacén ======================= */
CREATE OR ALTER PROCEDURE alm.usp_RegistrarEntrada
    @ProveedorId  int,
    @Lineas       nvarchar(max),
    @IpOrigen     varchar(45) = NULL,
    @EntradaId    uniqueidentifier = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF ISJSON(@Lineas) <> 1 THROW 50110, N'Las líneas deben enviarse en JSON.', 1;
    DECLARE @L TABLE (Renglon int IDENTITY(1,1) PRIMARY KEY, ProductoId int, Cantidad int);
    INSERT @L (ProductoId, Cantidad) SELECT ProductoId, Cantidad FROM OPENJSON(@Lineas) WITH (ProductoId int, Cantidad int);
    IF NOT EXISTS (SELECT 1 FROM @L) OR EXISTS (SELECT 1 FROM @L WHERE ProductoId IS NULL OR ISNULL(Cantidad, 0) <= 0)
        THROW 50111, N'Cada línea necesita un producto y una cantidad mayor que cero.', 1;
    DECLARE @Ids TABLE (EntradaId uniqueidentifier);

    BEGIN TRANSACTION;
        INSERT alm.EntradaProveedor (ProveedorId) OUTPUT inserted.EntradaId INTO @Ids VALUES (@ProveedorId);
        SELECT @EntradaId = EntradaId FROM @Ids;
        INSERT alm.LineaEntrada (EntradaId, Renglon, ProductoId, Cantidad) SELECT @EntradaId, Renglon, ProductoId, Cantidad FROM @L;

        MERGE alm.ExistenciaAlmacen WITH (HOLDLOCK) AS e
        USING (SELECT ProductoId, SUM(Cantidad) AS Cantidad FROM @L GROUP BY ProductoId) AS r ON e.ProductoId = r.ProductoId
        WHEN MATCHED THEN UPDATE SET Disponible = e.Disponible + r.Cantidad, ActualizadoUTC = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN INSERT (ProductoId, Disponible) VALUES (r.ProductoId, r.Cantidad);

        INSERT alm.MovimientoAlmacen (ProductoId, OperacionOrigen, TipoOperacion, Variacion, Motivo)
        SELECT ProductoId, @EntradaId, 'EntradaProveedor', SUM(Cantidad), N'Entrada de proveedor'
        FROM @L GROUP BY ProductoId;

        INSERT aud.Operacion (OperacionId, Tipo, Objeto, SedeId, IpOrigen, Resultado)
        VALUES (@EntradaId, 'EntradaProveedor', N'alm.EntradaProveedor', 8, @IpOrigen, 'OK');
    COMMIT TRANSACTION;
END
GO

CREATE OR ALTER PROCEDURE alm.usp_CrearTraslado          -- solicitud de una sucursal registrada por el almacén
    @DestinoId   tinyint,
    @Lineas      nvarchar(max),
    @IpOrigen    varchar(45) = NULL,
    @TrasladoId  uniqueidentifier = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF ISJSON(@Lineas) <> 1 THROW 50120, N'Las líneas deben enviarse en JSON.', 1;
    DECLARE @L TABLE (ProductoId int PRIMARY KEY, Cantidad int);
    INSERT @L SELECT ProductoId, SUM(Cantidad) FROM OPENJSON(@Lineas) WITH (ProductoId int, Cantidad int) GROUP BY ProductoId;
    IF NOT EXISTS (SELECT 1 FROM @L) OR EXISTS (SELECT 1 FROM @L WHERE ProductoId IS NULL OR ISNULL(Cantidad, 0) <= 0)
        THROW 50121, N'Cada línea necesita un producto y una cantidad mayor que cero.', 1;
    DECLARE @Ids TABLE (TrasladoId uniqueidentifier);

    BEGIN TRANSACTION;
        INSERT alm.Traslado (DestinoId) OUTPUT inserted.TrasladoId INTO @Ids VALUES (@DestinoId);
        SELECT @TrasladoId = TrasladoId FROM @Ids;
        INSERT alm.LineaTraslado (TrasladoId, ProductoId, Solicitado) SELECT @TrasladoId, ProductoId, Cantidad FROM @L;
        INSERT aud.Operacion (OperacionId, Tipo, Objeto, SedeId, IpOrigen, Resultado)
        VALUES (@TrasladoId, 'CrearTraslado', N'alm.Traslado', 8, @IpOrigen, 'Solicitado');
    COMMIT TRANSACTION;
END
GO

CREATE OR ALTER PROCEDURE alm.usp_Despachar
    @TrasladoId  uniqueidentifier,
    @Lineas      nvarchar(max) = NULL,        -- NULL = despachar lo solicitado
    @IpOrigen    varchar(45) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @D TABLE (ProductoId int PRIMARY KEY, Cantidad int);

    BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM alm.Traslado WITH (UPDLOCK, HOLDLOCK) WHERE TrasladoId = @TrasladoId AND Estado = 'Solicitado')
            THROW 50130, N'El traslado no existe o ya fue despachado.', 1;

        IF @Lineas IS NULL
            INSERT @D SELECT ProductoId, Solicitado FROM alm.LineaTraslado WHERE TrasladoId = @TrasladoId;
        ELSE
            INSERT @D SELECT ProductoId, Cantidad FROM OPENJSON(@Lineas) WITH (ProductoId int, Cantidad int);

        IF EXISTS (SELECT 1 FROM @D AS d LEFT JOIN alm.LineaTraslado AS l ON l.TrasladoId = @TrasladoId AND l.ProductoId = d.ProductoId
                   WHERE l.ProductoId IS NULL OR ISNULL(d.Cantidad, -1) < 0 OR d.Cantidad > l.Solicitado)
            THROW 50131, N'Cantidad a despachar inválida: no puede superar lo solicitado.', 1;

        -- Al salir del almacén, deja de estar disponible en origen
        UPDATE e SET Disponible = e.Disponible - d.Cantidad, ActualizadoUTC = SYSUTCDATETIME()
        FROM alm.ExistenciaAlmacen AS e WITH (UPDLOCK, ROWLOCK)
        JOIN @D AS d ON d.ProductoId = e.ProductoId
        WHERE d.Cantidad > 0 AND e.Disponible >= d.Cantidad;
        IF @@ROWCOUNT <> (SELECT COUNT(*) FROM @D WHERE Cantidad > 0)
            THROW 50132, N'Existencia insuficiente en el almacén.', 1;

        UPDATE l SET Despachado = d.Cantidad
        FROM alm.LineaTraslado AS l JOIN @D AS d ON d.ProductoId = l.ProductoId
        WHERE l.TrasladoId = @TrasladoId;

        INSERT alm.MovimientoAlmacen (ProductoId, OperacionOrigen, TipoOperacion, Variacion, Motivo)
        SELECT ProductoId, @TrasladoId, 'Despacho', -Cantidad, N'Despacho a sucursal' FROM @D WHERE Cantidad > 0;

        UPDATE alm.Traslado SET Estado = 'Despachado', FechaDespachoUTC = SYSUTCDATETIME(), DespachadoPor = USER_NAME()
        WHERE TrasladoId = @TrasladoId;

        INSERT aud.Operacion (OperacionId, Tipo, Objeto, SedeId, IpOrigen, Resultado)
        VALUES (@TrasladoId, 'Despacho', N'alm.Traslado', 8, @IpOrigen, 'Despachado');
    COMMIT TRANSACTION;
END
GO

/* ======================= Vistas que leen las sucursales (por LS_NEXO_COR) ======================= */
CREATE OR ALTER VIEW integ.vCatalogoProducto AS
SELECT ProductoId, CategoriaId, Codigo, Nombre, Activo, ModificadoUTC FROM cat.Producto;
GO
CREATE OR ALTER VIEW integ.vCatalogoPrecio AS
SELECT PrecioId, ProductoId, Lista, Desde, Importe, ModificadoUTC FROM cat.Precio;
GO
CREATE OR ALTER VIEW integ.vCatalogoCliente AS
SELECT ClienteId, Codigo, Nombre, Tipo, Activo, ModificadoUTC FROM cat.Cliente;
GO
CREATE OR ALTER VIEW integ.vUsuarioApp AS
SELECT Usuario, NombreCompleto, HashClave, Rol, SedeId, Activo, ModificadoUTC FROM seg.UsuarioApp;
GO
CREATE OR ALTER VIEW integ.vDespachosPendientes AS
SELECT t.TrasladoId, t.DestinoId, t.FechaDespachoUTC, l.ProductoId, l.Solicitado, l.Despachado
FROM alm.Traslado AS t JOIN alm.LineaTraslado AS l ON l.TrasladoId = t.TrasladoId
WHERE t.Estado = 'Despachado';
GO
CREATE OR ALTER VIEW integ.vExistenciaAlmacen AS
SELECT e.ProductoId, p.Codigo, p.Nombre, e.Disponible, e.ActualizadoUTC
FROM alm.ExistenciaAlmacen AS e JOIN cat.Producto AS p ON p.ProductoId = e.ProductoId;
GO
CREATE OR ALTER VIEW integ.vSaldoPorSede AS
SELECT s.SedeId, s.ProductoId, p.Codigo, s.Disponible, s.ActualizadoUTC
FROM cons.SaldoPorSede AS s JOIN cat.Producto AS p ON p.ProductoId = s.ProductoId;
GO

/* ======================= Aplicar eventos recibidos (una sola vez) =======================
   integ.EventoRecibido lo llena el Job de consolidación (script 05).
   Cada evento se aplica en su propia transacción junto con integ.EventoAplicado:
   si el EventoId ya está aplicado, solo se cuenta como duplicado y no se toca nada. */
CREATE OR ALTER PROCEDURE integ.usp_AplicarEventosRecibidos
    @Aplicados   int = 0 OUTPUT,
    @Duplicados  int = 0 OUTPUT,
    @Errores     int = 0 OUTPUT,
    @UltimoError nvarchar(2000) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SELECT @Aplicados = 0, @Duplicados = 0, @Errores = 0;

    DECLARE @EventoId uniqueidentifier, @SedeId tinyint, @Op uniqueidentifier, @Tipo varchar(30), @C nvarchar(max);
    DECLARE ev CURSOR LOCAL FAST_FORWARD FOR
        SELECT EventoId, SedeId, OperacionId, Tipo, Contenido FROM integ.EventoRecibido ORDER BY CreadoUTC, EventoId;
    OPEN ev;
    FETCH NEXT FROM ev INTO @EventoId, @SedeId, @Op, @Tipo, @C;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        BEGIN TRY
            BEGIN TRANSACTION;
            IF EXISTS (SELECT 1 FROM integ.EventoAplicado WITH (UPDLOCK, HOLDLOCK) WHERE EventoId = @EventoId)
                SET @Duplicados += 1;                                  -- reenvío: no se vuelve a sumar
            ELSE
            BEGIN
                IF @Tipo = 'Cliente'
                BEGIN
                    -- Cliente registrado en una sucursal: mismo ClienteId y código en toda la empresa.
                    -- Se aplica antes que sus ventas (orden por CreadoUTC); si ya existe, no se duplica.
                    INSERT cat.Cliente (ClienteId, Codigo, Nombre, Tipo, Activo)
                    SELECT ClienteId, Codigo, Nombre, Tipo, 1
                    FROM OPENJSON(@C) WITH (ClienteId uniqueidentifier, Codigo varchar(30), Nombre nvarchar(120), Tipo varchar(10)) AS j
                    WHERE NOT EXISTS (SELECT 1 FROM cat.Cliente AS c WHERE c.ClienteId = j.ClienteId);
                END
                ELSE IF @Tipo = 'Venta'
                BEGIN
                    INSERT cons.VentaConsolidada (VentaId, SedeId, NumeroComprobante, ClienteId, FechaUTC, Cajero, Tipo, Total)
                    SELECT VentaId, SedeId, NumeroComprobante, ClienteId, FechaUTC, Cajero, Tipo, Total
                    FROM OPENJSON(@C) WITH (VentaId uniqueidentifier, SedeId tinyint, NumeroComprobante varchar(12),
                                            ClienteId uniqueidentifier, FechaUTC datetime2(3), Cajero sysname,
                                            Tipo varchar(10), Total decimal(14,2));
                    INSERT cons.DetalleConsolidado (VentaId, Renglon, LineaId, ProductoId, Cantidad, PrecioCobrado)
                    SELECT @Op, Renglon, LineaId, ProductoId, Cantidad, PrecioCobrado
                    FROM OPENJSON(@C, '$.Lineas') WITH (LineaId uniqueidentifier, Renglon int, ProductoId int,
                                                        Cantidad int, PrecioCobrado decimal(14,2));
                    -- NO se descuenta inventario aquí: SaldoPorSede se reemplaza con la existencia de la sucursal.
                END
                ELSE IF @Tipo = 'Abono'
                    INSERT cons.AbonoConsolidado (AbonoId, VentaId, SedeId, Importe, FechaUTC, Usuario)
                    SELECT AbonoId, VentaId, SedeId, Importe, FechaUTC, Usuario
                    FROM OPENJSON(@C) WITH (AbonoId uniqueidentifier, VentaId uniqueidentifier, SedeId tinyint,
                                            Importe decimal(14,2), FechaUTC datetime2(3), Usuario sysname);
                ELSE IF @Tipo = 'Devolucion'
                    INSERT cons.DevolucionConsolidada (DevolucionId, VentaId, LineaId, SedeId, ProductoId, Cantidad, EstadoInspeccion, FechaUTC)
                    SELECT DevolucionId, VentaId, LineaId, SedeId, ProductoId, Cantidad, EstadoInspeccion, FechaUTC
                    FROM OPENJSON(@C) WITH (DevolucionId uniqueidentifier, VentaId uniqueidentifier, LineaId uniqueidentifier,
                                            SedeId tinyint, ProductoId int, Cantidad int, EstadoInspeccion varchar(20),
                                            FechaUTC datetime2(3));
                ELSE IF @Tipo = 'RecepcionTraslado'
                BEGIN
                    -- Conciliación: lo despachado frente a lo que la sucursal confirmó haber recibido
                    UPDATE l SET RecibidoConfirmado = r.Recibido
                    FROM alm.LineaTraslado AS l
                    JOIN OPENJSON(@C, '$.Lineas') WITH (ProductoId int, Recibido int) AS r ON r.ProductoId = l.ProductoId
                    WHERE l.TrasladoId = @Op;
                    UPDATE alm.Traslado SET Estado = JSON_VALUE(@C, '$.Estado') WHERE TrasladoId = @Op;
                END
                -- 'Pedido' y 'AjusteInventario' se registran como aplicados sin datos consolidados.

                INSERT integ.EventoAplicado (EventoId, SedeId, Tipo, OperacionId) VALUES (@EventoId, @SedeId, @Tipo, @Op);
                SET @Aplicados += 1;
            END
            DELETE integ.EventoRecibido WHERE EventoId = @EventoId;
            COMMIT TRANSACTION;
        END TRY
        BEGIN CATCH
            IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
            SET @Errores += 1;
            SET @UltimoError = CONCAT(N'Evento ', @EventoId, N' (', @Tipo, N'): ', ERROR_MESSAGE());
            -- el evento queda en EventoRecibido para el siguiente intento
        END CATCH;
        FETCH NEXT FROM ev INTO @EventoId, @SedeId, @Op, @Tipo, @C;
    END
    CLOSE ev; DEALLOCATE ev;
END
GO

/* ======================= Reportes (rpt) ======================= */
CREATE OR ALTER VIEW rpt.vVentasPorSede AS
SELECT s.SedeId, s.Nombre AS Sede, CAST(v.FechaUTC AS date) AS Fecha,
       COUNT(*) AS Ventas, SUM(v.Total) AS Total
FROM cons.VentaConsolidada AS v JOIN cat.Sede AS s ON s.SedeId = v.SedeId
GROUP BY s.SedeId, s.Nombre, CAST(v.FechaUTC AS date);
GO
CREATE OR ALTER VIEW rpt.vSaldoPorSede AS
SELECT s.SedeId, se.Nombre AS Sede, p.Codigo, p.Nombre AS Producto, s.Disponible, s.ActualizadoUTC
FROM cons.SaldoPorSede AS s
JOIN cat.Sede AS se ON se.SedeId = s.SedeId
JOIN cat.Producto AS p ON p.ProductoId = s.ProductoId;
GO
CREATE OR ALTER VIEW rpt.vTraslados AS          -- despachado, en tránsito, recibido y diferencias por aclarar
SELECT t.TrasladoId, se.Nombre AS Destino, t.Estado, t.FechaDespachoUTC, p.Codigo, p.Nombre AS Producto,
       l.Solicitado, l.Despachado, l.RecibidoConfirmado,
       CASE WHEN t.Estado = 'Despachado' THEN l.Despachado ELSE 0 END AS EnTransito,
       CASE WHEN l.RecibidoConfirmado IS NOT NULL THEN l.Despachado - l.RecibidoConfirmado ELSE 0 END AS PorAclarar
FROM alm.Traslado AS t
JOIN cat.Sede AS se ON se.SedeId = t.DestinoId
JOIN alm.LineaTraslado AS l ON l.TrasladoId = t.TrasladoId
JOIN cat.Producto AS p ON p.ProductoId = l.ProductoId;
GO
CREATE OR ALTER VIEW rpt.vUltimaConsolidacion AS -- una sede sin datos recientes aparece como "no disponible", no como cero
SELECT s.SedeId, s.Nombre AS Sede,
       MAX(CASE WHEN b.Resultado = 'OK' THEN b.FinUTC END) AS UltimaConsolidacionOK,
       MAX(CASE WHEN b.Resultado = 'Error' THEN b.FinUTC END) AS UltimoError
FROM cat.Sede AS s
LEFT JOIN integ.BitacoraIntegracion AS b ON b.SedeId = s.SedeId AND b.Proceso = 'Consolidacion'
WHERE s.Tipo = 'Sucursal'
GROUP BY s.SedeId, s.Nombre;
GO

PRINT N'03b aplicado en Nexo_Corporativa';
