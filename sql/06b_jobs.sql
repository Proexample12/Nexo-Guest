/* =====================================================================
   NexoGest · 06b_jobs.sql
   Jobs de SQL Server Agent (incisos 6 y 8 del entregable).

   Instancia de sucursales (SUC):
     NexoGest_Distribucion            cada 15 min  catálogo incremental + despachos (D1, D2)
     NexoGest_Mantenimiento_SUC       sábado 18:00 CHECKDB, índices, estadísticas, limpieza de historial
   Instancia corporativa (CORP):
     NexoGest_Consolidacion           cada 15 min  avisos pendientes + saldos (C1, C2)
     NexoGest_Mantenimiento_CORP      sábado 18:00 lo mismo para Nexo_Corporativa

   Horarios en la hora del servidor. Las VMs de Azure usan UTC por defecto:
   18:00 UTC = 12:00 en Nicaragua, cuando la VM suele estar encendida
   (el apagado automático es a las 23:00). Verificar con SYSDATETIMEOFFSET().
   Frecuencia de 15 min: decisión técnica del inciso 6.4 (el caso no la fija).

   Los pasos corren como la cuenta del servicio SQL Agent, que es la que
   está mapeada en los servidores vinculados (05a/05b). Propietario: sa
   (los Jobs corren aunque sa esté deshabilitado).

   Modo      : SQLCMD · Variables:
     Instancia      SUC | CORP | LOCAL (LOCAL crea los cuatro)
     HabilitarJobs  1 en Azure · 0 en una PC de desarrollo (se lanzan a mano)
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [msdb];
SET NOCOUNT ON;

DECLARE @inst varchar(5) = '$(Instancia)', @hab tinyint = $(HabilitarJobs),
        @duenio sysname = SUSER_SNAME(0x01);
IF @inst NOT IN ('SUC', 'CORP', 'LOCAL') THROW 50400, N'Instancia debe ser SUC, CORP o LOCAL.', 1;

IF NOT EXISTS (SELECT 1 FROM msdb.dbo.syscategories WHERE name = N'NexoGest' AND category_class = 1)
    EXEC msdb.dbo.sp_add_category @class = N'JOB', @type = N'LOCAL', @name = N'NexoGest';

/* ---------- Plantillas de pasos ({LISTA} = bases a recorrer) ---------- */
DECLARE @tplCheck nvarchar(max) = N'SET NOCOUNT ON;
DECLARE @db sysname, @sql nvarchar(400);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT name FROM sys.databases WHERE name IN ({LISTA}) AND state_desc = N''ONLINE'';
OPEN c; FETCH NEXT FROM c INTO @db;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N''DBCC CHECKDB ('' + QUOTENAME(@db) + N'') WITH NO_INFOMSGS, ALL_ERRORMSGS;'';
    EXEC (@sql);
    PRINT @db + N'': DBCC CHECKDB sin errores de consistencia'';
    FETCH NEXT FROM c INTO @db;
END
CLOSE c; DEALLOCATE c;';

DECLARE @tplIdx nvarchar(max) = N'SET NOCOUNT ON;
DECLARE @db sysname, @sql nvarchar(400);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT name FROM sys.databases WHERE name IN ({LISTA}) AND state_desc = N''ONLINE'';
OPEN c; FETCH NEXT FROM c INTO @db;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N''EXEC '' + QUOTENAME(@db) + N''.dba.usp_MantenimientoIndices;'';
    EXEC (@sql);
    PRINT @db + N'': índices y estadísticas revisados'';
    FETCH NEXT FROM c INTO @db;
END
CLOSE c; DEALLOCATE c;';

-- Solo el historial de los Jobs de NexoGest: sin @job_name, sp_purge_jobhistory borraría el de TODOS los Jobs
DECLARE @cmdPurga nvarchar(max) = N'SET NOCOUNT ON;
DECLARE @d datetime = DATEADD(DAY, -30, GETDATE()), @n sysname;
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT j.name FROM msdb.dbo.sysjobs AS j
    JOIN msdb.dbo.syscategories AS k ON k.category_id = j.category_id
    WHERE k.name = N''NexoGest'';
OPEN c; FETCH NEXT FROM c INTO @n;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC msdb.dbo.sp_purge_jobhistory @job_name = @n, @oldest_date = @d;
    FETCH NEXT FROM c INTO @n;
END
CLOSE c; DEALLOCATE c;';

DECLARE @cmdDistribucion nvarchar(max) = N'SET NOCOUNT ON;
DECLARE @f int = 0, @db sysname, @sql nvarchar(400), @msg nvarchar(400);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT name FROM sys.databases
    WHERE name IN (N''Nexo_Central'', N''Nexo_Norte'', N''Nexo_Sur'', N''Nexo_Este'') AND state_desc = N''ONLINE'';
OPEN c; FETCH NEXT FROM c INTO @db;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N''EXEC '' + QUOTENAME(@db) + N''.integ.usp_DistribuirSucursal;'';
    BEGIN TRY
        EXEC (@sql);
    END TRY
    BEGIN CATCH
        SET @f += 1;                                   -- una sede con error no detiene a las demás
        PRINT @db + N'': '' + ERROR_MESSAGE();
    END CATCH
    FETCH NEXT FROM c INTO @db;
END
CLOSE c; DEALLOCATE c;
IF @f > 0
BEGIN
    SET @msg = CONCAT(N''Distribución con '', @f, N'' base(s) en error.'');
    THROW 50410, @msg, 1;
END';

