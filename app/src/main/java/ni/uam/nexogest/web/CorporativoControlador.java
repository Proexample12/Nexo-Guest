package ni.uam.nexogest.web;

import jakarta.servlet.http.HttpServletRequest;
import ni.uam.nexogest.datos.BaseDatos;
import ni.uam.nexogest.seguridad.UsuarioNexo;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.math.BigDecimal;
import java.util.List;
import java.util.Map;

/** Pantallas de Nexo_Corporativa: almacén, catálogo, reportes y auditoría. */
@Controller
public class CorporativoControlador {

    private static final String CORP = "corp";
    private final BaseDatos bd;

    public CorporativoControlador(BaseDatos bd) {
        this.bd = bd;
    }

    /* ---------------- Almacén (rol_almacen) ---------------- */
    @GetMapping("/almacen")
    public String almacen(@AuthenticationPrincipal UsuarioNexo u, Model m) {
        String e = u.getUsername();
        m.addAttribute("u", u);
        m.addAttribute("existencia", bd.consultar(CORP, e,
                "SELECT Codigo, Nombre, Disponible, ActualizadoUTC FROM integ.vExistenciaAlmacen ORDER BY Codigo"));
        m.addAttribute("productos", bd.consultar(CORP, e,
                "SELECT ProductoId, Codigo, Nombre FROM cat.Producto WHERE Activo = 1 ORDER BY Codigo"));
        m.addAttribute("sedes", bd.consultar(CORP, e,
                "SELECT SedeId, Nombre FROM cat.Sede WHERE Tipo = 'Sucursal' ORDER BY SedeId"));
        m.addAttribute("traslados", bd.consultar(CORP, e,
                "SELECT TOP (40) Destino, Estado, FechaDespachoUTC, Codigo, Producto, Despachado, RecibidoConfirmado, "
                + "EnTransito, PorAclarar FROM rpt.vTraslados ORDER BY FechaDespachoUTC DESC, Destino, Codigo"));
        return "almacen";
    }

    @PostMapping("/almacen/despacho")
    public String despachar(@AuthenticationPrincipal UsuarioNexo u, HttpServletRequest req,
                            @RequestParam int destinoId,
                            @RequestParam(name = "productoId", required = false) List<Integer> productos,
                            @RequestParam(name = "cantidad", required = false) List<Integer> cantidades,
                            RedirectAttributes flash) {
        String lineas = Apoyo.lineas(productos, cantidades, "Cantidad");
        String ip = Apoyo.ip(req);
        Apoyo.ejecutar(flash, () -> {
            // Crear y despachar en una sola transacción: si no alcanza la existencia, no queda nada a medias
            bd.consultarUna(CORP, u.getUsername(),
                    "SET XACT_ABORT ON; DECLARE @t uniqueidentifier; BEGIN TRANSACTION; "
                    + "EXEC alm.usp_CrearTraslado @DestinoId = ?, @Lineas = ?, @IpOrigen = ?, @TrasladoId = @t OUTPUT; "
                    + "EXEC alm.usp_Despachar @TrasladoId = @t, @IpOrigen = ?; "
                    + "COMMIT TRANSACTION; SELECT @t AS TrasladoId",
                    destinoId, lineas, ip, ip);
            return "Despacho registrado: la mercancía queda en tránsito hasta que la sucursal confirme la recepción.";
        });
        return "redirect:/almacen";
    }

    /* ---------------- Catálogo (rol_admin_comercial) ---------------- */
    @GetMapping("/catalogo")
    public String catalogo(@AuthenticationPrincipal UsuarioNexo u, Model m) {
        String e = u.getUsername();
        m.addAttribute("u", u);
        m.addAttribute("productos", bd.consultar(CORP, e,
                "SELECT p.ProductoId, p.Codigo, p.Nombre, "
                + "(SELECT TOP (1) Importe FROM cat.Precio x WHERE x.ProductoId = p.ProductoId AND x.Lista = 'Minorista' "
                + " AND x.Desde <= SYSUTCDATETIME() ORDER BY x.Desde DESC) AS Minorista, "
                + "(SELECT TOP (1) Importe FROM cat.Precio x WHERE x.ProductoId = p.ProductoId AND x.Lista = 'Mayorista' "
                + " AND x.Desde <= SYSUTCDATETIME() ORDER BY x.Desde DESC) AS Mayorista "
                + "FROM cat.Producto p ORDER BY p.Codigo"));
        m.addAttribute("clientes", bd.consultar(CORP, e,
                "SELECT Codigo, Nombre, Tipo, Activo FROM cat.Cliente ORDER BY Codigo"));
        return "catalogo";
    }

