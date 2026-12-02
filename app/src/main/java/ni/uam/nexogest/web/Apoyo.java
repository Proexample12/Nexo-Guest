package ni.uam.nexogest.web;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.http.HttpServletRequest;
import ni.uam.nexogest.datos.ErroresSql;
import org.springframework.dao.DataAccessException;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Supplier;

/** Utilidades compartidas por los controladores. */
final class Apoyo {

    private static final ObjectMapper JSON = new ObjectMapper();

    private Apoyo() {}

    /** IP de origen que se guarda en aud.Operacion (identifica la red, no a la persona). */
    static String ip(HttpServletRequest req) {
        String ip = req.getRemoteAddr();
        return ip == null ? null : ip.substring(0, Math.min(45, ip.length()));
    }

    /** Arma el JSON de líneas [{"ProductoId":1,"<campo>":n}] ignorando filas vacías. */
    static String lineas(List<Integer> productos, List<Integer> cantidades, String campo) {
        List<Map<String, Object>> l = new ArrayList<>();
        if (productos != null && cantidades != null) {
            for (int i = 0; i < Math.min(productos.size(), cantidades.size()); i++) {
                Integer p = productos.get(i), c = cantidades.get(i);
                if (p == null || c == null) continue;
                Map<String, Object> m = new LinkedHashMap<>();
                m.put("ProductoId", p);
                m.put(campo, c);
                l.add(m);
            }
        }
        try {
            return JSON.writeValueAsString(l);
        } catch (JsonProcessingException e) {
            throw new IllegalStateException(e);
        }
    }

    /** Ejecuta una operación y deja el resultado (mensaje u error de la base) para la siguiente página. */
    static void ejecutar(RedirectAttributes flash, Supplier<String> operacion) {
        try {
            flash.addFlashAttribute("ok", operacion.get());
        } catch (DataAccessException e) {
            flash.addFlashAttribute("error", ErroresSql.mensaje(e));
        }
    }

    /** Agrupa filas por una columna, conservando el orden. */
    static Map<Object, List<Map<String, Object>>> agrupar(List<Map<String, Object>> filas, String columna) {
        Map<Object, List<Map<String, Object>>> g = new LinkedHashMap<>();
        for (Map<String, Object> f : filas) {
            g.computeIfAbsent(f.get(columna), k -> new ArrayList<>()).add(f);
        }
        return g;
    }

    /** Lectura que no interrumpe la página si una base no responde. */
    static List<Map<String, Object>> leer(Map<String, Object> modelo, String aviso, Supplier<List<Map<String, Object>>> consulta) {
        try {
            return consulta.get();
        } catch (DataAccessException e) {
            modelo.put("aviso", aviso + " " + ErroresSql.mensaje(e));
            return List.of();
        }
    }
}
