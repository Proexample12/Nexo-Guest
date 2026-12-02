package ni.uam.nexogest.seguridad;

import ni.uam.nexogest.datos.BaseDatos;
import ni.uam.nexogest.datos.Sede;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.stereotype.Service;

import java.util.List;
import java.util.Map;

/**
 * Busca la credencial (hash bcrypt, rol y sede) con seg.usp_ObtenerCredencial.
 * Primero en corporativo; si corporativo no responde, en la copia de usuarios de
 * cada sucursal. Así una sucursal puede iniciar sesión aunque falle corporativo.
 * La contraseña la compara Spring Security con BCrypt; nunca se guarda.
 */
@Service
public class ServicioUsuarios implements UserDetailsService {

    private static final Logger log = LoggerFactory.getLogger(ServicioUsuarios.class);
    private final BaseDatos bd;

    public ServicioUsuarios(BaseDatos bd) {
        this.bd = bd;
    }

    @Override
    public UserDetails loadUserByUsername(String usuario) {
        UsuarioNexo u = buscar("corp", "corporativo", usuario);
        if (u != null) return u;
        for (Sede s : Sede.sucursales()) {
            u = buscar(s.getClave(), "copia de " + s.getNombre(), usuario);
            if (u != null) return u;
        }
        throw new UsernameNotFoundException("Usuario o contraseña incorrectos");
    }

    private UsuarioNexo buscar(String base, String fuente, String usuario) {
        try {
            List<Map<String, Object>> filas = bd.servicio(base)
                    .queryForList("EXEC seg.usp_ObtenerCredencial @Usuario = ?", usuario);
            if (filas.isEmpty()) return null;
            Map<String, Object> f = filas.get(0);
            return new UsuarioNexo(
                    (String) f.get("Usuario"),
                    (String) f.get("HashClave"),
                    (String) f.get("NombreCompleto"),
                    (String) f.get("Rol"),
                    Sede.porId(((Number) f.get("SedeId")).intValue()),
                    fuente);
        } catch (DataAccessException e) {
            log.warn("No se pudo consultar credenciales en {}: {}", base, e.getMostSpecificCause().getMessage());
            return null;
        }
    }
}
