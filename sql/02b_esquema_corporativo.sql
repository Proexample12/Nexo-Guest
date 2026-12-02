/* =====================================================================
   NexoGest · 02b_esquema_corporativo.sql
   Esquemas, tablas, restricciones e índices de Nexo_Corporativa,
   distribuidos por grupo de archivos (inciso 9):
     FG_MAESTROS    -> cat.*, seg.*
     FG_OPERACIONES -> alm.*, cons.*, integ.*, aud.*  (grupo por defecto)
     FG_INDICES     -> índices no agrupados
   Dónde : instancia CORP (Azure) o instancia de desarrollo (local)
   Modelo: nombres del Word (figura 2 y anexo Corporativo 1–3) con las
           adiciones del inciso 5 marcadas como [5.x].
   Idempotente: crea solo lo que falta.
   Versión: 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [Nexo_Corporativa];
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;          -- requeridos por índices filtrados y vistas
SET QUOTED_IDENTIFIER ON;
IF SCHEMA_ID(N'cat')   IS NULL EXEC (N'CREATE SCHEMA cat');    -- catálogos maestros
IF SCHEMA_ID(N'alm')   IS NULL EXEC (N'CREATE SCHEMA alm');    -- almacén central
IF SCHEMA_ID(N'cons')  IS NULL EXEC (N'CREATE SCHEMA cons');   -- datos consolidados
IF SCHEMA_ID(N'integ') IS NULL EXEC (N'CREATE SCHEMA integ');  -- integración
IF SCHEMA_ID(N'seg')   IS NULL EXEC (N'CREATE SCHEMA seg');    -- seguridad de la app
IF SCHEMA_ID(N'aud')   IS NULL EXEC (N'CREATE SCHEMA aud');    -- auditoría
IF SCHEMA_ID(N'rpt')   IS NULL EXEC (N'CREATE SCHEMA rpt');    -- vistas de reportes (script 03)
GO

/* ================= FG_MAESTROS: catálogos ================= */
IF OBJECT_ID(N'cat.Sede') IS NULL
CREATE TABLE cat.Sede (
    SedeId  tinyint       NOT NULL CONSTRAINT PK_Sede PRIMARY KEY,
    Codigo  char(3)       NOT NULL CONSTRAINT UQ_Sede_Codigo UNIQUE,
    Nombre  nvarchar(60)  NOT NULL,
    Tipo    varchar(15)   NOT NULL CONSTRAINT CK_Sede_Tipo CHECK (Tipo IN ('Sucursal', 'Almacen', 'Corporativo'))
) ON [FG_MAESTROS];

IF NOT EXISTS (SELECT 1 FROM cat.Sede)
    INSERT cat.Sede (SedeId, Codigo, Nombre, Tipo) VALUES
        (1, 'CEN', N'Sucursal Central', 'Sucursal'),
        (2, 'NOR', N'Sucursal Norte',   'Sucursal'),
        (3, 'SUR', N'Sucursal Sur',     'Sucursal'),
        (4, 'EST', N'Sucursal Este',    'Sucursal'),
        (8, 'ALM', N'Almacén Central',  'Almacen'),
        (9, 'COR', N'Dirección Corporativa', 'Corporativo');

IF OBJECT_ID(N'cat.Categoria') IS NULL
CREATE TABLE cat.Categoria (
    CategoriaId    int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Categoria PRIMARY KEY,
    Nombre         nvarchar(60)  NOT NULL CONSTRAINT UQ_Categoria_Nombre UNIQUE,
    ModificadoUTC  datetime2(3)  NOT NULL CONSTRAINT DF_Categoria_Mod DEFAULT (SYSUTCDATETIME())
) ON [FG_MAESTROS];

