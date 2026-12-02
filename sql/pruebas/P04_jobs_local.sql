/* =====================================================================
   NexoGest · pruebas/P04_jobs_local.sql
   Lanza los cuatro Jobs con sp_start_job, espera a que terminen y muestra
   su historial: evidencia de "tarea programada" para la defensa.
   Prepara antes un precio nuevo (para la distribución) y una venta en
   Norte (para la consolidación). Requiere los datos de P03.
   ⚠ SOLO PARA LA INSTANCIA LOCAL DE DESARROLLO.
   Versión: 1.0 · 2026-12-01
   ===================================================================== */
SET NOCOUNT ON;
IF @@SERVERNAME NOT LIKE N'%\BD' BEGIN RAISERROR(N'Esta prueba es solo para la instancia local de desarrollo.', 16, 1); RETURN; END

DECLARE @P01 int = (SELECT ProductoId FROM Nexo_Corporativa.cat.Producto WHERE Codigo = 'P01'),
        @Cli uniqueidentifier = (SELECT ClienteId FROM Nexo_Norte.cat.ClienteReplica WHERE Nombre = N'Consumidor final'),
        @V uniqueidentifier, @Num varchar(12), @J nvarchar(max), @Inicio datetime = GETDATE();
EXEC Nexo_Corporativa.cat.usp_GuardarPrecio @ProductoId = @P01, @Lista = 'Minorista', @Importe = 290;
SET @J = CONCAT(N'[{"ProductoId":', @P01, N',"Cantidad":1}]');
EXEC Nexo_Norte.ops.usp_RegistrarVenta @ClienteId = @Cli, @Tipo = 'Contado', @Lineas = @J,
     @VentaId = @V OUTPUT, @NumeroComprobante = @Num OUTPUT;
PRINT CONCAT(N'Venta pendiente en Norte: ', @Num);

DECLARE @jobs TABLE (Orden int, Job sysname);
INSERT @jobs VALUES (1, N'NexoGest_Distribucion'), (2, N'NexoGest_Consolidacion'),
                    (3, N'NexoGest_Mantenimiento_SUC'), (4, N'NexoGest_Mantenimiento_CORP');
DECLARE @job sysname, @i int = 1, @espera int;
WHILE @i <= 4
BEGIN
    SELECT @job = Job FROM @jobs WHERE Orden = @i;
    EXEC msdb.dbo.sp_start_job @job_name = @job;
    SET @espera = 0;
    WAITFOR DELAY '00:00:02';
    WHILE @espera < 120 AND EXISTS (
        SELECT 1 FROM msdb.dbo.sysjobactivity AS a JOIN msdb.dbo.sysjobs AS j ON j.job_id = a.job_id
        WHERE j.name = @job AND a.start_execution_date IS NOT NULL AND a.stop_execution_date IS NULL
          AND a.session_id = (SELECT MAX(session_id) FROM msdb.dbo.syssessions))
    BEGIN
        WAITFOR DELAY '00:00:02';
        SET @espera += 2;
    END
    SET @i += 1;
END

-- Historial de la ejecución (paso 0 = resultado del Job)
SELECT j.name AS Job, h.step_id AS Paso, h.step_name,
       CASE h.run_status WHEN 1 THEN 'Correcto' WHEN 0 THEN 'Fallido' ELSE CAST(h.run_status AS varchar(5)) END AS Estado,
       msdb.dbo.agent_datetime(h.run_date, h.run_time) AS Inicio,
       h.run_duration AS Duracion_hhmmss, LEFT(h.message, 160) AS Mensaje
FROM msdb.dbo.sysjobhistory AS h JOIN msdb.dbo.sysjobs AS j ON j.job_id = h.job_id
WHERE j.name LIKE N'NexoGest[_]%' AND msdb.dbo.agent_datetime(h.run_date, h.run_time) >= DATEADD(SECOND, -5, @Inicio)
ORDER BY Inicio, j.name, h.step_id;

-- Efectos verificables
SELECT N'Precio vigente en Norte tras la distribución' AS Comprobacion, CAST(Importe AS nvarchar(20)) AS Valor
FROM Nexo_Norte.cat.vPrecioVigente WHERE ProductoId = @P01 AND Lista = 'Minorista'
UNION ALL
SELECT N'Venta ' + @Num + N' en corporativo', CAST(COUNT(*) AS nvarchar(20)) FROM Nexo_Corporativa.cons.VentaConsolidada WHERE VentaId = @V
UNION ALL
SELECT N'Última corrida de consolidación (sede 2)', u.Valor
FROM (SELECT TOP (1) CONCAT(Resultado, N' · aplicados ', Aplicados) AS Valor
      FROM Nexo_Corporativa.integ.BitacoraIntegracion WHERE SedeId = 2 ORDER BY CorridaId DESC) AS u
UNION ALL
SELECT N'Acciones registradas en bitácora de mantenimiento (Norte)', CAST(COUNT(*) AS nvarchar(20))
FROM Nexo_Norte.dba.BitacoraMantenimiento;
