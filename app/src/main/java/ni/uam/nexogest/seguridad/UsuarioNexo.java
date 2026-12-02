package ni.uam.nexogest.seguridad;

import ni.uam.nexogest.datos.Sede;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.userdetails.User;

import java.util.List;

/**
 * Empleado autenticado. Su nombre de usuario es también su usuario de base de
 * datos (creado SIN login en 04b/04c): el backend actúa como él con EXECUTE AS USER.
 */
public class UsuarioNexo extends User {

    private final String nombreCompleto;
    private final String rol;
    private final Sede sede;
    private final String fuente;

    public UsuarioNexo(String usuario, String hash, String nombreCompleto, String rol, Sede sede, String fuente) {
        super(usuario, hash, List.of(new SimpleGrantedAuthority(autoridad(rol))));
        this.nombreCompleto = nombreCompleto;
        this.rol = rol;
        this.sede = sede;
        this.fuente = fuente;
    }

    /** rol_gerente_sucursal -> ROLE_GERENTE_SUCURSAL */
    static String autoridad(String rol) {
        return "ROLE_" + rol.replaceFirst("^rol_", "").toUpperCase();
    }

    public String getNombreCompleto() { return nombreCompleto; }
    public String getRol() { return rol; }
    public Sede getSede() { return sede; }
    /** Base donde se validó la credencial (corporativo o la copia de la sucursal). */
    public String getFuente() { return fuente; }
    /** Pool de la base operativa del empleado. */
    public String getBase() { return sede.getClave(); }

    public String getRolLegible() {
        return switch (rol) {
            case "rol_vendedor" -> "Vendedor";
            case "rol_cajero" -> "Cajero";
            case "rol_inventario" -> "Encargado de inventario";
            case "rol_gerente_sucursal" -> "Gerente de sucursal";
            case "rol_cxc" -> "Cuentas por cobrar";
            case "rol_almacen" -> "Encargado de almacén";
            case "rol_admin_comercial" -> "Administración comercial";
            case "rol_gerente_general" -> "Gerente general";
            case "rol_auditor" -> "Auditor";
            default -> rol;
        };
    }
}
