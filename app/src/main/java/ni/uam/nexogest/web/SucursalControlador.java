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

/** Pantallas de sucursal: venta, cobros, inventario y supervisión. Todo en la base de la sede del empleado. */
@Controller
public class SucursalControlador {

    private static final String EXISTENCIAS =
            "SELECT ProductoId, Codigo, Nombre, Disponible, EnTransito FROM ops.vExistencia ORDER BY Codigo";
    private final BaseDatos bd;

    public SucursalControlador(BaseDatos bd) {
        this.bd = bd;
    }

    /* ---------------- Venta (rol_vendedor) ---------------- */
    @GetMapping("/ventas")
    public String ventas(@AuthenticationPrincipal UsuarioNexo u, Model m,
                         @RequestParam(name = "cliente", required = false) String clienteElegido) {
        m.addAttribute("u", u);
        m.addAttribute("clienteElegido", clienteElegido);
        m.addAttribute("clientes", bd.consultar(u.getBase(), u.getUsername(),
                "SELECT ClienteId, Codigo, Nombre, Tipo FROM cat.ClienteReplica WHERE Activo = 1 ORDER BY Codigo"));
        m.addAttribute("productos", bd.consultar(u.getBase(), u.getUsername(),
                "SELECT ProductoId, Codigo, Nombre, "
                + "MAX(CASE WHEN Lista = 'Minorista' THEN Importe END) AS Minorista, "
                + "MAX(CASE WHEN Lista = 'Mayorista' THEN Importe END) AS Mayorista "
                + "FROM cat.vPrecioVigente GROUP BY ProductoId, Codigo, Nombre ORDER BY Codigo"));
        m.addAttribute("existencias", bd.consultar(u.getBase(), u.getUsername(), EXISTENCIAS));
        return "ventas";
    }

    @PostMapping("/ventas")
    public String registrarVenta(@AuthenticationPrincipal UsuarioNexo u, HttpServletRequest req,
                                 @RequestParam String clienteId, @RequestParam String tipo,
                                 @RequestParam(name = "productoId", required = false) List<Integer> productos,
                                 @RequestParam(name = "cantidad", required = false) List<Integer> cantidades,
                                 RedirectAttributes flash) {
        String lineas = Apoyo.lineas(productos, cantidades, "Cantidad");
        Apoyo.ejecutar(flash, () -> {
            Map<String, Object> r = bd.consultarUna(u.getBase(), u.getUsername(),
                    "DECLARE @id uniqueidentifier, @num varchar(12); "
                    + "EXEC ops.usp_RegistrarVenta @ClienteId = ?, @Tipo = ?, @Lineas = ?, @IpOrigen = ?, "
                    + "@VentaId = @id OUTPUT, @NumeroComprobante = @num OUTPUT; "
                    + "SELECT @num AS Numero, @id AS VentaId",
                    clienteId, tipo, lineas, Apoyo.ip(req));
            return "Venta registrada: comprobante " + r.get("Numero") + ". Queda pendiente de consolidar en corporativo.";
        });
        return "redirect:/ventas";
    }

    /* ---------------- Cliente nuevo (rol_vendedor en el mostrador; rol_gerente_sucursal) ----------------
       Se registra en la base de la sucursal y viaja a corporativo como aviso 'Cliente'. */
    @PostMapping({"/ventas/cliente", "/sucursal/cliente"})
    public String registrarCliente(@AuthenticationPrincipal UsuarioNexo u, HttpServletRequest req,
                                   @RequestParam String nombre, @RequestParam String tipo,
                                   RedirectAttributes flash) {
        String[] id = new String[1];
        Apoyo.ejecutar(flash, () -> {
            Map<String, Object> r = bd.consultarUna(u.getBase(), u.getUsername(),
                    "DECLARE @id uniqueidentifier, @cod varchar(30); "
                    + "EXEC ops.usp_RegistrarCliente @Nombre = ?, @Tipo = ?, @IpOrigen = ?, "
                    + "@ClienteId = @id OUTPUT, @Codigo = @cod OUTPUT; "
                    + "SELECT CAST(@id AS varchar(36)) AS ClienteId, @cod AS Codigo",
                    nombre, tipo, Apoyo.ip(req));
            id[0] = String.valueOf(r.get("ClienteId"));
            return "Cliente " + r.get("Codigo") + " registrado. Ya puedes venderle; corporativo lo recibirá en la próxima consolidación.";
        });
        boolean desdeVentas = req.getRequestURI().endsWith("/ventas/cliente");
        if (desdeVentas && id[0] != null) {
            return "redirect:/ventas?cliente=" + id[0];
        }
        return desdeVentas ? "redirect:/ventas" : "redirect:/sucursal";
    }