IF OBJECT_ID(N'cat.Producto') IS NULL
CREATE TABLE cat.Producto (
    ProductoId     int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Producto PRIMARY KEY,
    CategoriaId    int            NOT NULL CONSTRAINT FK_Producto_Categoria REFERENCES cat.Categoria (CategoriaId),
    Codigo         varchar(30)    NOT NULL CONSTRAINT UQ_Producto_Codigo UNIQUE,
    Nombre         nvarchar(120)  NOT NULL,
    Activo         bit            NOT NULL CONSTRAINT DF_Producto_Activo DEFAULT (1),
    ModificadoUTC  datetime2(3)   NOT NULL CONSTRAINT DF_Producto_Mod DEFAULT (SYSUTCDATETIME())   -- [5.4]
) ON [FG_MAESTROS];

IF OBJECT_ID(N'cat.Precio') IS NULL
CREATE TABLE cat.Precio (                                 -- equivale a ListaPrecio
    PrecioId       int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Precio PRIMARY KEY,
    ProductoId     int            NOT NULL CONSTRAINT FK_Precio_Producto REFERENCES cat.Producto (ProductoId),
    Lista          varchar(20)    NOT NULL CONSTRAINT CK_Precio_Lista CHECK (Lista IN ('Minorista', 'Mayorista')),
    Desde          datetime2(3)   NOT NULL,
    Importe        decimal(14,2)  NOT NULL CONSTRAINT CK_Precio_Importe CHECK (Importe > 0),
    ModificadoUTC  datetime2(3)   NOT NULL CONSTRAINT DF_Precio_Mod DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT UQ_Precio_Vigencia UNIQUE (ProductoId, Lista, Desde)
) ON [FG_MAESTROS];

IF OBJECT_ID(N'cat.Cliente') IS NULL
CREATE TABLE cat.Cliente (
    ClienteId      uniqueidentifier NOT NULL CONSTRAINT DF_Cliente_Id DEFAULT (NEWSEQUENTIALID())
                                             CONSTRAINT PK_Cliente PRIMARY KEY,
    Codigo         varchar(30)    NOT NULL CONSTRAINT UQ_Cliente_Codigo UNIQUE,
    Nombre         nvarchar(120)  NOT NULL,
    Tipo           varchar(10)    NOT NULL CONSTRAINT CK_Cliente_Tipo CHECK (Tipo IN ('Minorista', 'Mayorista')),
    Activo         bit            NOT NULL CONSTRAINT DF_Cliente_Activo DEFAULT (1),
    ModificadoUTC  datetime2(3)   NOT NULL CONSTRAINT DF_Cliente_Mod DEFAULT (SYSUTCDATETIME())
) ON [FG_MAESTROS];

IF OBJECT_ID(N'cat.Proveedor') IS NULL
CREATE TABLE cat.Proveedor (
    ProveedorId    int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Proveedor PRIMARY KEY,
    Nombre         nvarchar(120)  NOT NULL CONSTRAINT UQ_Proveedor_Nombre UNIQUE,
    ModificadoUTC  datetime2(3)   NOT NULL CONSTRAINT DF_Proveedor_Mod DEFAULT (SYSUTCDATETIME())
) ON [FG_MAESTROS];
GO

/* ================= FG_MAESTROS: seguridad de la app ================= */
IF OBJECT_ID(N'seg.UsuarioApp') IS NULL
CREATE TABLE seg.UsuarioApp (
    Usuario        sysname        NOT NULL CONSTRAINT PK_UsuarioApp PRIMARY KEY,
    NombreCompleto nvarchar(120)  NOT NULL,
    HashClave      varchar(100)   NOT NULL,          -- hash bcrypt; nunca la contraseña
    Rol            sysname        NOT NULL CONSTRAINT CK_UsuarioApp_Rol CHECK (Rol IN
                   ('rol_vendedor', 'rol_cajero', 'rol_inventario', 'rol_gerente_sucursal', 'rol_cxc',
                    'rol_almacen', 'rol_admin_comercial', 'rol_gerente_general', 'rol_auditor')),
    SedeId         tinyint        NOT NULL CONSTRAINT FK_UsuarioApp_Sede REFERENCES cat.Sede (SedeId),
    Activo         bit            NOT NULL CONSTRAINT DF_UsuarioApp_Activo DEFAULT (1),
    ModificadoUTC  datetime2(3)   NOT NULL CONSTRAINT DF_UsuarioApp_Mod DEFAULT (SYSUTCDATETIME())
) ON [FG_MAESTROS];

