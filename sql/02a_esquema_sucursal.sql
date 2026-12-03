/* =====================================================================
   NexoGest · 02a_esquema_sucursal.sql
   Esquemas, tablas, restricciones e índices de UNA base de sucursal.
   Se ejecuta cuatro veces (una por sucursal) en la instancia de sucursales.

   Modo      : SQLCMD
   Variables : BaseDatos  = Nexo_Central | Nexo_Norte | Nexo_Sur | Nexo_Este
               SedeId     = 1 | 2 | 3 | 4
               SedeCodigo = CEN | NOR | SUR | EST
   Modelo    : nombres de tablas del Word (figura 3 y anexo Sucursal 1–3),
               con las adiciones del inciso 5 marcadas como [5.x].
   Idempotente: crea solo lo que falta.
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [$(BaseDatos)];
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;          -- requeridos por índices filtrados
SET QUOTED_IDENTIFIER ON;
IF SCHEMA_ID(N'cat')   IS NULL EXEC (N'CREATE SCHEMA cat');    -- copias de catálogos
IF SCHEMA_ID(N'ops')   IS NULL EXEC (N'CREATE SCHEMA ops');    -- operaciones de la sede
IF SCHEMA_ID(N'integ') IS NULL EXEC (N'CREATE SCHEMA integ');  -- integración con corporativo
IF SCHEMA_ID(N'seg')   IS NULL EXEC (N'CREATE SCHEMA seg');    -- usuarios de la aplicación
IF SCHEMA_ID(N'aud')   IS NULL EXEC (N'CREATE SCHEMA aud');    -- auditoría
GO

/* ---------- Identidad de la base [5.5] ---------- */
IF OBJECT_ID(N'integ.ConfiguracionLocal') IS NULL
CREATE TABLE integ.ConfiguracionLocal (
    Id          tinyint  NOT NULL CONSTRAINT PK_ConfiguracionLocal PRIMARY KEY
                                  CONSTRAINT CK_ConfiguracionLocal_Unica CHECK (Id = 1),
    SedeId      tinyint  NOT NULL CONSTRAINT CK_ConfiguracionLocal_Sede CHECK (SedeId = $(SedeId)),
    SedeCodigo  char(3)  NOT NULL CONSTRAINT CK_ConfiguracionLocal_Cod  CHECK (SedeCodigo = '$(SedeCodigo)')
);
IF NOT EXISTS (SELECT 1 FROM integ.ConfiguracionLocal)
    INSERT integ.ConfiguracionLocal (Id, SedeId, SedeCodigo) VALUES (1, $(SedeId), '$(SedeCodigo)');
GO

/* ---------- Copias de catálogos (solo las escribe la integración) ---------- */
IF OBJECT_ID(N'cat.ProductoReplica') IS NULL
CREATE TABLE cat.ProductoReplica (
    ProductoId     int            NOT NULL CONSTRAINT PK_ProductoReplica PRIMARY KEY,
    CategoriaId    int            NOT NULL,                                        -- [5.4]
    Codigo         varchar(30)    NOT NULL CONSTRAINT UQ_ProductoReplica_Codigo UNIQUE,
    Nombre         nvarchar(120)  NOT NULL,
    Activo         bit            NOT NULL CONSTRAINT DF_ProductoReplica_Activo DEFAULT (1),
    ModificadoUTC  datetime2(3)   NOT NULL                                         -- [5.4]
);

IF OBJECT_ID(N'cat.PrecioReplica') IS NULL
CREATE TABLE cat.PrecioReplica (
    PrecioId       int            NOT NULL CONSTRAINT PK_PrecioReplica PRIMARY KEY,
    ProductoId     int            NOT NULL CONSTRAINT FK_PrecioReplica_Producto REFERENCES cat.ProductoReplica (ProductoId),
    Lista          varchar(20)    NOT NULL CONSTRAINT CK_PrecioReplica_Lista CHECK (Lista IN ('Minorista', 'Mayorista')),
    Desde          datetime2(3)   NOT NULL,
    Importe        decimal(14,2)  NOT NULL CONSTRAINT CK_PrecioReplica_Importe CHECK (Importe > 0),
    ModificadoUTC  datetime2(3)   NOT NULL,
    CONSTRAINT UQ_PrecioReplica_Vigencia UNIQUE (ProductoId, Lista, Desde)
);

