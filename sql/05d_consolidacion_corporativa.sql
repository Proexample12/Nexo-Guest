/* =====================================================================
   NexoGest · 05d_consolidacion_corporativa.sql
   En Nexo_Corporativa: sinónimos hacia cada base de sucursal y procedimientos
   de consolidación que ejecutará el Job de la instancia corporativa.
     C1  leer avisos pendientes -> aplicar una sola vez -> confirmar
     C2  reemplazar SaldoPorSede con la existencia de la sucursal
   Requiere 05b (LS_NEXO_SUC) y 03b (integ.usp_AplicarEventosRecibidos).

   Las lecturas remotas se hacen con SQL dinámico: si el enlace o el login de
   integración fallan, el error se puede capturar y registrar en la bitácora,
   y la corrida de las otras sedes continúa.
   Versión: 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [Nexo_Corporativa];
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF SCHEMA_ID(N'suc') IS NULL EXEC (N'CREATE SCHEMA suc');
GO

/* ---------- Sinónimos por sede (por LS_NEXO_SUC) ---------- */
DECLARE @s sysname, @sql nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT v FROM (VALUES (N'Central'), (N'Norte'), (N'Sur'), (N'Este')) AS t(v);
OPEN c; FETCH NEXT FROM c INTO @s;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N'
IF OBJECT_ID(N''suc.' + @s + N'_EventosPendientes'', N''SN'') IS NOT NULL DROP SYNONYM suc.' + @s + N'_EventosPendientes;
IF OBJECT_ID(N''suc.' + @s + N'_Existencia'', N''SN'')        IS NOT NULL DROP SYNONYM suc.' + @s + N'_Existencia;
IF OBJECT_ID(N''suc.' + @s + N'_ConfirmarEventos'', N''SN'')  IS NOT NULL DROP SYNONYM suc.' + @s + N'_ConfirmarEventos;
CREATE SYNONYM suc.' + @s + N'_EventosPendientes FOR LS_NEXO_SUC.Nexo_' + @s + N'.integ.vEventosPendientes;
CREATE SYNONYM suc.' + @s + N'_Existencia        FOR LS_NEXO_SUC.Nexo_' + @s + N'.integ.vExistencia;
CREATE SYNONYM suc.' + @s + N'_ConfirmarEventos  FOR LS_NEXO_SUC.Nexo_' + @s + N'.integ.usp_ConfirmarEventos;';
    EXEC (@sql);
    FETCH NEXT FROM c INTO @s;
END
CLOSE c; DEALLOCATE c;
GO

