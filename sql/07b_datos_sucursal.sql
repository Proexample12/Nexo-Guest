/* =====================================================================
   NexoGest · 07b_datos_sucursal.sql
   Datos de prueba de UNA base de sucursal (en la instancia SUC), usando el
   flujo real: vacía la base, trae catálogo, usuarios y despachos por
   LS_NEXO_COR (05c) y confirma la recepción como el encargado de
   inventario de la sede (queda en la auditoría).
   Se ejecuta cuatro veces, después de 07a. Luego, 07c en CORP.

   Modo      : SQLCMD · Variables:
     BaseDatos         Nexo_Central | Nexo_Norte | Nexo_Sur | Nexo_Este
     SedeNombre        central | norte | sur | este
     ConfirmarBorrado  SI
   Versión   : 1.0 · 2026-12-01
   ===================================================================== */
:on error exit
USE [$(BaseDatos)];
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF '$(ConfirmarBorrado)' <> 'SI'
    THROW 50510, N'Este script BORRA los datos de la sucursal. Ejecutar con ConfirmarBorrado=SI.', 1;

/* ---------- 0. Vaciar datos ---------- */
DELETE aud.Operacion;             DELETE integ.EventoPendiente;   DELETE integ.CatalogoAplicado;
DELETE ops.Movimiento;            DELETE ops.Devolucion;          DELETE ops.Abono;
DELETE ops.CuentaCobrar;          DELETE ops.LineaVenta;          DELETE ops.Venta;
DELETE ops.LineaPedido;           DELETE ops.Pedido;              DELETE ops.LineaTrasladoLocal;
DELETE ops.TrasladoLocal;         DELETE ops.Existencia;          DELETE cat.PrecioReplica;
DELETE cat.ProductoReplica;       DELETE cat.ClienteReplica;      DELETE seg.UsuarioAppReplica;
IF OBJECT_ID(N'dba.BitacoraMantenimiento') IS NOT NULL DELETE dba.BitacoraMantenimiento;
ALTER SEQUENCE ops.SeqComprobante RESTART WITH 1;

/* ---------- 1. Catálogo, usuarios y despachos desde corporativo ---------- */
EXEC integ.usp_DistribuirSucursal;

/* ---------- 2. Confirmar las recepciones como el encargado de inventario ---------- */
DECLARE @t uniqueidentifier, @J nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT TrasladoId FROM ops.TrasladoLocal WHERE Estado = 'Despachado';
OPEN c; FETCH NEXT FROM c INTO @t;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @J = (SELECT ProductoId, Despachado AS Recibido FROM ops.LineaTrasladoLocal WHERE TrasladoId = @t FOR JSON PATH);
    EXECUTE AS USER = 'inv.$(SedeNombre)';
        EXEC ops.usp_ConfirmarRecepcion @TrasladoId = @t, @Lineas = @J;
    REVERT;
    FETCH NEXT FROM c INTO @t;
END
CLOSE c; DEALLOCATE c;

SELECT DB_NAME() AS Base,
       (SELECT COUNT(*) FROM cat.ProductoReplica)      AS Productos,
       (SELECT COUNT(*) FROM cat.ClienteReplica)       AS Clientes,
       (SELECT COUNT(*) FROM seg.UsuarioAppReplica)    AS UsuariosApp,
       (SELECT SUM(Disponible) FROM ops.Existencia)    AS UnidadesDisponibles,
       (SELECT COUNT(*) FROM integ.vEventosPendientes) AS AvisosPendientes;
