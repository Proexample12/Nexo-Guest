/* =====================================================================
   NexoGest · 08b_jobs_respaldo.sql
   Jobs de respaldo de una instancia (inciso 8.1). Requiere 08a (NexoDBA).

     NexoGest_Respaldo_Completo_<X>     diario 18:30   FULL + VERIFYONLY + retención 7 días
     NexoGest_Respaldo_Diferencial_<X>  cada 6 h       DIFF de las bases con completo previo
     NexoGest_Respaldo_Log_<X>          cada 15 min    LOG de las bases en modelo FULL

   Bases cubiertas:
     SUC   Nexo_Central, Nexo_Norte, Nexo_Sur, Nexo_Este, NexoDBA, master, msdb
     CORP  Nexo_Corporativa, NexoDBA, master, msdb
   Horarios en hora del servidor (UTC en Azure: 18:30 UTC = 12:30 en Nicaragua).
   El log cada 15 min fija el RPO objetivo de 15 min mientras el servidor está
   encendido; en el laboratorio la VM se apaga y entonces no hay actividad nueva.

   Modo      : SQLCMD · Variables:
     Instancia      SUC | CORP | LOCAL (LOCAL: una instancia con las cinco bases)
     HabilitarJobs  1 en Azure · 0 en una PC de desarrollo
     RutaRespaldo   Azure SUC: F:\Backup\   ·  Azure CORP: F:\CORP\Backup\
   Versión   : 1.0 · 2026-12-02
   ===================================================================== */
:on error exit
USE [msdb];
SET NOCOUNT ON;

DECLARE @inst varchar(5) = '$(Instancia)', @hab tinyint = $(HabilitarJobs),
        @ruta nvarchar(260) = N'$(RutaRespaldo)', @duenio sysname = SUSER_SNAME(0x01);
IF @inst NOT IN ('SUC', 'CORP', 'LOCAL') THROW 50620, N'Instancia debe ser SUC, CORP o LOCAL.', 1;
IF RIGHT(@ruta, 1) <> NCHAR(92) SET @ruta += NCHAR(92);

DECLARE @bases nvarchar(400) = CASE @inst
    WHEN 'SUC'  THEN N'Nexo_Central,Nexo_Norte,Nexo_Sur,Nexo_Este,NexoDBA,master,msdb'
    WHEN 'CORP' THEN N'Nexo_Corporativa,NexoDBA,master,msdb'
    ELSE             N'Nexo_Central,Nexo_Norte,Nexo_Sur,Nexo_Este,Nexo_Corporativa,NexoDBA,master,msdb' END;

IF NOT EXISTS (SELECT 1 FROM msdb.dbo.syscategories WHERE name = N'NexoGest' AND category_class = 1)
    EXEC msdb.dbo.sp_add_category @class = N'JOB', @type = N'LOCAL', @name = N'NexoGest';

DECLARE @tpl nvarchar(max) = N'EXEC NexoDBA.dbo.usp_Respaldar @Tipo = ''{TIPO}'', @Bases = N''{BASES}'', @Ruta = N''{RUTA}'';';
DECLARE @limpiar nvarchar(max) = N'EXEC NexoDBA.dbo.usp_LimpiarRespaldos @Ruta = N''{RUTA}'', @Dias = 7;';
SET @tpl = REPLACE(REPLACE(@tpl, N'{BASES}', @bases), N'{RUTA}', @ruta);
SET @limpiar = REPLACE(@limpiar, N'{RUTA}', @ruta);

DECLARE @J TABLE (Orden int, Tipo varchar(4), Nombre sysname, Descripcion nvarchar(300));
INSERT @J VALUES
 (1, 'FULL', N'NexoGest_Respaldo_Completo_'    + @inst, N'Respaldo completo diario con verificación y retención de 7 días.'),
 (2, 'DIFF', N'NexoGest_Respaldo_Diferencial_' + @inst, N'Respaldo diferencial cada 6 horas.'),
 (3, 'LOG',  N'NexoGest_Respaldo_Log_'         + @inst, N'Respaldo del registro de transacciones cada 15 minutos (RPO objetivo).');

DECLARE @tipo varchar(4), @nom sysname, @desc nvarchar(300), @cmd nvarchar(max), @alExito tinyint;
DECLARE j CURSOR LOCAL FAST_FORWARD FOR SELECT Tipo, Nombre, Descripcion FROM @J ORDER BY Orden;
OPEN j; FETCH NEXT FROM j INTO @tipo, @nom, @desc;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name = @nom)
        EXEC msdb.dbo.sp_delete_job @job_name = @nom, @delete_unused_schedule = 1;
    EXEC msdb.dbo.sp_add_job @job_name = @nom, @enabled = @hab, @description = @desc,
         @category_name = N'NexoGest', @owner_login_name = @duenio;

    SET @cmd = REPLACE(@tpl, N'{TIPO}', @tipo);
    SET @alExito = CASE WHEN @tipo = 'FULL' THEN 3 ELSE 1 END;   -- FULL sigue al paso de retención
    EXEC msdb.dbo.sp_add_jobstep @job_name = @nom, @step_name = N'Respaldar', @subsystem = N'TSQL',
         @database_name = N'master', @command = @cmd,
         @on_success_action = @alExito, @on_fail_action = 2;
    IF @tipo = 'FULL'
        EXEC msdb.dbo.sp_add_jobstep @job_name = @nom, @step_name = N'Retencion 7 dias', @subsystem = N'TSQL',
             @database_name = N'master', @command = @limpiar, @on_success_action = 1, @on_fail_action = 2;

    IF @tipo = 'FULL'
        EXEC msdb.dbo.sp_add_jobschedule @job_name = @nom, @name = @nom, @enabled = 1,
             @freq_type = 4, @freq_interval = 1, @active_start_time = 183000;
    ELSE IF @tipo = 'DIFF'
        EXEC msdb.dbo.sp_add_jobschedule @job_name = @nom, @name = @nom, @enabled = 1,
             @freq_type = 4, @freq_interval = 1, @freq_subday_type = 8, @freq_subday_interval = 6, @active_start_time = 0;
    ELSE
        EXEC msdb.dbo.sp_add_jobschedule @job_name = @nom, @name = @nom, @enabled = 1,
             @freq_type = 4, @freq_interval = 1, @freq_subday_type = 4, @freq_subday_interval = 15, @active_start_time = 0;

    EXEC msdb.dbo.sp_add_jobserver @job_name = @nom, @server_name = N'(local)';
    PRINT N'Job creado: ' + @nom + CASE WHEN @hab = 1 THEN N' (habilitado)' ELSE N' (deshabilitado)' END;
    FETCH NEXT FROM j INTO @tipo, @nom, @desc;
END
CLOSE j; DEALLOCATE j;

SELECT j.name AS Job, j.enabled, s.name AS Horario, COUNT(st.step_id) AS Pasos
FROM msdb.dbo.sysjobs AS j
LEFT JOIN msdb.dbo.sysjobschedules AS js ON js.job_id = j.job_id
LEFT JOIN msdb.dbo.sysschedules AS s ON s.schedule_id = js.schedule_id
LEFT JOIN msdb.dbo.sysjobsteps AS st ON st.job_id = j.job_id
WHERE j.name LIKE N'NexoGest[_]Respaldo[_]%'
GROUP BY j.name, j.enabled, s.name ORDER BY j.name;