/* ---------- C1 + C2 para una sede ---------- */
CREATE OR ALTER PROCEDURE integ.usp_ConsolidarSede
    @SedeId tinyint
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Nombre sysname = CASE @SedeId WHEN 1 THEN N'Central' WHEN 2 THEN N'Norte'
                                           WHEN 3 THEN N'Sur'     WHEN 4 THEN N'Este' END;
    IF @Nombre IS NULL THROW 50310, N'SedeId de sucursal inválido (1 a 4).', 1;

    DECLARE @Corrida bigint, @Ap int = 0, @Du int = 0, @Er int = 0, @UE nvarchar(2000),
            @Lista nvarchar(max), @Conf int, @sql nvarchar(max);
    INSERT integ.BitacoraIntegracion (Proceso, SedeId, Resultado) VALUES ('Consolidacion', @SedeId, 'EnCurso');
    SET @Corrida = SCOPE_IDENTITY();

    CREATE TABLE #ConsPendientes (EventoId uniqueidentifier PRIMARY KEY, SedeId tinyint, OperacionId uniqueidentifier,
                        Tipo varchar(30), Contenido nvarchar(max), CreadoUTC datetime2(3));
    CREATE TABLE #ConsExistencia (ProductoId int PRIMARY KEY, Disponible int, ActualizadoUTC datetime2(3));

    BEGIN TRY
        -- 1. Leer hasta 500 avisos pendientes de la sucursal (lectura remota)
        SET @sql = N'INSERT #ConsPendientes SELECT TOP (500) EventoId, SedeId, OperacionId, Tipo, Contenido, CreadoUTC
                     FROM suc.' + @Nombre + N'_EventosPendientes ORDER BY CreadoUTC;';
        EXEC sys.sp_executesql @sql;

        -- 2. Pasarlos a la recepción local y aplicarlos una sola vez
        INSERT integ.EventoRecibido (EventoId, SedeId, OperacionId, Tipo, Contenido, CreadoUTC)
        SELECT p.EventoId, p.SedeId, p.OperacionId, p.Tipo, p.Contenido, p.CreadoUTC
        FROM #ConsPendientes AS p
        WHERE NOT EXISTS (SELECT 1 FROM integ.EventoRecibido AS r WHERE r.EventoId = p.EventoId);

        EXEC integ.usp_AplicarEventosRecibidos @Aplicados = @Ap OUTPUT, @Duplicados = @Du OUTPUT,
             @Errores = @Er OUTPUT, @UltimoError = @UE OUTPUT;

        -- 3. Confirmar en la sucursal SOLO lo que ya quedó aplicado (nuevo o duplicado)
        SELECT @Lista = '[' + STRING_AGG(CAST('"' + CAST(p.EventoId AS varchar(36)) + '"' AS nvarchar(max)), ',') + ']'
        FROM #ConsPendientes AS p WHERE EXISTS (SELECT 1 FROM integ.EventoAplicado AS a WHERE a.EventoId = p.EventoId);
        IF @Lista IS NOT NULL
        BEGIN
            SET @sql = N'EXEC suc.' + @Nombre + N'_ConfirmarEventos @EventosJson = @L, @Confirmados = @C OUTPUT;';
            EXEC sys.sp_executesql @sql, N'@L nvarchar(max), @C int OUTPUT', @L = @Lista, @C = @Conf OUTPUT;
        END

        -- 4. Saldo por sede: se reemplaza con la existencia informada (nunca se descuenta aquí)
        SET @sql = N'INSERT #ConsExistencia SELECT ProductoId, Disponible, ActualizadoUTC FROM suc.' + @Nombre + N'_Existencia;';
        EXEC sys.sp_executesql @sql;
        MERGE cons.SaldoPorSede AS d
        USING (SELECT @SedeId AS SedeId, ProductoId, Disponible, ActualizadoUTC FROM #ConsExistencia) AS s
           ON d.SedeId = s.SedeId AND d.ProductoId = s.ProductoId
        WHEN MATCHED THEN UPDATE SET Disponible = s.Disponible, ActualizadoUTC = s.ActualizadoUTC
        WHEN NOT MATCHED THEN INSERT (SedeId, ProductoId, Disponible, ActualizadoUTC)
                              VALUES (s.SedeId, s.ProductoId, s.Disponible, s.ActualizadoUTC);

        UPDATE integ.BitacoraIntegracion
        SET FinUTC = SYSUTCDATETIME(), Leidos = (SELECT COUNT(*) FROM #ConsPendientes), Aplicados = @Ap, Duplicados = @Du,
            Resultado = CASE WHEN @Er = 0 THEN 'OK' ELSE 'Error' END, Error = @UE
        WHERE CorridaId = @Corrida;
        IF @Er > 0 THROW 50311, N'Algunos avisos no se pudieron aplicar; quedaron en integ.EventoRecibido.', 1;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        UPDATE integ.BitacoraIntegracion
        SET FinUTC = SYSUTCDATETIME(), Leidos = (SELECT COUNT(*) FROM #ConsPendientes), Aplicados = @Ap, Duplicados = @Du,
            Resultado = 'Error', Error = LEFT(CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()), 2000)
        WHERE CorridaId = @Corrida;
        THROW;
    END CATCH
END
GO

/* ---------- Lo que ejecuta el Job de consolidación ---------- */
CREATE OR ALTER PROCEDURE integ.usp_ConsolidarTodas
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @s tinyint = 1, @fallas int = 0, @msg nvarchar(400);
    WHILE @s <= 4
    BEGIN
        BEGIN TRY
            EXEC integ.usp_ConsolidarSede @SedeId = @s;
        END TRY
        BEGIN CATCH
            SET @fallas += 1;                 -- una sede caída no detiene a las demás
            PRINT CONCAT(N'Sede ', @s, N': ', ERROR_MESSAGE());
        END CATCH
        SET @s += 1;
    END
    IF @fallas > 0
    BEGIN
        SET @msg = CONCAT(N'Consolidación con ', @fallas, N' sede(s) en error; ver integ.BitacoraIntegracion.');
        THROW 50312, @msg, 1;                 -- el Job queda en rojo y se ve en su historial
    END
END
GO
PRINT N'05d aplicado en Nexo_Corporativa';