IF OBJECT_ID(N'cat.ClienteReplica') IS NULL
CREATE TABLE cat.ClienteReplica (
    ClienteId      uniqueidentifier NOT NULL CONSTRAINT PK_ClienteReplica PRIMARY KEY,
    Codigo         varchar(30)    NOT NULL CONSTRAINT UQ_ClienteReplica_Codigo UNIQUE,   -- [5.5]
    Nombre         nvarchar(120)  NOT NULL,
    Tipo           varchar(10)    NOT NULL CONSTRAINT CK_ClienteReplica_Tipo CHECK (Tipo IN ('Minorista', 'Mayorista')),
    Activo         bit            NOT NULL CONSTRAINT DF_ClienteReplica_Activo DEFAULT (1),
    ModificadoUTC  datetime2(3)   NOT NULL
);
GO

/* ---------- Operaciones comerciales ---------- */
IF OBJECT_ID(N'ops.SeqComprobante') IS NULL
    CREATE SEQUENCE ops.SeqComprobante AS int START WITH 1 INCREMENT BY 1 NO CYCLE;   -- [5.5]

IF OBJECT_ID(N'ops.Pedido') IS NULL
CREATE TABLE ops.Pedido (
    PedidoId    uniqueidentifier NOT NULL CONSTRAINT DF_Pedido_Id DEFAULT (NEWSEQUENTIALID())
                                          CONSTRAINT PK_Pedido PRIMARY KEY,
    SedeOrigen  tinyint        NOT NULL CONSTRAINT DF_Pedido_Sede DEFAULT ($(SedeId))
                                        CONSTRAINT CK_Pedido_Sede CHECK (SedeOrigen = $(SedeId)),   -- [5.6]
    ClienteId   uniqueidentifier NOT NULL CONSTRAINT FK_Pedido_Cliente REFERENCES cat.ClienteReplica (ClienteId),
    FechaUTC    datetime2(3)   NOT NULL CONSTRAINT DF_Pedido_Fecha DEFAULT (SYSUTCDATETIME()),
    Estado      varchar(20)    NOT NULL CONSTRAINT DF_Pedido_Estado DEFAULT ('Abierto')
                                        CONSTRAINT CK_Pedido_Estado CHECK (Estado IN ('Abierto', 'Facturado', 'Anulado')),
    Usuario     sysname        NOT NULL CONSTRAINT DF_Pedido_Usuario DEFAULT (USER_NAME())           -- [5.4]
);

IF OBJECT_ID(N'ops.LineaPedido') IS NULL
CREATE TABLE ops.LineaPedido (
    PedidoId    uniqueidentifier NOT NULL CONSTRAINT FK_LineaPedido_Pedido REFERENCES ops.Pedido (PedidoId),
    Renglon     int            NOT NULL,
    ProductoId  int            NOT NULL CONSTRAINT FK_LineaPedido_Producto REFERENCES cat.ProductoReplica (ProductoId),
    Cantidad    int            NOT NULL CONSTRAINT CK_LineaPedido_Cantidad CHECK (Cantidad > 0),
    CONSTRAINT PK_LineaPedido PRIMARY KEY (PedidoId, Renglon)
);

IF OBJECT_ID(N'ops.Venta') IS NULL
CREATE TABLE ops.Venta (
    VentaId            uniqueidentifier NOT NULL CONSTRAINT DF_Venta_Id DEFAULT (NEWSEQUENTIALID())
                                                 CONSTRAINT PK_Venta PRIMARY KEY,
    NumeroComprobante  varchar(12)   NOT NULL,                                                       -- [5.5]
    PedidoId           uniqueidentifier NULL CONSTRAINT FK_Venta_Pedido REFERENCES ops.Pedido (PedidoId),
    ClienteId          uniqueidentifier NOT NULL CONSTRAINT FK_Venta_Cliente REFERENCES cat.ClienteReplica (ClienteId),
    SedeOrigen         tinyint       NOT NULL CONSTRAINT DF_Venta_Sede DEFAULT ($(SedeId))
                                              CONSTRAINT CK_Venta_Sede CHECK (SedeOrigen = $(SedeId)),       -- [5.6]
    FechaUTC           datetime2(3)  NOT NULL CONSTRAINT DF_Venta_Fecha DEFAULT (SYSUTCDATETIME()),
    Cajero             sysname       NOT NULL CONSTRAINT DF_Venta_Cajero DEFAULT (USER_NAME()),
    Tipo               varchar(10)   NOT NULL CONSTRAINT CK_Venta_Tipo CHECK (Tipo IN ('Contado', 'Credito')),
    Total              decimal(14,2) NOT NULL CONSTRAINT CK_Venta_Total CHECK (Total >= 0),
    CONSTRAINT UQ_Venta_Comprobante UNIQUE (SedeOrigen, NumeroComprobante)
);

