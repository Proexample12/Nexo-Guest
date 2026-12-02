package ni.uam.nexogest.datos;

import org.springframework.dao.DataAccessException;

import java.sql.SQLException;

/** Convierte los errores de SQL Server en mensajes para el usuario final. */
public final class ErroresSql {

    private ErroresSql() {}

    public static String mensaje(DataAccessException e) {
        Throwable causa = e.getMostSpecificCause();
        if (causa instanceof SQLException sql) {
            int n = sql.getErrorCode();
            if (n >= 50000) {
                return sql.getMessage();                  // reglas de negocio (THROW 500xx en español)
            }
            if (n == 229 || n == 230 || n == 15247) {
                return "La base de datos denegó la operación para tu perfil (error " + n + ").";
            }
            if (n == 547 || n == 2627 || n == 2601) {
                return "La operación viola una regla de integridad de la base (error " + n + ").";
            }
            return "Error de base de datos " + n + ". Si persiste, avisa al DBA.";
        }
        return "No se pudo conectar con la base de datos. Intenta de nuevo o avisa al DBA.";
    }
}
