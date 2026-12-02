package ni.uam.nexogest.web;

import ni.uam.nexogest.seguridad.UsuarioNexo;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;

@Controller
public class InicioControlador {

    @GetMapping("/login")
    public String login() {
        return "login";
    }

    @GetMapping("/")
    public String inicio(@AuthenticationPrincipal UsuarioNexo u, Model modelo) {
        modelo.addAttribute("u", u);
        return "inicio";
    }
}