IF OBJECT_ID(N'ops.LineaVenta') IS NULL
CREATE TABLE ops.LineaVenta (
    LineaId        uniqueidentifier NOT NULL CONSTRAINT DF_LineaVenta_Id DEFAULT (NEWSEQUENTIALID())
                                             CONSTRAINT PK_LineaVenta PRIMARY KEY,
    VentaId        uniqueidentifier NOT NULL CONSTRAINT FK_LineaVenta_Venta REFERENCES ops.Venta (VentaId),
    Renglon        int            NOT NULL,
    ProductoId     int            NOT NULL CONSTRAINT FK_LineaVenta_Producto REFERENCES cat.ProductoReplica (ProductoId),
    Cantidad       int            NOT NULL CONSTRAINT CK_LineaVenta_Cantidad CHECK (Cantidad > 0),
    PrecioCobrado  decimal(14,2)  NOT NULL CONSTRAINT CK_LineaVenta_Precio CHECK (PrecioCobrado >= 0),
    CONSTRAINT UQ_LineaVenta_Renglon UNIQUE (VentaId, Renglon)
);

IF OBJECT_ID(N'ops.CuentaCobrar') IS NULL
CREATE TABLE ops.CuentaCobrar (
    VentaId         uniqueidentifier NOT NULL CONSTRAINT PK_CuentaCobrar PRIMARY KEY
                                              CONSTRAINT FK_CuentaCobrar_Venta REFERENCES ops.Venta (VentaId),
    Vencimiento     date           NOT NULL,
    ImporteInicial  decimal(14,2)  NOT NULL CONSTRAINT CK_CuentaCobrar_Importe CHECK (ImporteInicial > 0)
);

IF OBJECT_ID(N'ops.Abono') IS NULL
CREATE TABLE ops.Abono (
    AbonoId   uniqueidentifier NOT NULL CONSTRAINT DF_Abono_Id DEFAULT (NEWSEQUENTIALID())
                                        CONSTRAINT PK_Abono PRIMARY KEY,
    VentaId   uniqueidentifier NOT NULL CONSTRAINT FK_Abono_CuentaCobrar REFERENCES ops.CuentaCobrar (VentaId),
    Importe   decimal(14,2)  NOT NULL CONSTRAINT CK_Abono_Importe CHECK (Importe > 0),
    FechaUTC  datetime2(3)   NOT NULL CONSTRAINT DF_Abono_Fecha DEFAULT (SYSUTCDATETIME()),
    Usuario   sysname        NOT NULL CONSTRAINT DF_Abono_Usuario DEFAULT (USER_NAME())
);

IF OBJECT_ID(N'ops.Devolucion') IS NULL
CREATE TABLE ops.Devolucion (
    DevolucionId      uniqueidentifier NOT NULL CONSTRAINT DF_Devolucion_Id DEFAULT (NEWSEQUENTIALID())
                                                CONSTRAINT PK_Devolucion PRIMARY KEY,
    LineaId           uniqueidentifier NOT NULL CONSTRAINT FK_Devolucion_Linea REFERENCES ops.LineaVenta (LineaId),
    Cantidad          int            NOT NULL CONSTRAINT CK_Devolucion_Cantidad CHECK (Cantidad > 0),
    EstadoInspeccion  varchar(20)    NOT NULL CONSTRAINT DF_Devolucion_Estado DEFAULT ('Pendiente')
                                              CONSTRAINT CK_Devolucion_Estado CHECK (EstadoInspeccion IN ('Pendiente', 'Apta', 'Danada')),
    AutorizadoPor     sysname        NULL,
    Motivo            nvarchar(200)  NOT NULL,
    FechaUTC          datetime2(3)   NOT NULL CONSTRAINT DF_Devolucion_Fecha DEFAULT (SYSUTCDATETIME())
);
GO

/* ---------- Inventario y traslados ---------- */
IF OBJECT_ID(N'ops.Existencia') IS NULL
CREATE TABLE ops.Existencia (
    ProductoId      int           NOT NULL CONSTRAINT PK_Existencia PRIMARY KEY
                                           CONSTRAINT FK_Existencia_Producto REFERENCES cat.ProductoReplica (ProductoId),
    Disponible      int           NOT NULL CONSTRAINT CK_Existencia_Disponible CHECK (Disponible >= 0),   -- [5.6]
    ActualizadoUTC  datetime2(3)  NOT NULL CONSTRAINT DF_Existencia_Fecha DEFAULT (SYSUTCDATETIME())
);