DECLARE @cmdConsolidacion nvarchar(max) = N'EXEC Nexo_Corporativa.integ.usp_ConsolidarTodas;';

DECLARE @listaSUC  nvarchar(200) = N'N''Nexo_Central'', N''Nexo_Norte'', N''Nexo_Sur'', N''Nexo_Este''';
DECLARE @listaCORP nvarchar(200) = N'N''Nexo_Corporativa''';

/* ---------- Crear (o recrear) los Jobs ---------- */
DECLARE @J TABLE (Orden int, Nombre sysname, Instancia varchar(4), Descripcion nvarchar(400));
INSERT @J VALUES
 (1, N'NexoGest_Distribucion',       'SUC',  N'D1/D2: catálogo incremental y despachos de corporativo hacia cada sucursal (LS_NEXO_COR).'),
 (2, N'NexoGest_Mantenimiento_SUC',  'SUC',  N'CHECKDB, índices, estadísticas y limpieza de historial de las bases de sucursal.'),
 (3, N'NexoGest_Consolidacion',      'CORP', N'C1/C2: avisos pendientes y saldos de cada sucursal hacia corporativo (LS_NEXO_SUC).'),
 (4, N'NexoGest_Mantenimiento_CORP', 'CORP', N'CHECKDB, índices, estadísticas y limpieza de historial de Nexo_Corporativa.');

DECLARE @nom sysname, @ji varchar(4), @desc nvarchar(400), @lista nvarchar(200);
DECLARE j CURSOR LOCAL FAST_FORWARD FOR
    SELECT Nombre, Instancia, Descripcion FROM @J WHERE Instancia = @inst OR @inst = 'LOCAL' ORDER BY Orden;
OPEN j; FETCH NEXT FROM j INTO @nom, @ji, @desc;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name = @nom)
        EXEC msdb.dbo.sp_delete_job @job_name = @nom, @delete_unused_schedule = 1;

    EXEC msdb.dbo.sp_add_job @job_name = @nom, @enabled = @hab, @description = @desc,
         @category_name = N'NexoGest', @owner_login_name = @duenio;
    SET @lista = CASE @ji WHEN 'SUC' THEN @listaSUC ELSE @listaCORP END;

    IF @nom IN (N'NexoGest_Distribucion', N'NexoGest_Consolidacion')
    BEGIN
        DECLARE @cmd nvarchar(max) = CASE @nom WHEN N'NexoGest_Distribucion' THEN @cmdDistribucion ELSE @cmdConsolidacion END;
        EXEC msdb.dbo.sp_add_jobstep @job_name = @nom, @step_name = N'Integrar', @subsystem = N'TSQL',
             @database_name = N'master', @command = @cmd,
             @on_success_action = 1, @on_fail_action = 2, @retry_attempts = 0;
        EXEC msdb.dbo.sp_add_jobschedule @job_name = @nom, @name = @nom, @enabled = 1,
             @freq_type = 4, @freq_interval = 1, @freq_subday_type = 4, @freq_subday_interval = 15,
             @active_start_time = 0;
    END
    ELSE
    BEGIN
        DECLARE @c1 nvarchar(max) = REPLACE(@tplCheck, N'{LISTA}', @lista),
                @c2 nvarchar(max) = REPLACE(@tplIdx,   N'{LISTA}', @lista);
        EXEC msdb.dbo.sp_add_jobstep @job_name = @nom, @step_name = N'1 Integridad (CHECKDB)', @subsystem = N'TSQL',
             @database_name = N'master', @command = @c1, @on_success_action = 3, @on_fail_action = 2;
        EXEC msdb.dbo.sp_add_jobstep @job_name = @nom, @step_name = N'2 Indices y estadisticas', @subsystem = N'TSQL',
             @database_name = N'master', @command = @c2, @on_success_action = 3, @on_fail_action = 2;
        EXEC msdb.dbo.sp_add_jobstep @job_name = @nom, @step_name = N'3 Limpiar historial (30 dias)', @subsystem = N'TSQL',
             @database_name = N'msdb', @command = @cmdPurga, @on_success_action = 1, @on_fail_action = 2;
        EXEC msdb.dbo.sp_add_jobschedule @job_name = @nom, @name = @nom, @enabled = 1,
             @freq_type = 8, @freq_interval = 64, @freq_recurrence_factor = 1,   -- semanal, sábado
             @active_start_time = 180000;
    END
    EXEC msdb.dbo.sp_add_jobserver @job_name = @nom, @server_name = N'(local)';
    PRINT N'Job creado: ' + @nom + CASE WHEN @hab = 1 THEN N' (habilitado)' ELSE N' (deshabilitado: lanzar con sp_start_job)' END;
    FETCH NEXT FROM j INTO @nom, @ji, @desc;
END
CLOSE j; DEALLOCATE j;

SELECT j.name AS Job, j.enabled, SUSER_SNAME(j.owner_sid) AS Propietario, s.name AS Horario,
       COUNT(st.step_id) AS Pasos
FROM msdb.dbo.sysjobs AS j
JOIN msdb.dbo.syscategories AS c ON c.category_id = j.category_id AND c.name = N'NexoGest'
LEFT JOIN msdb.dbo.sysjobschedules AS js ON js.job_id = j.job_id
LEFT JOIN msdb.dbo.sysschedules AS s ON s.schedule_id = js.schedule_id
LEFT JOIN msdb.dbo.sysjobsteps AS st ON st.job_id = j.job_id
GROUP BY j.name, j.enabled, j.owner_sid, s.name
ORDER BY j.name;