IF OBJECT_ID(N'seg.UsuarioSede') IS NULL
CREATE TABLE seg.UsuarioSede (                      -- usado por Row-Level Security (inciso 7)
    UsuarioBD  sysname  NOT NULL,
    SedeId     tinyint  NOT NULL CONSTRAINT FK_UsuarioSede_Sede REFERENCES cat.Sede (SedeId),
    CONSTRAINT PK_UsuarioSede PRIMARY KEY (UsuarioBD, SedeId)
) ON [FG_MAESTROS];

IF OBJECT_ID(N'seg.BitacoraPrivilegios') IS NULL
CREATE TABLE seg.BitacoraPrivilegios (
    BitacoraId  bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_BitacoraPrivilegios PRIMARY KEY,
    FechaUTC    datetime2(3)   NOT NULL CONSTRAINT DF_BitacoraPrivilegios_Fecha DEFAULT (SYSUTCDATETIME()),
    Ejecutor    sysname        NOT NULL CONSTRAINT DF_BitacoraPrivilegios_Ejecutor DEFAULT (ORIGINAL_LOGIN()),
    Accion      varchar(20)    NOT NULL CONSTRAINT CK_BitacoraPrivilegios_Accion CHECK (Accion IN ('Alta', 'Baja', 'Cambio')),
    Principal   sysname        NOT NULL,
    Detalle     nvarchar(400)  NOT NULL,
    Motivo      nvarchar(200)  NOT NULL
) ON [FG_MAESTROS];
GO

/* ================= FG_OPERACIONES: almacén ================= */
IF OBJECT_ID(N'alm.EntradaProveedor') IS NULL
CREATE TABLE alm.EntradaProveedor (                       -- equivale a RecepcionProveedor
    EntradaId    uniqueidentifier NOT NULL CONSTRAINT DF_EntradaProveedor_Id DEFAULT (NEWSEQUENTIALID())
                                           CONSTRAINT PK_EntradaProveedor PRIMARY KEY,
    ProveedorId  int           NOT NULL CONSTRAINT FK_EntradaProveedor_Proveedor REFERENCES cat.Proveedor (ProveedorId),
    FechaUTC     datetime2(3)  NOT NULL CONSTRAINT DF_EntradaProveedor_Fecha DEFAULT (SYSUTCDATETIME()),
    Usuario      sysname       NOT NULL CONSTRAINT DF_EntradaProveedor_Usuario DEFAULT (USER_NAME())
);

IF OBJECT_ID(N'alm.LineaEntrada') IS NULL
CREATE TABLE alm.LineaEntrada (
    EntradaId   uniqueidentifier NOT NULL CONSTRAINT FK_LineaEntrada_Entrada REFERENCES alm.EntradaProveedor (EntradaId),
    Renglon     int  NOT NULL,
    ProductoId  int  NOT NULL CONSTRAINT FK_LineaEntrada_Producto REFERENCES cat.Producto (ProductoId),
    Cantidad    int  NOT NULL CONSTRAINT CK_LineaEntrada_Cantidad CHECK (Cantidad > 0),
    CONSTRAINT PK_LineaEntrada PRIMARY KEY (EntradaId, Renglon)
);

