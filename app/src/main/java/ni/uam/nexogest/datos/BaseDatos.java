package ni.uam.nexogest.datos;

import com.zaxxer.hikari.HikariConfig;
import com.zaxxer.hikari.HikariDataSource;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.DisposableBean;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.env.Environment;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Acceso a las cinco bases con cuentas de servicio de mínimo privilegio.
 *
 * <p>Cada cuenta (svc_app_norte, ...) solo puede conectarse a su base y actuar
 * como los empleados de esa base. Toda operación de un empleado se envía en UN
 * lote: {@code EXECUTE AS USER = ?; <operación>; REVERT;}. Así SQL Server aplica
 * los permisos del rol del empleado y la auditoría registra al empleado
 * (USER_NAME) y a la cuenta de conexión (ORIGINAL_LOGIN). El lote se ejecuta con
 * sp_prepexec: si ocurre un error, el contexto se revierte al terminar el lote.</p>
 */
@Component
public class BaseDatos implements DisposableBean {

    private static final Logger log = LoggerFactory.getLogger(BaseDatos.class);
    private final Map<String, HikariDataSource> pools = new HashMap<>();
    private final Map<String, JdbcTemplate> plantillas = new HashMap<>();

    public BaseDatos(@Value("${nexo.bd.url-sucursales}") String urlSucursales,
                     @Value("${nexo.bd.url-corporativo}") String urlCorporativo,
                     Environment env) {
        for (Sede s : Sede.sucursales()) {
            crearPool(s.getClave(), urlSucursales, s.getBase(), env);
        }
        crearPool("corp", urlCorporativo, Sede.CORPORATIVO.getBase(), env);
    }

    private void crearPool(String clave, String url, String base, Environment env) {
        String contrasena = env.getProperty("nexo.bd.clave." + clave, "");
        if (contrasena.isBlank()) {
            log.warn("Sin clave para svc_app_{}: definir la variable de entorno correspondiente.", clave);
        }
        HikariConfig c = new HikariConfig();
        c.setPoolName("nexo-" + clave);
        c.setJdbcUrl(url + ";databaseName=" + base + ";applicationName=NexoGest");
        c.setUsername("svc_app_" + clave);
        c.setPassword(contrasena);
        c.setMaximumPoolSize(4);
        c.setMinimumIdle(0);
        c.setConnectionTimeout(5_000);
        c.setInitializationFailTimeout(-1);   // la app arranca aunque una base no responda
        HikariDataSource ds = new HikariDataSource(c);
        pools.put(clave, ds);
        plantillas.put(clave, new JdbcTemplate(ds));
    }

    /** Plantilla de la cuenta de servicio, sin actuar como empleado (solo para el inicio de sesión). */
    public JdbcTemplate servicio(String clave) {
        JdbcTemplate t = plantillas.get(clave);
        if (t == null) throw new IllegalArgumentException("Base desconocida: " + clave);
        return t;
    }

    /** Consulta ejecutada como el empleado. Devuelve filas como mapas columna-valor. */
    public List<Map<String, Object>> consultar(String clave, String empleado, String sql, Object... args) {
        String lote = "SET NOCOUNT ON; EXECUTE AS USER = ?; " + sql + "; REVERT;";
        List<Map<String, Object>> filas = servicio(clave).queryForList(lote, conEmpleado(empleado, args));
        // Fechas legibles en pantalla: 2026-12-03 04:20 (sin segundos ni milisegundos)
        for (Map<String, Object> f : filas) {
            f.replaceAll((k, v) -> v instanceof java.sql.Timestamp t ? t.toLocalDateTime().format(FECHA) : v);
        }
        return filas;
    }

    private static final java.time.format.DateTimeFormatter FECHA =
            java.time.format.DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm");

    /** Una sola fila (o null) ejecutada como el empleado. */
    public Map<String, Object> consultarUna(String clave, String empleado, String sql, Object... args) {
        List<Map<String, Object>> filas = consultar(clave, empleado, sql, args);
        return filas.isEmpty() ? null : filas.get(0);
    }

    private static Object[] conEmpleado(String empleado, Object... args) {
        List<Object> todos = new ArrayList<>(args.length + 1);
        todos.add(empleado);
        for (Object a : args) todos.add(a);
        return todos.toArray();
    }

    @Override
    public void destroy() {
        pools.values().forEach(HikariDataSource::close);
    }
}
