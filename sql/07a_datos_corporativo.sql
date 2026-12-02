/* =====================================================================
   NexoGest · 07a_datos_corporativo.sql
   Datos de prueba de Nexo_Corporativa (en la instancia CORP):
     catálogo (2 categorías, 8 productos, precios minorista y mayorista),
     2 proveedores, 5 clientes (incluido el genérico CLI-000000),
     usuarios de la aplicación, entrada inicial al almacén y traslados
     iniciales DESPACHADOS a las cuatro sucursales.
   El ejemplo del Word queda listo para la defensa: Norte NO recibe escobas
   (P01) en la carga inicial; la demostración despacha 10.

   Usuarios de la aplicación: todos reciben la misma contraseña de prueba.
   La contraseña NO está en este archivo ni en el repositorio: el script
   recibe solo su hash bcrypt, generado con herramientas/generar_hash.py
   (pide la contraseña sin mostrarla). La base guarda solo el hash.

   Orden de carga: 07a (CORP) -> 07b x4 (SUC) -> 07c (CORP).
   Modo      : SQLCMD · Variables:
     ConfirmarBorrado  SI (borra los datos actuales)
     HashClavePrueba   hash bcrypt ($2a$/$2b$, 60 caracteres)
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [Nexo_Corporativa];
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF '$(ConfirmarBorrado)' <> 'SI'
    THROW 50500, N'Este script BORRA los datos de Nexo_Corporativa. Ejecutar con ConfirmarBorrado=SI.', 1;

/* ---------- 0. Vaciar datos (la estructura y la seguridad se conservan) ---------- */
DELETE aud.Operacion;            DELETE integ.EventoAplicado;     DELETE integ.EventoRecibido;
DELETE integ.BitacoraIntegracion; DELETE integ.LoteCatalogo;      DELETE cons.SaldoPorSede;
DELETE cons.AbonoConsolidado;    DELETE cons.DevolucionConsolidada; DELETE cons.DetalleConsolidado;
DELETE cons.VentaConsolidada;    DELETE alm.MovimientoAlmacen;    DELETE alm.LineaTraslado;
DELETE alm.Traslado;             DELETE alm.ExistenciaAlmacen;    DELETE alm.LineaEntrada;
DELETE alm.EntradaProveedor;     DELETE seg.UsuarioApp;           DELETE cat.Precio;
DELETE cat.Producto;             DELETE cat.Cliente;              DELETE cat.Proveedor;
DELETE cat.Categoria;
-- Reiniciar contadores solo en tablas que ya se usaron (en una tabla nueva, RESEED 0 daría Id 0)
DECLARE @t sysname, @rs nvarchar(300);
DECLARE r CURSOR LOCAL FAST_FORWARD FOR
    SELECT QUOTENAME(OBJECT_SCHEMA_NAME(object_id)) + N'.' + QUOTENAME(OBJECT_NAME(object_id))
    FROM sys.identity_columns
    WHERE last_value IS NOT NULL
      AND object_id IN (OBJECT_ID(N'cat.Categoria'), OBJECT_ID(N'cat.Producto'), OBJECT_ID(N'cat.Precio'),
                        OBJECT_ID(N'cat.Proveedor'), OBJECT_ID(N'integ.BitacoraIntegracion'),
                        OBJECT_ID(N'integ.LoteCatalogo'), OBJECT_ID(N'aud.Operacion'));