IF OBJECT_ID(N'alm.ExistenciaAlmacen') IS NULL
CREATE TABLE alm.ExistenciaAlmacen (
    ProductoId      int           NOT NULL CONSTRAINT PK_ExistenciaAlmacen PRIMARY KEY
                                           CONSTRAINT FK_ExistenciaAlmacen_Producto REFERENCES cat.Producto (ProductoId),
    Disponible      int           NOT NULL CONSTRAINT CK_ExistenciaAlmacen_Disponible CHECK (Disponible >= 0),
    ActualizadoUTC  datetime2(3)  NOT NULL CONSTRAINT DF_ExistenciaAlmacen_Fecha DEFAULT (SYSUTCDATETIME())
);

IF OBJECT_ID(N'alm.MovimientoAlmacen') IS NULL
CREATE TABLE alm.MovimientoAlmacen (                       -- [5.4] nueva
    MovimientoId     uniqueidentifier NOT NULL CONSTRAINT DF_MovimientoAlmacen_Id DEFAULT (NEWSEQUENTIALID())
                                               CONSTRAINT PK_MovimientoAlmacen PRIMARY KEY,
    ProductoId       int            NOT NULL CONSTRAINT FK_MovimientoAlmacen_Producto REFERENCES cat.Producto (ProductoId),
    OperacionOrigen  uniqueidentifier NOT NULL,
    TipoOperacion    varchar(20)    NOT NULL CONSTRAINT CK_MovimientoAlmacen_Tipo CHECK (TipoOperacion IN ('EntradaProveedor', 'Despacho', 'Ajuste')),
    Variacion        int            NOT NULL CONSTRAINT CK_MovimientoAlmacen_Variacion CHECK (Variacion <> 0),
    FechaUTC         datetime2(3)   NOT NULL CONSTRAINT DF_MovimientoAlmacen_Fecha DEFAULT (SYSUTCDATETIME()),
    Usuario          sysname        NOT NULL CONSTRAINT DF_MovimientoAlmacen_Usuario DEFAULT (USER_NAME()),
    Motivo           nvarchar(120)  NULL
);

IF OBJECT_ID(N'alm.Traslado') IS NULL
CREATE TABLE alm.Traslado (                                 -- equivale a Transferencia
    TrasladoId         uniqueidentifier NOT NULL CONSTRAINT DF_Traslado_Id DEFAULT (NEWSEQUENTIALID())
                                                 CONSTRAINT PK_Traslado PRIMARY KEY,
    DestinoId          tinyint       NOT NULL CONSTRAINT FK_Traslado_Sede REFERENCES cat.Sede (SedeId)
                                              CONSTRAINT CK_Traslado_Destino CHECK (DestinoId IN (1, 2, 3, 4)),
    Estado             varchar(20)   NOT NULL CONSTRAINT DF_Traslado_Estado DEFAULT ('Solicitado')
                       CONSTRAINT CK_Traslado_Estado CHECK (Estado IN ('Solicitado', 'Despachado', 'Recibido', 'RecibidoParcial', 'Cerrado', 'Anulado')),
    FechaSolicitudUTC  datetime2(3)  NOT NULL CONSTRAINT DF_Traslado_FechaSol DEFAULT (SYSUTCDATETIME()),
    FechaDespachoUTC   datetime2(3)  NULL,
    DespachadoPor      sysname       NULL
);

IF OBJECT_ID(N'alm.LineaTraslado') IS NULL
CREATE TABLE alm.LineaTraslado (
    TrasladoId          uniqueidentifier NOT NULL CONSTRAINT FK_LineaTraslado_Traslado REFERENCES alm.Traslado (TrasladoId),
    ProductoId          int  NOT NULL CONSTRAINT FK_LineaTraslado_Producto REFERENCES cat.Producto (ProductoId),
    Solicitado          int  NOT NULL CONSTRAINT CK_LineaTraslado_Solicitado CHECK (Solicitado >= 0),
    Despachado          int  NOT NULL CONSTRAINT DF_LineaTraslado_Despachado DEFAULT (0)
                             CONSTRAINT CK_LineaTraslado_Despachado CHECK (Despachado >= 0),
    RecibidoConfirmado  int  NULL,
    CONSTRAINT PK_LineaTraslado PRIMARY KEY (TrasladoId, ProductoId),
    CONSTRAINT CK_LineaTraslado_Recibido CHECK (RecibidoConfirmado IS NULL OR RecibidoConfirmado BETWEEN 0 AND Despachado)
);
GO