IF OBJECT_ID(N'ops.TrasladoLocal') IS NULL
CREATE TABLE ops.TrasladoLocal (
    TrasladoId         uniqueidentifier NOT NULL CONSTRAINT PK_TrasladoLocal PRIMARY KEY,   -- mismo Id que corporativo
    Estado             varchar(20)   NOT NULL CONSTRAINT CK_TrasladoLocal_Estado
                       CHECK (Estado IN ('Solicitado', 'Despachado', 'Recibido', 'RecibidoParcial', 'Cerrado', 'Anulado')),
    SolicitadoPor      sysname       NULL,
    RecibidoPor        sysname       NULL,
    FechaDespachoUTC   datetime2(3)  NULL,
    FechaRecepcionUTC  datetime2(3)  NULL
);

IF OBJECT_ID(N'ops.LineaTrasladoLocal') IS NULL
CREATE TABLE ops.LineaTrasladoLocal (
    TrasladoId  uniqueidentifier NOT NULL CONSTRAINT FK_LineaTrasladoLocal_Traslado REFERENCES ops.TrasladoLocal (TrasladoId),
    ProductoId  int  NOT NULL CONSTRAINT FK_LineaTrasladoLocal_Producto REFERENCES cat.ProductoReplica (ProductoId),
    Solicitado  int  NOT NULL CONSTRAINT CK_LineaTrasladoLocal_Solicitado CHECK (Solicitado >= 0),
    Despachado  int  NOT NULL CONSTRAINT CK_LineaTrasladoLocal_Despachado CHECK (Despachado >= 0),
    Recibido    int  NULL,
    CONSTRAINT PK_LineaTrasladoLocal PRIMARY KEY (TrasladoId, ProductoId),
    CONSTRAINT CK_LineaTrasladoLocal_Recibido CHECK (Recibido IS NULL OR Recibido BETWEEN 0 AND Despachado)  -- [5.6]
);

IF OBJECT_ID(N'ops.Movimiento') IS NULL
CREATE TABLE ops.Movimiento (
    MovimientoId     uniqueidentifier NOT NULL CONSTRAINT DF_Movimiento_Id DEFAULT (NEWSEQUENTIALID())
                                               CONSTRAINT PK_Movimiento PRIMARY KEY,
    ProductoId       int            NOT NULL CONSTRAINT FK_Movimiento_Producto REFERENCES cat.ProductoReplica (ProductoId),
    OperacionOrigen  uniqueidentifier NOT NULL,
    TipoOperacion    varchar(20)    NOT NULL CONSTRAINT CK_Movimiento_Tipo
                     CHECK (TipoOperacion IN ('Venta', 'Recepcion', 'Devolucion', 'Ajuste')),
    Variacion        int            NOT NULL CONSTRAINT CK_Movimiento_Variacion CHECK (Variacion <> 0),
    FechaUTC         datetime2(3)   NOT NULL CONSTRAINT DF_Movimiento_Fecha DEFAULT (SYSUTCDATETIME()),
    Usuario          sysname        NOT NULL CONSTRAINT DF_Movimiento_Usuario DEFAULT (USER_NAME()),
    Motivo           nvarchar(120)  NULL
);
GO

/* ---------- Integración ---------- */
IF OBJECT_ID(N'integ.EventoPendiente') IS NULL
CREATE TABLE integ.EventoPendiente (
    EventoId       uniqueidentifier NOT NULL CONSTRAINT DF_EventoPendiente_Id DEFAULT (NEWSEQUENTIALID())
                                             CONSTRAINT PK_EventoPendiente PRIMARY KEY,
    OperacionId    uniqueidentifier NOT NULL,
    Tipo           varchar(30)    NOT NULL CONSTRAINT CK_EventoPendiente_Tipo
                   CHECK (Tipo IN ('Venta', 'Pedido', 'Abono', 'Devolucion', 'RecepcionTraslado', 'AjusteInventario', 'Cliente')),
    Contenido      nvarchar(max)  NOT NULL CONSTRAINT CK_EventoPendiente_Json CHECK (ISJSON(Contenido) = 1),
    CreadoUTC      datetime2(3)   NOT NULL CONSTRAINT DF_EventoPendiente_Creado DEFAULT (SYSUTCDATETIME()),
    ConfirmadoUTC  datetime2(3)   NULL,
    CONSTRAINT UQ_EventoPendiente_Operacion UNIQUE (OperacionId, Tipo)                                  -- [5.7]
);