OPEN r; FETCH NEXT FROM r INTO @t;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @rs = N'DBCC CHECKIDENT (''' + @t + N''', RESEED, 0) WITH NO_INFOMSGS;';
    EXEC (@rs);
    FETCH NEXT FROM r INTO @t;
END
CLOSE r; DEALLOCATE r;
ALTER SEQUENCE cat.SeqCliente RESTART WITH 1;

/* ---------- 1. Catálogo ---------- */
INSERT cat.Categoria (Nombre) VALUES (N'Limpieza'), (N'Uso diario');
INSERT cat.Proveedor (Nombre) VALUES (N'Químicos del Pacífico (ficticio)'), (N'Distribuidora Hogar Centroamericana (ficticio)');

DECLARE @Limp int = (SELECT CategoriaId FROM cat.Categoria WHERE Nombre = N'Limpieza'),
        @Uso  int = (SELECT CategoriaId FROM cat.Categoria WHERE Nombre = N'Uso diario');
INSERT cat.Producto (CategoriaId, Codigo, Nombre) VALUES
    (@Limp, 'P01', N'Escoba de cerdas plásticas'),
    (@Limp, 'P02', N'Trapeador de algodón'),
    (@Limp, 'P03', N'Detergente en polvo 1 kg'),
    (@Limp, 'P04', N'Cloro 1 litro'),
    (@Limp, 'P05', N'Desinfectante multiusos 1 litro'),
    (@Uso,  'P06', N'Papel higiénico paquete de 4'),
    (@Uso,  'P07', N'Jabón de baño 3 unidades'),
    (@Uso,  'P08', N'Esponja para trastes paquete de 3');

DECLARE @Desde datetime2(3) = DATEADD(DAY, -1, SYSUTCDATETIME());
INSERT cat.Precio (ProductoId, Lista, Desde, Importe)
SELECT p.ProductoId, l.Lista, @Desde, CAST(ROUND(v.Base * l.Factor, 2) AS decimal(14,2))
FROM cat.Producto AS p
JOIN (VALUES ('P01', 250.00), ('P02', 180.00), ('P03', 95.00), ('P04', 45.00),
             ('P05', 120.00), ('P06', 85.00), ('P07', 110.00), ('P08', 60.00)) AS v(Codigo, Base) ON v.Codigo = p.Codigo
CROSS JOIN (VALUES ('Minorista', 1.00), ('Mayorista', 0.80)) AS l(Lista, Factor);

/* ---------- 2. Clientes con código corporativo único ---------- */
INSERT cat.Cliente (Codigo, Nombre, Tipo) VALUES ('CLI-000000', N'Consumidor final', 'Minorista');
DECLARE @id uniqueidentifier;
SET @id = NULL; EXEC cat.usp_GuardarCliente @ClienteId = @id OUTPUT, @Nombre = N'Comercial El Progreso (ficticio)',     @Tipo = 'Mayorista';
SET @id = NULL; EXEC cat.usp_GuardarCliente @ClienteId = @id OUTPUT, @Nombre = N'Hotel Brisas del Lago (ficticio)',     @Tipo = 'Mayorista';
SET @id = NULL; EXEC cat.usp_GuardarCliente @ClienteId = @id OUTPUT, @Nombre = N'Pulpería Doña Rosa (ficticio)',        @Tipo = 'Minorista';
SET @id = NULL; EXEC cat.usp_GuardarCliente @ClienteId = @id OUTPUT, @Nombre = N'Bazar San José (ficticio)',            @Tipo = 'Minorista';

/* ---------- 3. Usuarios de la aplicación ---------- */
-- El nombre coincide con el usuario de base de datos (04b/04c): el backend hace EXECUTE AS USER con él.
DECLARE @h varchar(100) = '$(HashClavePrueba)';
IF @h NOT LIKE '$2[ab]$%' OR LEN(@h) <> 60
    THROW 50501, N'HashClavePrueba no parece un hash bcrypt válido (generarlo con herramientas/generar_hash.py).', 1;
INSERT seg.UsuarioApp (Usuario, NombreCompleto, HashClave, Rol, SedeId)
SELECT u.Usuario, u.Nombre, @h, u.Rol, u.SedeId
FROM (VALUES
    (N'vend.central01', N'Vendedor de Central',            'rol_vendedor',          1),
    (N'caja.central01', N'Cajero de Central',              'rol_cajero',            1),
    (N'inv.central',    N'Encargado de inventario Central', 'rol_inventario',       1),
    (N'gs.central',     N'Gerente de Central',             'rol_gerente_sucursal',  1),
    (N'vend.norte01',   N'Vendedor de Norte',              'rol_vendedor',          2),
    (N'caja.norte01',   N'Cajero de Norte',                'rol_cajero',            2),
    (N'inv.norte',      N'Encargado de inventario Norte',  'rol_inventario',        2),
    (N'gs.norte',       N'Gerente de Norte',               'rol_gerente_sucursal',  2),
    (N'cxc.norte',      N'Cuentas por cobrar Norte',       'rol_cxc',               2),
    (N'vend.sur01',     N'Vendedor de Sur',                'rol_vendedor',          3),
    (N'inv.sur',        N'Encargado de inventario Sur',    'rol_inventario',        3),
    (N'gs.sur',         N'Gerente de Sur',                 'rol_gerente_sucursal',  3),
    (N'vend.este01',    N'Vendedor de Este',               'rol_vendedor',          4),
    (N'inv.este',       N'Encargado de inventario Este',   'rol_inventario',        4),
    (N'gs.este',        N'Gerente de Este',                'rol_gerente_sucursal',  4),
    (N'alm.central',    N'Encargado del Almacén Central',  'rol_almacen',           8),
    (N'com.admin',      N'Administración comercial',       'rol_admin_comercial',   9),
    (N'gg.direccion',   N'Gerente general',                'rol_gerente_general',   9),
    (N'aud.general',    N'Auditor',                        'rol_auditor',           9)
) AS u(Usuario, Nombre, Rol, SedeId);

/* ---------- 4. Entrada inicial al almacén: 300 de cada producto ---------- */
DECLARE @J nvarchar(max) = (SELECT ProductoId, 300 AS Cantidad FROM cat.Producto FOR JSON PATH);
DECLARE @Prov int = (SELECT MIN(ProveedorId) FROM cat.Proveedor);
EXECUTE AS USER = 'alm.central';
    EXEC alm.usp_RegistrarEntrada @ProveedorId = @Prov, @Lineas = @J;
REVERT;

/* ---------- 5. Traslados iniciales: 20 de cada producto a cada sucursal (Norte sin escobas) ---------- */
DECLARE @s tinyint = 1, @Tr uniqueidentifier;
WHILE @s <= 4
BEGIN
    SET @J = (SELECT ProductoId, 20 AS Cantidad FROM cat.Producto
              WHERE NOT (Codigo = 'P01' AND @s = 2) FOR JSON PATH);
    SET @Tr = NULL;
    EXECUTE AS USER = 'alm.central';
        EXEC alm.usp_CrearTraslado @DestinoId = @s, @Lineas = @J, @TrasladoId = @Tr OUTPUT;
        EXEC alm.usp_Despachar @TrasladoId = @Tr;
    REVERT;
    SET @s += 1;
END

-- Resumen
SELECT N'Productos' AS Dato, COUNT(*) AS Cantidad FROM cat.Producto
UNION ALL SELECT N'Precios', COUNT(*) FROM cat.Precio
UNION ALL SELECT N'Clientes', COUNT(*) FROM cat.Cliente
UNION ALL SELECT N'Usuarios de la app', COUNT(*) FROM seg.UsuarioApp
UNION ALL SELECT N'Traslados despachados', COUNT(*) FROM alm.Traslado WHERE Estado = 'Despachado'
UNION ALL SELECT N'Escobas en el almacén', SUM(Disponible) FROM alm.ExistenciaAlmacen e JOIN cat.Producto p ON p.ProductoId = e.ProductoId WHERE p.Codigo = 'P01';