/* ================= FG_OPERACIONES: consolidado ================= */
IF OBJECT_ID(N'cons.VentaConsolidada') IS NULL
CREATE TABLE cons.VentaConsolidada (
    VentaId            uniqueidentifier NOT NULL CONSTRAINT PK_VentaConsolidada PRIMARY KEY,   -- mismo Id de la sucursal [5.7]
    SedeId             tinyint       NOT NULL CONSTRAINT FK_VentaConsolidada_Sede REFERENCES cat.Sede (SedeId),
    NumeroComprobante  varchar(12)   NOT NULL,
    ClienteId          uniqueidentifier NOT NULL CONSTRAINT FK_VentaConsolidada_Cliente REFERENCES cat.Cliente (ClienteId),
    FechaUTC           datetime2(3)  NOT NULL,
    Cajero             sysname       NOT NULL,
    Tipo               varchar(10)   NOT NULL CONSTRAINT CK_VentaConsolidada_Tipo CHECK (Tipo IN ('Contado', 'Credito')),
    Total              decimal(14,2) NOT NULL,
    RecibidoUTC        datetime2(3)  NOT NULL CONSTRAINT DF_VentaConsolidada_Recibido DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT UQ_VentaConsolidada_Comprobante UNIQUE (SedeId, NumeroComprobante)
);

IF OBJECT_ID(N'cons.DetalleConsolidado') IS NULL
CREATE TABLE cons.DetalleConsolidado (
    VentaId        uniqueidentifier NOT NULL CONSTRAINT FK_DetalleConsolidado_Venta REFERENCES cons.VentaConsolidada (VentaId),
    Renglon        int            NOT NULL,
    LineaId        uniqueidentifier NOT NULL,
    ProductoId     int            NOT NULL CONSTRAINT FK_DetalleConsolidado_Producto REFERENCES cat.Producto (ProductoId),
    Cantidad       int            NOT NULL CONSTRAINT CK_DetalleConsolidado_Cantidad CHECK (Cantidad > 0),
    PrecioCobrado  decimal(14,2)  NOT NULL,
    CONSTRAINT PK_DetalleConsolidado PRIMARY KEY (VentaId, Renglon)
);

IF OBJECT_ID(N'cons.AbonoConsolidado') IS NULL
CREATE TABLE cons.AbonoConsolidado (                         -- [5.4] nueva
    AbonoId   uniqueidentifier NOT NULL CONSTRAINT PK_AbonoConsolidado PRIMARY KEY,
    VentaId   uniqueidentifier NOT NULL CONSTRAINT FK_AbonoConsolidado_Venta REFERENCES cons.VentaConsolidada (VentaId),
    SedeId    tinyint        NOT NULL CONSTRAINT FK_AbonoConsolidado_Sede REFERENCES cat.Sede (SedeId),
    Importe   decimal(14,2)  NOT NULL CONSTRAINT CK_AbonoConsolidado_Importe CHECK (Importe > 0),
    FechaUTC  datetime2(3)   NOT NULL,
    Usuario   sysname        NOT NULL
);

