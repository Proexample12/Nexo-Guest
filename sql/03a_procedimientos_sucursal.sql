/* =====================================================================
   NexoGest · 03a_procedimientos_sucursal.sql
   Vistas y procedimientos de UNA base de sucursal. Se ejecuta cuatro veces.
   Todas las operaciones se registran en una sola transacción local junto
   con su aviso pendiente (integ.EventoPendiente) y su auditoría.

   Modo      : SQLCMD · Variable: BaseDatos = Nexo_Central | Nexo_Norte | Nexo_Sur | Nexo_Este
   Formato de @Lineas (JSON):
     usp_RegistrarVenta       [{"ProductoId":1,"Cantidad":2}, ...]
     usp_ConfirmarRecepcion   [{"ProductoId":1,"Recibido":10}, ...]
   Errores   : THROW 500xx con mensaje en español (la app los muestra tal cual).
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [$(BaseDatos)];
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ======================= Vistas de lectura ======================= */
CREATE OR ALTER VIEW cat.vPrecioVigente
AS
SELECT p.ProductoId, p.Codigo, p.Nombre, x.Lista, x.Importe, x.Desde
FROM cat.ProductoReplica AS p
JOIN (SELECT pr.ProductoId, pr.Lista, pr.Importe, pr.Desde,
             ROW_NUMBER() OVER (PARTITION BY pr.ProductoId, pr.Lista ORDER BY pr.Desde DESC) AS rn
      FROM cat.PrecioReplica AS pr
      WHERE pr.Desde <= SYSUTCDATETIME()) AS x
  ON x.ProductoId = p.ProductoId AND x.rn = 1
WHERE p.Activo = 1;
GO

CREATE OR ALTER VIEW ops.vExistencia
AS
SELECT p.ProductoId, p.Codigo, p.Nombre,
       ISNULL(e.Disponible, 0) AS Disponible,
       ISNULL(t.EnTransito, 0) AS EnTransito,          -- despachado, todavía no recibido: NO se puede vender
       e.ActualizadoUTC
FROM cat.ProductoReplica AS p
LEFT JOIN ops.Existencia AS e ON e.ProductoId = p.ProductoId
LEFT JOIN (SELECT l.ProductoId, SUM(l.Despachado) AS EnTransito
           FROM ops.LineaTrasladoLocal AS l
           JOIN ops.TrasladoLocal AS tl ON tl.TrasladoId = l.TrasladoId
           WHERE tl.Estado = 'Despachado'
           GROUP BY l.ProductoId) AS t ON t.ProductoId = p.ProductoId;
GO

CREATE OR ALTER VIEW ops.vSaldosCliente
AS
SELECT c.VentaId, v.NumeroComprobante, cl.Codigo AS ClienteCodigo, cl.Nombre AS Cliente,
       c.ImporteInicial, ISNULL(a.Abonado, 0) AS Abonado,
       c.ImporteInicial - ISNULL(a.Abonado, 0) AS Saldo, c.Vencimiento
FROM ops.CuentaCobrar AS c
JOIN ops.Venta AS v ON v.VentaId = c.VentaId
JOIN cat.ClienteReplica AS cl ON cl.ClienteId = v.ClienteId
LEFT JOIN (SELECT VentaId, SUM(Importe) AS Abonado FROM ops.Abono GROUP BY VentaId) AS a ON a.VentaId = c.VentaId;
GO

CREATE OR ALTER VIEW ops.vTrasladosEnTransito
AS
SELECT tl.TrasladoId, tl.FechaDespachoUTC, l.ProductoId, p.Codigo, p.Nombre, l.Solicitado, l.Despachado
FROM ops.TrasladoLocal AS tl
JOIN ops.LineaTrasladoLocal AS l ON l.TrasladoId = tl.TrasladoId
JOIN cat.ProductoReplica AS p ON p.ProductoId = l.ProductoId
WHERE tl.Estado = 'Despachado';
GO

