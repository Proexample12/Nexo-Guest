/* =====================================================================
   NexoGest · 05c_distribucion_sucursal.sql
   En UNA base de sucursal: sinónimos hacia corporativo y procedimientos de
   distribución que ejecutará el Job de la instancia de sucursales.
     D1  integ.usp_TraerCatalogo   productos, precios, clientes y usuarios de la app
     D2  integ.usp_TraerDespachos  traslados despachados a esta sede (en tránsito)
   Requiere 05a (LS_NEXO_COR). Se ejecuta cuatro veces.
   Los sinónimos ocultan la ubicación: si esta sede pasara a su propio servidor
   (como en la empresa), solo cambian el servidor vinculado y los sinónimos.

   Modo      : SQLCMD · Variable BaseDatos
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [$(BaseDatos)];
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF SCHEMA_ID(N'corp') IS NULL EXEC (N'CREATE SCHEMA corp');
GO

/* ---------- Sinónimos hacia Nexo_Corporativa (por LS_NEXO_COR) ---------- */
DECLARE @n sysname, @sql nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT v FROM (VALUES
    (N'vCatalogoProducto'), (N'vCatalogoPrecio'), (N'vCatalogoCliente'), (N'vUsuarioApp'),
    (N'vDespachosPendientes'), (N'vExistenciaAlmacen'), (N'vSaldoPorSede')) AS t(v);
OPEN c; FETCH NEXT FROM c INTO @n;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF OBJECT_ID(N'corp.' + @n, N'SN') IS NOT NULL EXEC (N'DROP SYNONYM corp.' + @n);
    SET @sql = N'CREATE SYNONYM corp.' + @n + N' FOR LS_NEXO_COR.Nexo_Corporativa.integ.' + @n + N';';
    EXEC (@sql);
    FETCH NEXT FROM c INTO @n;
END
CLOSE c; DEALLOCATE c;
GO

/* ---------- D1: catálogos ---------- */
CREATE OR ALTER PROCEDURE integ.usp_TraerCatalogo
    @Filas int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Sede tinyint = (SELECT SedeId FROM integ.ConfiguracionLocal);
    DECLARE @dP datetime2(3) = ISNULL((SELECT MAX(ModificadoUTC) FROM cat.ProductoReplica),   '19000101'),
            @dR datetime2(3) = ISNULL((SELECT MAX(ModificadoUTC) FROM cat.PrecioReplica),     '19000101'),
            @dC datetime2(3) = ISNULL((SELECT MAX(ModificadoUTC) FROM cat.ClienteReplica),    '19000101'),
            @dU datetime2(3) = ISNULL((SELECT MAX(ModificadoUTC) FROM seg.UsuarioAppReplica), '19000101');

    -- 1. Leer de corporativo SOLO lo modificado desde la última copia (fuera de la transacción)
    SELECT ProductoId, CategoriaId, Codigo, Nombre, Activo, ModificadoUTC INTO #CatProducto
    FROM corp.vCatalogoProducto WHERE ModificadoUTC >= @dP;
    SELECT PrecioId, ProductoId, Lista, Desde, Importe, ModificadoUTC INTO #CatPrecio
    FROM corp.vCatalogoPrecio WHERE ModificadoUTC >= @dR;
    SELECT ClienteId, Codigo, Nombre, Tipo, Activo, ModificadoUTC INTO #CatCliente
    FROM corp.vCatalogoCliente WHERE ModificadoUTC >= @dC;
    SELECT Usuario, NombreCompleto, HashClave, Rol, SedeId, Activo, ModificadoUTC INTO #CatUsuario
    FROM corp.vUsuarioApp WHERE ModificadoUTC >= @dU AND SedeId = @Sede;

    -- 2. Aplicar en una transacción local (MERGE: repetir no duplica)
    BEGIN TRANSACTION;
        MERGE cat.ProductoReplica AS d USING #CatProducto AS s ON d.ProductoId = s.ProductoId
        WHEN MATCHED THEN UPDATE SET CategoriaId = s.CategoriaId, Codigo = s.Codigo, Nombre = s.Nombre,
                                     Activo = s.Activo, ModificadoUTC = s.ModificadoUTC
        WHEN NOT MATCHED THEN INSERT (ProductoId, CategoriaId, Codigo, Nombre, Activo, ModificadoUTC)
                              VALUES (s.ProductoId, s.CategoriaId, s.Codigo, s.Nombre, s.Activo, s.ModificadoUTC);
        SET @Filas = @@ROWCOUNT;

        MERGE cat.PrecioReplica AS d USING #CatPrecio AS s ON d.PrecioId = s.PrecioId
        WHEN MATCHED THEN UPDATE SET ProductoId = s.ProductoId, Lista = s.Lista, Desde = s.Desde,
                                     Importe = s.Importe, ModificadoUTC = s.ModificadoUTC
        WHEN NOT MATCHED THEN INSERT (PrecioId, ProductoId, Lista, Desde, Importe, ModificadoUTC)
                              VALUES (s.PrecioId, s.ProductoId, s.Lista, s.Desde, s.Importe, s.ModificadoUTC);
        SET @Filas += @@ROWCOUNT;

        MERGE cat.ClienteReplica AS d USING #CatCliente AS s ON d.ClienteId = s.ClienteId
        WHEN MATCHED THEN UPDATE SET Codigo = s.Codigo, Nombre = s.Nombre, Tipo = s.Tipo,
                                     Activo = s.Activo, ModificadoUTC = s.ModificadoUTC
        WHEN NOT MATCHED THEN INSERT (ClienteId, Codigo, Nombre, Tipo, Activo, ModificadoUTC)
                              VALUES (s.ClienteId, s.Codigo, s.Nombre, s.Tipo, s.Activo, s.ModificadoUTC);
        SET @Filas += @@ROWCOUNT;

        MERGE seg.UsuarioAppReplica AS d USING #CatUsuario AS s ON d.Usuario = s.Usuario
        WHEN MATCHED THEN UPDATE SET NombreCompleto = s.NombreCompleto, HashClave = s.HashClave, Rol = s.Rol,
                                     SedeId = s.SedeId, Activo = s.Activo, ModificadoUTC = s.ModificadoUTC
        WHEN NOT MATCHED THEN INSERT (Usuario, NombreCompleto, HashClave, Rol, SedeId, Activo, ModificadoUTC)
                              VALUES (s.Usuario, s.NombreCompleto, s.HashClave, s.Rol, s.SedeId, s.Activo, s.ModificadoUTC);
        SET @Filas += @@ROWCOUNT;

        INSERT integ.CatalogoAplicado (LoteId, Filas, Resultado)
        SELECT ISNULL(MAX(LoteId), 0) + 1, @Filas, 'OK' FROM integ.CatalogoAplicado WITH (UPDLOCK, HOLDLOCK);
    COMMIT TRANSACTION;