IF OBJECT_ID(N'cons.DevolucionConsolidada') IS NULL
CREATE TABLE cons.DevolucionConsolidada (                    -- [5.4] nueva
    DevolucionId      uniqueidentifier NOT NULL CONSTRAINT PK_DevolucionConsolidada PRIMARY KEY,
    VentaId           uniqueidentifier NOT NULL CONSTRAINT FK_DevolucionConsolidada_Venta REFERENCES cons.VentaConsolidada (VentaId),
    LineaId           uniqueidentifier NOT NULL,
    SedeId            tinyint        NOT NULL CONSTRAINT FK_DevolucionConsolidada_Sede REFERENCES cat.Sede (SedeId),
    ProductoId        int            NOT NULL CONSTRAINT FK_DevolucionConsolidada_Producto REFERENCES cat.Producto (ProductoId),
    Cantidad          int            NOT NULL CONSTRAINT CK_DevolucionConsolidada_Cantidad CHECK (Cantidad > 0),
    EstadoInspeccion  varchar(20)    NOT NULL,
    FechaUTC          datetime2(3)   NOT NULL
);

IF OBJECT_ID(N'cons.SaldoPorSede') IS NULL
CREATE TABLE cons.SaldoPorSede (                             -- se reemplaza, nunca se descuenta [5.7]
    SedeId          tinyint       NOT NULL CONSTRAINT FK_SaldoPorSede_Sede REFERENCES cat.Sede (SedeId),
    ProductoId      int           NOT NULL CONSTRAINT FK_SaldoPorSede_Producto REFERENCES cat.Producto (ProductoId),
    Disponible      int           NOT NULL CONSTRAINT CK_SaldoPorSede_Disponible CHECK (Disponible >= 0),
    ActualizadoUTC  datetime2(3)  NOT NULL,
    CONSTRAINT PK_SaldoPorSede PRIMARY KEY (SedeId, ProductoId)
);
GO

/* ================= FG_OPERACIONES: integración y auditoría ================= */
IF OBJECT_ID(N'integ.EventoAplicado') IS NULL
CREATE TABLE integ.EventoAplicado (
    EventoId     uniqueidentifier NOT NULL CONSTRAINT PK_EventoAplicado PRIMARY KEY,           -- barrera anti-duplicados [5.7]
    SedeId       tinyint        NOT NULL CONSTRAINT FK_EventoAplicado_Sede REFERENCES cat.Sede (SedeId),
    Tipo         varchar(30)    NOT NULL,
    OperacionId  uniqueidentifier NOT NULL,
    AplicadoUTC  datetime2(3)   NOT NULL CONSTRAINT DF_EventoAplicado_Fecha DEFAULT (SYSUTCDATETIME())
);

IF OBJECT_ID(N'integ.EventoRecibido') IS NULL
CREATE TABLE integ.EventoRecibido (                          -- [5.4] recepción temporal
    EventoId     uniqueidentifier NOT NULL CONSTRAINT PK_EventoRecibido PRIMARY KEY,
    SedeId       tinyint        NOT NULL,
    OperacionId  uniqueidentifier NOT NULL,
    Tipo         varchar(30)    NOT NULL,
    Contenido    nvarchar(max)  NOT NULL,
    CreadoUTC    datetime2(3)   NOT NULL,
    RecibidoUTC  datetime2(3)   NOT NULL CONSTRAINT DF_EventoRecibido_Fecha DEFAULT (SYSUTCDATETIME())
);

IF OBJECT_ID(N'integ.BitacoraIntegracion') IS NULL
CREATE TABLE integ.BitacoraIntegracion (                     -- [5.4] nueva
    CorridaId   bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_BitacoraIntegracion PRIMARY KEY,
    Proceso     varchar(30)    NOT NULL,
    SedeId      tinyint        NULL,
    InicioUTC   datetime2(3)   NOT NULL CONSTRAINT DF_BitacoraIntegracion_Inicio DEFAULT (SYSUTCDATETIME()),
    FinUTC      datetime2(3)   NULL,
    Leidos      int            NOT NULL CONSTRAINT DF_BitacoraIntegracion_Leidos DEFAULT (0),
    Aplicados   int            NOT NULL CONSTRAINT DF_BitacoraIntegracion_Aplicados DEFAULT (0),
    Duplicados  int            NOT NULL CONSTRAINT DF_BitacoraIntegracion_Duplicados DEFAULT (0),
    Resultado   varchar(10)    NOT NULL CONSTRAINT CK_BitacoraIntegracion_Resultado CHECK (Resultado IN ('EnCurso', 'OK', 'Error')),
    Error       nvarchar(2000) NULL
);