/* ======================= Venta ======================= */
CREATE OR ALTER PROCEDURE ops.usp_RegistrarVenta
    @ClienteId          uniqueidentifier,
    @Tipo               varchar(10),               -- 'Contado' | 'Credito'
    @Lineas             nvarchar(max),
    @Vencimiento        date = NULL,               -- solo crédito; por defecto +30 días
    @IpOrigen           varchar(45) = NULL,
    @VentaId            uniqueidentifier = NULL OUTPUT,
    @NumeroComprobante  varchar(12) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Sede tinyint, @Cod char(3), @Lista varchar(20), @Ahora datetime2(3) = SYSUTCDATETIME();
    SELECT @Sede = SedeId, @Cod = SedeCodigo FROM integ.ConfiguracionLocal;
    SELECT @Lista = Tipo FROM cat.ClienteReplica WHERE ClienteId = @ClienteId AND Activo = 1;

    IF @Lista IS NULL                        THROW 50010, N'Cliente inexistente o inactivo en esta sucursal.', 1;
    IF @Tipo IS NULL OR @Tipo NOT IN ('Contado', 'Credito')
                                             THROW 50011, N'Tipo de venta inválido (Contado o Credito).', 1;
    IF ISJSON(@Lineas) <> 1                  THROW 50012, N'Las líneas de la venta deben enviarse en JSON.', 1;

    DECLARE @L TABLE (Renglon int IDENTITY(1,1) PRIMARY KEY, ProductoId int, Cantidad int, Precio decimal(14,2));
    INSERT @L (ProductoId, Cantidad)
    SELECT ProductoId, Cantidad FROM OPENJSON(@Lineas) WITH (ProductoId int '$.ProductoId', Cantidad int '$.Cantidad');

    IF NOT EXISTS (SELECT 1 FROM @L)         THROW 50013, N'La venta no tiene líneas.', 1;
    IF EXISTS (SELECT 1 FROM @L WHERE ProductoId IS NULL OR Cantidad IS NULL OR Cantidad <= 0)
                                             THROW 50014, N'Cada línea necesita un producto y una cantidad mayor que cero.', 1;

    UPDATE l SET Precio = pv.Importe
    FROM @L AS l JOIN cat.vPrecioVigente AS pv ON pv.ProductoId = l.ProductoId AND pv.Lista = @Lista;
    IF EXISTS (SELECT 1 FROM @L WHERE Precio IS NULL)
                                             THROW 50015, N'Hay productos sin precio vigente para la lista del cliente.', 1;

    DECLARE @Q TABLE (ProductoId int PRIMARY KEY, Cantidad int);
    INSERT @Q SELECT ProductoId, SUM(Cantidad) FROM @L GROUP BY ProductoId;

    DECLARE @Total decimal(14,2) = (SELECT SUM(Cantidad * Precio) FROM @L);
    DECLARE @Ids TABLE (VentaId uniqueidentifier);
    DECLARE @n int, @Evento nvarchar(max);

    BEGIN TRANSACTION;
        -- 1. Descontar existencia solo si alcanza (la mercancía en tránsito no cuenta)
        UPDATE e SET Disponible = e.Disponible - q.Cantidad, ActualizadoUTC = @Ahora
        FROM ops.Existencia AS e WITH (UPDLOCK, ROWLOCK)
        JOIN @Q AS q ON q.ProductoId = e.ProductoId
        WHERE e.Disponible >= q.Cantidad;
        IF @@ROWCOUNT <> (SELECT COUNT(*) FROM @Q)
            THROW 50016, N'Existencia insuficiente para uno o más productos.', 1;

        -- 2. Cabecera con comprobante legible y Id global
        SET @n = NEXT VALUE FOR ops.SeqComprobante;
        SET @NumeroComprobante = @Cod + '-' + RIGHT('000000' + CAST(@n AS varchar(10)), 6);
        INSERT ops.Venta (NumeroComprobante, ClienteId, Tipo, Total)
        OUTPUT inserted.VentaId INTO @Ids
        VALUES (@NumeroComprobante, @ClienteId, @Tipo, @Total);
        SELECT @VentaId = VentaId FROM @Ids;

        -- 3. Renglones con el precio efectivamente cobrado
        INSERT ops.LineaVenta (VentaId, Renglon, ProductoId, Cantidad, PrecioCobrado)
        SELECT @VentaId, Renglon, ProductoId, Cantidad, Precio FROM @L;

        -- 4. Movimiento de inventario
        INSERT ops.Movimiento (ProductoId, OperacionOrigen, TipoOperacion, Variacion, Motivo)
        SELECT ProductoId, @VentaId, 'Venta', -Cantidad, N'Venta ' + @NumeroComprobante FROM @Q;

        -- 5. Cuenta por cobrar si es a crédito
        IF @Tipo = 'Credito'
            INSERT ops.CuentaCobrar (VentaId, Vencimiento, ImporteInicial)
            VALUES (@VentaId, ISNULL(@Vencimiento, DATEADD(DAY, 30, CAST(@Ahora AS date))), @Total);

        -- 6. Aviso pendiente para corporativo (mismo Id: el reenvío no duplica)
        SET @Evento = (SELECT v.VentaId, v.NumeroComprobante, v.ClienteId, v.SedeOrigen AS SedeId,
                              v.FechaUTC, v.Cajero, v.Tipo, v.Total,
                              (SELECT lv.LineaId, lv.Renglon, lv.ProductoId, lv.Cantidad, lv.PrecioCobrado
                               FROM ops.LineaVenta AS lv WHERE lv.VentaId = v.VentaId
                               ORDER BY lv.Renglon FOR JSON PATH) AS Lineas
                       FROM ops.Venta AS v WHERE v.VentaId = @VentaId
                       FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT integ.EventoPendiente (OperacionId, Tipo, Contenido) VALUES (@VentaId, 'Venta', @Evento);

        -- 7. Auditoría: empleado (USER_NAME), cuenta de conexión, sede, hora e IP
        INSERT aud.Operacion (OperacionId, Tipo, Objeto, IpOrigen, Resultado)
        VALUES (@VentaId, 'Venta', N'ops.Venta', @IpOrigen, 'OK');
    COMMIT TRANSACTION;
END
GO

/* ======================= Cliente nuevo registrado en la sucursal =======================
   El cliente queda disponible de inmediato en esta sede (aunque no haya enlace) y viaja a
   corporativo como aviso 'Cliente'. Corporativo lo da de alta con el MISMO ClienteId y código,
   y la distribución (D1) lo entrega a las demás sucursales.
   ModificadoUTC = 1900-01-01 marca "aún no confirmado por corporativo": así no adelanta la marca
   de agua de la distribución incremental; al volver desde corporativo se actualiza. */
CREATE OR ALTER PROCEDURE ops.usp_RegistrarCliente
    @Nombre     nvarchar(120),
    @Tipo       varchar(10) = 'Minorista',          -- 'Minorista' | 'Mayorista'
    @IpOrigen   varchar(45) = NULL,
    @ClienteId  uniqueidentifier = NULL OUTPUT,
    @Codigo     varchar(30) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Sede tinyint, @Cod char(3), @n int, @Evento nvarchar(max);
    SELECT @Sede = SedeId, @Cod = SedeCodigo FROM integ.ConfiguracionLocal;
    SET @Nombre = LTRIM(RTRIM(@Nombre));

    IF @Nombre IS NULL OR LEN(@Nombre) < 3   THROW 50060, N'Escribe el nombre del cliente (al menos 3 letras).', 1;
    IF @Tipo IS NULL OR @Tipo NOT IN ('Minorista', 'Mayorista')
                                             THROW 50061, N'Tipo de cliente inválido (Minorista o Mayorista).', 1;
    IF EXISTS (SELECT 1 FROM cat.ClienteReplica WHERE Nombre = @Nombre AND Activo = 1)
                                             THROW 50062, N'Ya existe un cliente activo con ese nombre en esta sucursal. Búscalo en la lista.', 1;

    SET @ClienteId = NEWID();

    BEGIN TRANSACTION;
        SET @n = NEXT VALUE FOR ops.SeqCliente;
        SET @Codigo = @Cod + '-C-' + RIGHT('000000' + CAST(@n AS varchar(10)), 6);

        INSERT cat.ClienteReplica (ClienteId, Codigo, Nombre, Tipo, Activo, ModificadoUTC)
        VALUES (@ClienteId, @Codigo, @Nombre, @Tipo, 1, '19000101');

        SET @Evento = (SELECT @ClienteId AS ClienteId, @Codigo AS Codigo, @Nombre AS Nombre, @Tipo AS Tipo,
                              @Sede AS SedeId, SYSUTCDATETIME() AS FechaUTC, USER_NAME() AS Usuario
                       FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT integ.EventoPendiente (OperacionId, Tipo, Contenido) VALUES (@ClienteId, 'Cliente', @Evento);

        INSERT aud.Operacion (OperacionId, Tipo, Objeto, IpOrigen, Resultado)
        VALUES (@ClienteId, 'Cliente', N'cat.ClienteReplica', @IpOrigen, 'OK');
    COMMIT TRANSACTION;
END
GO

/* ======================= Abono ======================= */
CREATE OR ALTER PROCEDURE ops.usp_RegistrarAbono
    @VentaId   uniqueidentifier,
    @Importe   decimal(14,2),
    @IpOrigen  varchar(45) = NULL,
    @AbonoId   uniqueidentifier = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @Importe IS NULL OR @Importe <= 0 THROW 50020, N'El abono debe ser mayor que cero.', 1;

    DECLARE @Saldo decimal(14,2), @Evento nvarchar(max);
    DECLARE @Ids TABLE (AbonoId uniqueidentifier);

    BEGIN TRANSACTION;
        SELECT @Saldo = c.ImporteInicial
                      - ISNULL((SELECT SUM(a.Importe) FROM ops.Abono AS a WITH (UPDLOCK, HOLDLOCK)
                                WHERE a.VentaId = c.VentaId), 0)
        FROM ops.CuentaCobrar AS c WITH (UPDLOCK, HOLDLOCK)
        WHERE c.VentaId = @VentaId;

        IF @Saldo IS NULL     THROW 50021, N'La venta no tiene cuenta por cobrar.', 1;
        IF @Importe > @Saldo  THROW 50022, N'El abono supera el saldo pendiente.', 1;

        INSERT ops.Abono (VentaId, Importe) OUTPUT inserted.AbonoId INTO @Ids VALUES (@VentaId, @Importe);
        SELECT @AbonoId = AbonoId FROM @Ids;

        SET @Evento = (SELECT a.AbonoId, a.VentaId, c.SedeId, a.Importe, a.FechaUTC, a.Usuario
                       FROM ops.Abono AS a CROSS JOIN integ.ConfiguracionLocal AS c
                       WHERE a.AbonoId = @AbonoId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT integ.EventoPendiente (OperacionId, Tipo, Contenido) VALUES (@AbonoId, 'Abono', @Evento);

        INSERT aud.Operacion (OperacionId, Tipo, Objeto, IpOrigen, Resultado)
        VALUES (@AbonoId, 'Abono', N'ops.Abono', @IpOrigen, 'OK');
    COMMIT TRANSACTION;
END
GO

/* ======================= Recepción de traslado ======================= */
CREATE OR ALTER PROCEDURE ops.usp_ConfirmarRecepcion
    @TrasladoId  uniqueidentifier,
    @Lineas      nvarchar(max),
    @IpOrigen    varchar(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF ISJSON(@Lineas) <> 1 THROW 50030, N'Las cantidades recibidas deben enviarse en JSON.', 1;

    DECLARE @R TABLE (ProductoId int PRIMARY KEY, Recibido int);
    INSERT @R SELECT ProductoId, Recibido FROM OPENJSON(@Lineas) WITH (ProductoId int '$.ProductoId', Recibido int '$.Recibido');
    DECLARE @Evento nvarchar(max);

    BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM ops.TrasladoLocal WITH (UPDLOCK, HOLDLOCK)
                       WHERE TrasladoId = @TrasladoId AND Estado = 'Despachado')
            THROW 50031, N'El traslado no existe o no está en tránsito.', 1;

        IF (SELECT COUNT(*) FROM @R) <> (SELECT COUNT(*) FROM ops.LineaTrasladoLocal WHERE TrasladoId = @TrasladoId)
            THROW 50032, N'Debe informar la cantidad recibida de todas las líneas del traslado.', 1;

        IF EXISTS (SELECT 1 FROM @R AS r
                   LEFT JOIN ops.LineaTrasladoLocal AS l ON l.TrasladoId = @TrasladoId AND l.ProductoId = r.ProductoId
                   WHERE l.ProductoId IS NULL OR r.Recibido IS NULL OR r.Recibido < 0 OR r.Recibido > l.Despachado)
            THROW 50033, N'Cantidad recibida inválida: no puede ser negativa ni mayor que lo despachado.', 1;

        UPDATE l SET Recibido = r.Recibido
        FROM ops.LineaTrasladoLocal AS l JOIN @R AS r ON r.ProductoId = l.ProductoId
        WHERE l.TrasladoId = @TrasladoId;

        -- Solo ahora la mercancía pasa a estar disponible para vender
        MERGE ops.Existencia WITH (HOLDLOCK) AS e
        USING (SELECT ProductoId, Recibido FROM @R WHERE Recibido > 0) AS r ON e.ProductoId = r.ProductoId
        WHEN MATCHED THEN UPDATE SET Disponible = e.Disponible + r.Recibido, ActualizadoUTC = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN INSERT (ProductoId, Disponible) VALUES (r.ProductoId, r.Recibido);

        INSERT ops.Movimiento (ProductoId, OperacionOrigen, TipoOperacion, Variacion, Motivo)
        SELECT ProductoId, @TrasladoId, 'Recepcion', Recibido, N'Recepción de traslado' FROM @R WHERE Recibido > 0;

        UPDATE ops.TrasladoLocal
        SET Estado = CASE WHEN EXISTS (SELECT 1 FROM ops.LineaTrasladoLocal
                                       WHERE TrasladoId = @TrasladoId AND Recibido < Despachado)
                          THEN 'RecibidoParcial' ELSE 'Recibido' END,
            RecibidoPor = USER_NAME(), FechaRecepcionUTC = SYSUTCDATETIME()
        WHERE TrasladoId = @TrasladoId;

        SET @Evento = (SELECT t.TrasladoId, c.SedeId, t.Estado, t.RecibidoPor, t.FechaRecepcionUTC,
                              (SELECT l.ProductoId, l.Despachado, l.Recibido FROM ops.LineaTrasladoLocal AS l
                               WHERE l.TrasladoId = t.TrasladoId FOR JSON PATH) AS Lineas
                       FROM ops.TrasladoLocal AS t CROSS JOIN integ.ConfiguracionLocal AS c
                       WHERE t.TrasladoId = @TrasladoId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT integ.EventoPendiente (OperacionId, Tipo, Contenido) VALUES (@TrasladoId, 'RecepcionTraslado', @Evento);

        INSERT aud.Operacion (OperacionId, Tipo, Objeto, IpOrigen, Resultado)
        VALUES (@TrasladoId, 'RecepcionTraslado', N'ops.TrasladoLocal', @IpOrigen, 'OK');
    COMMIT TRANSACTION;
END
GO

/* ======================= Devoluciones ======================= */
CREATE OR ALTER PROCEDURE ops.usp_RegistrarDevolucion        -- la autoriza el gerente de sucursal
    @LineaId       uniqueidentifier,
    @Cantidad      int,
    @Motivo        nvarchar(200),
    @IpOrigen      varchar(45) = NULL,
    @DevolucionId  uniqueidentifier = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @Cantidad IS NULL OR @Cantidad <= 0 THROW 50040, N'La cantidad devuelta debe ser mayor que cero.', 1;
    IF NULLIF(LTRIM(@Motivo), N'') IS NULL THROW 50041, N'La devolución necesita un motivo.', 1;

    DECLARE @Vendida int, @Devuelta int;
    DECLARE @Ids TABLE (DevolucionId uniqueidentifier);
    BEGIN TRANSACTION;
        SELECT @Vendida = Cantidad FROM ops.LineaVenta WITH (UPDLOCK, HOLDLOCK) WHERE LineaId = @LineaId;
        IF @Vendida IS NULL THROW 50042, N'El renglón de venta no existe en esta sucursal.', 1;
        SELECT @Devuelta = ISNULL(SUM(Cantidad), 0) FROM ops.Devolucion WITH (UPDLOCK, HOLDLOCK) WHERE LineaId = @LineaId;
        IF @Devuelta + @Cantidad > @Vendida
            THROW 50043, N'No se puede devolver más de lo vendido menos lo ya devuelto.', 1;

        INSERT ops.Devolucion (LineaId, Cantidad, AutorizadoPor, Motivo)
        OUTPUT inserted.DevolucionId INTO @Ids
        VALUES (@LineaId, @Cantidad, USER_NAME(), @Motivo);
        SELECT @DevolucionId = DevolucionId FROM @Ids;

        INSERT aud.Operacion (OperacionId, Tipo, Objeto, IpOrigen, Resultado)
        VALUES (@DevolucionId, 'Devolucion', N'ops.Devolucion', @IpOrigen, 'Autorizada');
    COMMIT TRANSACTION;
END
GO

CREATE OR ALTER PROCEDURE ops.usp_InspeccionarDevolucion      -- encargado de inventario
    @DevolucionId  uniqueidentifier,
    @Estado        varchar(20),          -- 'Apta' repone existencia; 'Danada' no
    @IpOrigen      varchar(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @Estado IS NULL OR @Estado NOT IN ('Apta', 'Danada') THROW 50044, N'Estado de inspección inválido (Apta o Danada).', 1;

    DECLARE @ProductoId int, @Cantidad int, @Evento nvarchar(max);
    BEGIN TRANSACTION;
        SELECT @ProductoId = lv.ProductoId, @Cantidad = d.Cantidad
        FROM ops.Devolucion AS d WITH (UPDLOCK, HOLDLOCK)
        JOIN ops.LineaVenta AS lv ON lv.LineaId = d.LineaId
        WHERE d.DevolucionId = @DevolucionId AND d.EstadoInspeccion = 'Pendiente';
        IF @ProductoId IS NULL THROW 50045, N'La devolución no existe o ya fue inspeccionada.', 1;

        UPDATE ops.Devolucion SET EstadoInspeccion = @Estado WHERE DevolucionId = @DevolucionId;

        IF @Estado = 'Apta'
        BEGIN
            MERGE ops.Existencia WITH (HOLDLOCK) AS e
            USING (SELECT @ProductoId AS ProductoId, @Cantidad AS Cantidad) AS r ON e.ProductoId = r.ProductoId
            WHEN MATCHED THEN UPDATE SET Disponible = e.Disponible + r.Cantidad, ActualizadoUTC = SYSUTCDATETIME()
            WHEN NOT MATCHED THEN INSERT (ProductoId, Disponible) VALUES (r.ProductoId, r.Cantidad);
            INSERT ops.Movimiento (ProductoId, OperacionOrigen, TipoOperacion, Variacion, Motivo)
            VALUES (@ProductoId, @DevolucionId, 'Devolucion', @Cantidad, N'Devolución apta para la venta');
        END

        SET @Evento = (SELECT d.DevolucionId, lv.VentaId, d.LineaId, c.SedeId, lv.ProductoId, d.Cantidad,
                              d.EstadoInspeccion, d.FechaUTC
                       FROM ops.Devolucion AS d JOIN ops.LineaVenta AS lv ON lv.LineaId = d.LineaId
                       CROSS JOIN integ.ConfiguracionLocal AS c
                       WHERE d.DevolucionId = @DevolucionId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT integ.EventoPendiente (OperacionId, Tipo, Contenido) VALUES (@DevolucionId, 'Devolucion', @Evento);

        INSERT aud.Operacion (OperacionId, Tipo, Objeto, IpOrigen, Resultado)
        VALUES (@DevolucionId, 'InspeccionDevolucion', N'ops.Devolucion', @IpOrigen, @Estado);
    COMMIT TRANSACTION;
END
GO

/* ======================= Integración (las usa corporativo) ======================= */
CREATE OR ALTER VIEW integ.vEventosPendientes
AS
SELECT e.EventoId, c.SedeId, e.OperacionId, e.Tipo, e.Contenido, e.CreadoUTC
FROM integ.EventoPendiente AS e CROSS JOIN integ.ConfiguracionLocal AS c
WHERE e.ConfirmadoUTC IS NULL;
GO

CREATE OR ALTER VIEW integ.vExistencia
AS
SELECT c.SedeId, e.ProductoId, e.Disponible, e.ActualizadoUTC
FROM ops.Existencia AS e CROSS JOIN integ.ConfiguracionLocal AS c;
GO

CREATE OR ALTER PROCEDURE integ.usp_ConfirmarEventos
    @EventosJson  nvarchar(max),          -- ["guid1","guid2",...]
    @Confirmados  int = NULL OUTPUT       -- parámetro de salida: funciona por servidor vinculado sin MSDTC
AS
BEGIN
    SET NOCOUNT ON;
    IF ISJSON(@EventosJson) <> 1 THROW 50050, N'La lista de eventos debe ser JSON.', 1;
    UPDATE e SET ConfirmadoUTC = SYSUTCDATETIME()
    FROM integ.EventoPendiente AS e
    JOIN (SELECT TRY_CAST(value AS uniqueidentifier) AS EventoId FROM OPENJSON(@EventosJson)) AS j
      ON j.EventoId = e.EventoId
    WHERE e.ConfirmadoUTC IS NULL;      -- confirmar dos veces no cambia nada
    SET @Confirmados = @@ROWCOUNT;
END
GO

PRINT N'03a aplicado en $(BaseDatos)';
