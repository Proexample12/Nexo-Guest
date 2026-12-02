package ni.uam.nexogest;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.autoconfigure.jdbc.DataSourceAutoConfiguration;

/**
 * NexoGest: aplicación de gestión comercial para usuarios finales.
 * Capa de presentación (Thymeleaf) + lógica (Spring) en el mismo backend;
 * las credenciales SQL nunca llegan al navegador.
 * Los pools de conexión a las cinco bases se crean en {@link ni.uam.nexogest.datos.BaseDatos},
 * por eso se excluye el DataSource automático de Spring Boot.
 */
@SpringBootApplication(exclude = DataSourceAutoConfiguration.class)
public class NexoGestApplication {
    public static void main(String[] args) {
        SpringApplication.run(NexoGestApplication.class, args);
    }
}