IF OBJECT_ID(N'integ.LoteCatalogo') IS NULL
CREATE TABLE integ.LoteCatalogo (                            -- [5.4] control de versiones del catálogo
    LoteId              int IDENTITY(1,1) NOT NULL CONSTRAINT PK_LoteCatalogo PRIMARY KEY,
    CreadoUTC           datetime2(3)   NOT NULL CONSTRAINT DF_LoteCatalogo_Creado DEFAULT (SYSUTCDATETIME()),
    ModificadoHastaUTC  datetime2(3)   NOT NULL,
    Descripcion         nvarchar(200)  NOT NULL
);

IF OBJECT_ID(N'aud.Operacion') IS NULL
CREATE TABLE aud.Operacion (
    AuditoriaId     bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_AudOperacion PRIMARY KEY,
    OperacionId     uniqueidentifier NULL,
    Tipo            varchar(30)    NOT NULL,
    Objeto          sysname        NOT NULL,
    Empleado        sysname        NOT NULL CONSTRAINT DF_AudOperacion_Empleado DEFAULT (USER_NAME()),
    CuentaConexion  sysname        NOT NULL CONSTRAINT DF_AudOperacion_Cuenta   DEFAULT (ORIGINAL_LOGIN()),
    SedeId          tinyint        NULL,
    FechaUTC        datetime2(3)   NOT NULL CONSTRAINT DF_AudOperacion_Fecha    DEFAULT (SYSUTCDATETIME()),
    IpOrigen        varchar(45)    NULL,
    Resultado       nvarchar(200)  NOT NULL
);
GO

/* ================= FG_INDICES: índices no agrupados (sección 5.8) ================= */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_VentaConsolidada_Sede_Fecha')
    CREATE INDEX IX_VentaConsolidada_Sede_Fecha ON cons.VentaConsolidada (SedeId, FechaUTC) INCLUDE (Total) ON [FG_INDICES];
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Precio_Vigente')
    CREATE INDEX IX_Precio_Vigente ON cat.Precio (ProductoId, Lista, Desde DESC) INCLUDE (Importe) ON [FG_INDICES];
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_LineaTraslado_Producto')
    CREATE INDEX IX_LineaTraslado_Producto ON alm.LineaTraslado (ProductoId) INCLUDE (Despachado, RecibidoConfirmado) ON [FG_INDICES];
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_MovimientoAlmacen_Producto_Fecha')
    CREATE INDEX IX_MovimientoAlmacen_Producto_Fecha ON alm.MovimientoAlmacen (ProductoId, FechaUTC) ON [FG_INDICES];
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Traslado_Destino_Estado')
    CREATE INDEX IX_Traslado_Destino_Estado ON alm.Traslado (DestinoId, Estado) ON [FG_INDICES];
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AbonoConsolidado_Venta')
    CREATE INDEX IX_AbonoConsolidado_Venta ON cons.AbonoConsolidado (VentaId, FechaUTC) ON [FG_INDICES];
GO

-- Verificación: en qué grupo de archivos quedó cada tabla e índice
SELECT s.name AS Esquema, o.name AS Objeto, i.name AS Indice, i.type_desc, ds.name AS GrupoArchivos
FROM sys.indexes i
JOIN sys.objects o ON o.object_id = i.object_id AND o.is_ms_shipped = 0 AND o.type = 'U'
JOIN sys.schemas s ON s.schema_id = o.schema_id
JOIN sys.data_spaces ds ON ds.data_space_id = i.data_space_id
ORDER BY ds.name, s.name, o.name, i.index_id;
