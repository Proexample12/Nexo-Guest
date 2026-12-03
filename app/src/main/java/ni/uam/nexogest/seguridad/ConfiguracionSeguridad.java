package ni.uam.nexogest.seguridad;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.event.EventListener;
import org.springframework.http.HttpMethod;
import org.springframework.security.authentication.event.AbstractAuthenticationFailureEvent;
import org.springframework.security.authentication.event.AuthenticationSuccessEvent;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.WebAuthenticationDetails;

/**
 * Primera barrera: la aplicación solo muestra a cada perfil sus pantallas.
 * Segunda barrera: SQL Server, que aplica los permisos del rol del empleado.
 */
@Configuration
public class ConfiguracionSeguridad {

    private static final Logger log = LoggerFactory.getLogger(ConfiguracionSeguridad.class);

    @Bean
    SecurityFilterChain cadena(HttpSecurity http) throws Exception {
        http.authorizeHttpRequests(a -> a
                        .requestMatchers("/login", "/css/**", "/js/**").permitAll()
                        .requestMatchers("/ventas/**").hasRole("VENDEDOR")
                        .requestMatchers(HttpMethod.POST, "/cobros/**").hasRole("CAJERO")
                        .requestMatchers("/cobros/**").hasAnyRole("CAJERO", "CXC")
                        .requestMatchers("/inventario/**").hasRole("INVENTARIO")
                        .requestMatchers("/sucursal/**").hasRole("GERENTE_SUCURSAL")
                        .requestMatchers("/almacen/**").hasRole("ALMACEN")
                        .requestMatchers("/catalogo/**").hasRole("ADMIN_COMERCIAL")
                        .requestMatchers("/reportes/**").hasRole("GERENTE_GENERAL")
                        .requestMatchers("/auditoria/**").hasRole("AUDITOR")
                        .anyRequest().authenticated())
                .formLogin(f -> f.loginPage("/login").defaultSuccessUrl("/", true).permitAll())
                .logout(l -> l.logoutSuccessUrl("/login?salir").permitAll())
                .headers(h -> h
                        .contentSecurityPolicy(c -> c.policyDirectives("default-src 'self'; script-src 'self'; "
                                + "style-src 'self' https://fonts.googleapis.com; font-src 'self' https://fonts.gstatic.com"))
                        .frameOptions(f -> f.deny()));
        return http.build();
    }

    @Bean
    PasswordEncoder codificador() {
        return new BCryptPasswordEncoder();
    }

    /** Trazabilidad de accesos a la aplicación: quién, desde qué IP y con qué resultado. */
    @EventListener
    public void exito(AuthenticationSuccessEvent e) {
        log.info("Inicio de sesión: {} desde {}", e.getAuthentication().getName(), ip(e.getAuthentication().getDetails()));
    }

    @EventListener
    public void fallo(AbstractAuthenticationFailureEvent e) {
        log.warn("Inicio de sesión fallido: {} desde {}", e.getAuthentication().getName(), ip(e.getAuthentication().getDetails()));
    }

    private static String ip(Object detalles) {
        return detalles instanceof WebAuthenticationDetails w ? w.getRemoteAddress() : "?";
    }
}
