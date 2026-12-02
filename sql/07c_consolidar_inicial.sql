/* =====================================================================
   NexoGest · 07c_consolidar_inicial.sql
   Último paso de la carga de prueba (en la instancia CORP): consolida las
   recepciones de las cuatro sucursales y muestra el estado inicial que se
   usará en la defensa.
   Versión: 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [Nexo_Corporativa];
SET NOCOUNT ON;

EXEC integ.usp_ConsolidarTodas;

SELECT s.Nombre AS Sede, COUNT(*) AS Productos, SUM(sp.Disponible) AS Unidades,
       MAX(sp.ActualizadoUTC) AS ActualizadoUTC
FROM cons.SaldoPorSede AS sp JOIN cat.Sede AS s ON s.SedeId = sp.SedeId
GROUP BY s.Nombre ORDER BY s.Nombre;

SELECT Destino, Estado, COUNT(*) AS Lineas, SUM(Despachado) AS Despachado,
       SUM(RecibidoConfirmado) AS RecibidoConfirmado, SUM(PorAclarar) AS PorAclarar
FROM rpt.vTraslados GROUP BY Destino, Estado ORDER BY Destino;

SELECT N'Escobas (P01) en el almacén' AS Dato, Disponible AS Valor FROM integ.vExistenciaAlmacen WHERE Codigo = 'P01'
UNION ALL
SELECT N'Escobas (P01) en Norte', ISNULL((SELECT Disponible FROM rpt.vSaldoPorSede WHERE Codigo = 'P01' AND SedeId = 2), 0);

SELECT CorridaId, SedeId, Resultado, Leidos, Aplicados, Duplicados FROM integ.BitacoraIntegracion ORDER BY CorridaId;