END
GO

/* ---------- D2: despachos en tránsito hacia esta sede ---------- */
CREATE OR ALTER PROCEDURE integ.usp_TraerDespachos
    @Nuevos int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Sede tinyint = (SELECT SedeId FROM integ.ConfiguracionLocal);

    SELECT TrasladoId, FechaDespachoUTC, ProductoId, Solicitado, Despachado INTO #Despachos
    FROM corp.vDespachosPendientes WHERE DestinoId = @Sede;

    BEGIN TRANSACTION;
        INSERT ops.TrasladoLocal (TrasladoId, Estado, FechaDespachoUTC)
        SELECT DISTINCT d.TrasladoId, 'Despachado', d.FechaDespachoUTC
        FROM #Despachos AS d
        WHERE NOT EXISTS (SELECT 1 FROM ops.TrasladoLocal AS t WHERE t.TrasladoId = d.TrasladoId);
        SET @Nuevos = @@ROWCOUNT;

        INSERT ops.LineaTrasladoLocal (TrasladoId, ProductoId, Solicitado, Despachado)
        SELECT d.TrasladoId, d.ProductoId, d.Solicitado, d.Despachado
        FROM #Despachos AS d
        WHERE NOT EXISTS (SELECT 1 FROM ops.LineaTrasladoLocal AS l
                          WHERE l.TrasladoId = d.TrasladoId AND l.ProductoId = d.ProductoId);
    COMMIT TRANSACTION;
END
GO

/* ---------- Lo que ejecuta el Job de distribución ---------- */
CREATE OR ALTER PROCEDURE integ.usp_DistribuirSucursal
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @f int, @n int;
    EXEC integ.usp_TraerCatalogo  @Filas  = @f OUTPUT;   -- primero el catálogo: los despachos lo referencian
    EXEC integ.usp_TraerDespachos @Nuevos = @n OUTPUT;
    PRINT CONCAT(DB_NAME(), N': catálogo ', @f, N' filas; traslados nuevos ', @n);
END
GO
PRINT N'05c aplicado en $(BaseDatos)';