    @PostMapping("/catalogo/precio")
    public String precio(@AuthenticationPrincipal UsuarioNexo u, HttpServletRequest req,
                         @RequestParam int productoId, @RequestParam String lista, @RequestParam BigDecimal importe,
                         RedirectAttributes flash) {
        Apoyo.ejecutar(flash, () -> {
            bd.consultarUna(CORP, u.getUsername(),
                    "EXEC cat.usp_GuardarPrecio @ProductoId = ?, @Lista = ?, @Importe = ?, @IpOrigen = ?; SELECT 1 AS Ok",
                    productoId, lista, importe, Apoyo.ip(req));
            return "Precio publicado. Las sucursales lo reciben en la próxima distribución del catálogo.";
        });
        return "redirect:/catalogo";
    }

    @PostMapping("/catalogo/cliente")
    public String cliente(@AuthenticationPrincipal UsuarioNexo u, HttpServletRequest req,
                          @RequestParam String nombre, @RequestParam String tipo, RedirectAttributes flash) {
        Apoyo.ejecutar(flash, () -> {
            Map<String, Object> r = bd.consultarUna(CORP, u.getUsername(),
                    "DECLARE @id uniqueidentifier, @c varchar(30); "
                    + "EXEC cat.usp_GuardarCliente @ClienteId = @id OUTPUT, @Nombre = ?, @Tipo = ?, @Codigo = @c OUTPUT, @IpOrigen = ?; "
                    + "SELECT @c AS Codigo",
                    nombre, tipo, Apoyo.ip(req));
            return "Cliente creado con código corporativo " + r.get("Codigo") + ".";
        });
        return "redirect:/catalogo";
    }

    /* ---------------- Reportes (rol_gerente_general) ---------------- */
    @GetMapping("/reportes")
    public String reportes(@AuthenticationPrincipal UsuarioNexo u, Model m) {
        String e = u.getUsername();
        m.addAttribute("u", u);
        m.addAttribute("ventas", bd.consultar(CORP, e,
                "SELECT Sede, Fecha, Ventas, Total FROM rpt.vVentasPorSede ORDER BY Fecha DESC, Sede"));
        m.addAttribute("consolidacion", bd.consultar(CORP, e,
                "SELECT Sede, UltimaConsolidacionOK, UltimoError FROM rpt.vUltimaConsolidacion ORDER BY SedeId"));
        m.addAttribute("saldos", bd.consultar(CORP, e,
                "SELECT Codigo, Producto, Sede, Disponible, ActualizadoUTC FROM rpt.vSaldoPorSede ORDER BY Codigo, SedeId"));
        m.addAttribute("traslados", bd.consultar(CORP, e,
                "SELECT TOP (40) Destino, Estado, FechaDespachoUTC, Codigo, Producto, Despachado, RecibidoConfirmado, "
                + "EnTransito, PorAclarar FROM rpt.vTraslados ORDER BY FechaDespachoUTC DESC, Destino, Codigo"));
        return "reportes";
    }

    /* ---------------- Auditoría (rol_auditor) ---------------- */
    @GetMapping("/auditoria")
    public String auditoria(@AuthenticationPrincipal UsuarioNexo u, Model m) {
        String e = u.getUsername();
        m.addAttribute("u", u);
        m.addAttribute("operaciones", bd.consultar(CORP, e,
                "SELECT TOP (60) FechaUTC, Tipo, Objeto, Empleado, CuentaConexion, SedeId, IpOrigen, Resultado "
                + "FROM aud.Operacion ORDER BY FechaUTC DESC"));
        m.addAttribute("corridas", bd.consultar(CORP, e,
                "SELECT TOP (30) CorridaId, Proceso, SedeId, InicioUTC, FinUTC, Leidos, Aplicados, Duplicados, Resultado, Error "
                + "FROM integ.BitacoraIntegracion ORDER BY CorridaId DESC"));
        return "auditoria";
    }
}