    /* ---------------- Cobros (rol_cajero registra; rol_cxc consulta) ---------------- */
    @GetMapping("/cobros")
    public String cobros(@AuthenticationPrincipal UsuarioNexo u, Model m) {
        m.addAttribute("u", u);
        m.addAttribute("saldos", bd.consultar(u.getBase(), u.getUsername(),
                "SELECT VentaId, NumeroComprobante, ClienteCodigo, Cliente, ImporteInicial, Abonado, Saldo, Vencimiento "
                + "FROM ops.vSaldosCliente ORDER BY Saldo DESC, Vencimiento"));
        return "cobros";
    }

    @PostMapping("/cobros")
    public String abonar(@AuthenticationPrincipal UsuarioNexo u, HttpServletRequest req,
                         @RequestParam String ventaId, @RequestParam BigDecimal importe, RedirectAttributes flash) {
        Apoyo.ejecutar(flash, () -> {
            bd.consultarUna(u.getBase(), u.getUsername(),
                    "EXEC ops.usp_RegistrarAbono @VentaId = ?, @Importe = ?, @IpOrigen = ?; SELECT 1 AS Ok",
                    ventaId, importe, Apoyo.ip(req));
            return "Abono de C$" + importe + " registrado.";
        });
        return "redirect:/cobros";
    }

    /* ---------------- Inventario (rol_inventario) ---------------- */
    @GetMapping("/inventario")
    public String inventario(@AuthenticationPrincipal UsuarioNexo u, Model m) {
        m.addAttribute("u", u);
        m.addAttribute("existencias", bd.consultar(u.getBase(), u.getUsername(), EXISTENCIAS));
        m.addAttribute("traslados", Apoyo.agrupar(bd.consultar(u.getBase(), u.getUsername(),
                "SELECT TrasladoId, FechaDespachoUTC, ProductoId, Codigo, Nombre, Solicitado, Despachado "
                + "FROM ops.vTrasladosEnTransito ORDER BY FechaDespachoUTC, Codigo"), "TrasladoId"));
        return "inventario";
    }

    @PostMapping("/inventario/recepcion")
    public String recibir(@AuthenticationPrincipal UsuarioNexo u, HttpServletRequest req,
                          @RequestParam String trasladoId,
                          @RequestParam(name = "productoId") List<Integer> productos,
                          @RequestParam(name = "recibido") List<Integer> recibidos,
                          RedirectAttributes flash) {
        String lineas = Apoyo.lineas(productos, recibidos, "Recibido");
        Apoyo.ejecutar(flash, () -> {
            bd.consultarUna(u.getBase(), u.getUsername(),
                    "EXEC ops.usp_ConfirmarRecepcion @TrasladoId = ?, @Lineas = ?, @IpOrigen = ?; SELECT 1 AS Ok",
                    trasladoId, lineas, Apoyo.ip(req));
            return "Recepción confirmada: la mercancía ya está disponible para la venta.";
        });
        return "redirect:/inventario";
    }

    /* ---------------- Supervisión (rol_gerente_sucursal) ---------------- */
    @GetMapping("/sucursal")
    public String sucursal(@AuthenticationPrincipal UsuarioNexo u, Model m) {
        m.addAttribute("u", u);
        m.addAttribute("existencias", Apoyo.leer(m.asMap(), "Sucursal no disponible:",
                () -> bd.consultar(u.getBase(), u.getUsername(), EXISTENCIAS)));
        m.addAttribute("ventas", Apoyo.leer(m.asMap(), "Sucursal no disponible:",
                () -> bd.consultar(u.getBase(), u.getUsername(),
                        "SELECT TOP (20) NumeroComprobante, FechaUTC, Cajero, Tipo, Total FROM ops.Venta ORDER BY FechaUTC DESC")));
        // Reporte consolidado en corporativo: Row-Level Security deja ver solo esta sede
        m.addAttribute("clientes", Apoyo.leer(m.asMap(), "Sucursal no disponible:",
                () -> bd.consultar(u.getBase(), u.getUsername(),
                        "SELECT Codigo, Nombre, Tipo, CASE WHEN ModificadoUTC = '19000101' THEN 0 ELSE 1 END AS Confirmado "
                        + "FROM cat.ClienteReplica WHERE Activo = 1 ORDER BY Codigo")));
        m.addAttribute("consolidado", Apoyo.leer(m.asMap(), "Corporativo no disponible:",
                () -> bd.consultar("corp", u.getUsername(),
                        "SELECT Sede, Fecha, Ventas, Total FROM rpt.vVentasPorSede ORDER BY Fecha DESC, Sede")));
        return "sucursal";
    }
}