-- v1.1: la sucursal también registra clientes (aviso 'Cliente'). Actualiza bases ya creadas.
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = N'CK_EventoPendiente_Tipo' AND definition LIKE N'%Cliente%')
BEGIN
    ALTER TABLE integ.EventoPendiente DROP CONSTRAINT CK_EventoPendiente_Tipo;
    ALTER TABLE integ.EventoPendiente ADD CONSTRAINT CK_EventoPendiente_Tipo
        CHECK (Tipo IN ('Venta', 'Pedido', 'Abono', 'Devolucion', 'RecepcionTraslado', 'AjusteInventario', 'Cliente'));
END

-- Código de los clientes registrados en esta sucursal: NOR-C-000001 (no choca con CLI-000001 de corporativo)
IF OBJECT_ID(N'ops.SeqCliente') IS NULL
    CREATE SEQUENCE ops.SeqCliente AS int START WITH 1 INCREMENT BY 1 NO CYCLE;

IF OBJECT_ID(N'integ.CatalogoAplicado') IS NULL
CREATE TABLE integ.CatalogoAplicado (
    LoteId       int           NOT NULL CONSTRAINT PK_CatalogoAplicado PRIMARY KEY,
    AplicadoUTC  datetime2(3)  NOT NULL CONSTRAINT DF_CatalogoAplicado_Fecha DEFAULT (SYSUTCDATETIME()),
    Filas        int           NOT NULL,
    Resultado    varchar(10)   NOT NULL CONSTRAINT CK_CatalogoAplicado_Resultado CHECK (Resultado IN ('OK', 'Error'))
);
GO

/* ---------- Seguridad de la aplicación (copia de solo lectura) y auditoría ---------- */
IF OBJECT_ID(N'seg.UsuarioAppReplica') IS NULL
CREATE TABLE seg.UsuarioAppReplica (
    Usuario        sysname        NOT NULL CONSTRAINT PK_UsuarioAppReplica PRIMARY KEY,
    NombreCompleto nvarchar(120)  NOT NULL,
    HashClave      varchar(100)   NOT NULL,      -- hash bcrypt; nunca la contraseña
    Rol            sysname        NOT NULL,
    SedeId         tinyint        NOT NULL,
    Activo         bit            NOT NULL,
    ModificadoUTC  datetime2(3)   NOT NULL
);

IF OBJECT_ID(N'aud.Operacion') IS NULL
CREATE TABLE aud.Operacion (
    AuditoriaId     bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_AudOperacion PRIMARY KEY,
    OperacionId     uniqueidentifier NULL,
    Tipo            varchar(30)    NOT NULL,
    Objeto          sysname        NOT NULL,
    Empleado        sysname        NOT NULL CONSTRAINT DF_AudOperacion_Empleado DEFAULT (USER_NAME()),
    CuentaConexion  sysname        NOT NULL CONSTRAINT DF_AudOperacion_Cuenta   DEFAULT (ORIGINAL_LOGIN()),
    SedeId          tinyint        NOT NULL CONSTRAINT DF_AudOperacion_Sede     DEFAULT ($(SedeId)),
    FechaUTC        datetime2(3)   NOT NULL CONSTRAINT DF_AudOperacion_Fecha    DEFAULT (SYSUTCDATETIME()),
    IpOrigen        varchar(45)    NULL,
    Resultado       nvarchar(200)  NOT NULL
);
GO

/* ---------- Índices de búsqueda (sección 5.8) ---------- */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Movimiento_Producto_Fecha')
    CREATE INDEX IX_Movimiento_Producto_Fecha ON ops.Movimiento (ProductoId, FechaUTC);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Abono_Venta_Fecha')
    CREATE INDEX IX_Abono_Venta_Fecha ON ops.Abono (VentaId, FechaUTC);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Venta_Fecha')
    CREATE INDEX IX_Venta_Fecha ON ops.Venta (FechaUTC) INCLUDE (Total, Tipo);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_EventoPendiente_Pendientes')
    CREATE INDEX IX_EventoPendiente_Pendientes ON integ.EventoPendiente (CreadoUTC, EventoId)
    WHERE ConfirmadoUTC IS NULL;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_PrecioReplica_Vigente')
    CREATE INDEX IX_PrecioReplica_Vigente ON cat.PrecioReplica (ProductoId, Lista, Desde DESC) INCLUDE (Importe);
GO

-- Verificación
SELECT s.name AS Esquema, t.name AS Tabla,
       (SELECT COUNT(*) FROM sys.check_constraints c WHERE c.parent_object_id = t.object_id) AS Checks,
       (SELECT COUNT(*) FROM sys.foreign_keys f WHERE f.parent_object_id = t.object_id) AS FKs
FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
ORDER BY s.name, t.name;
