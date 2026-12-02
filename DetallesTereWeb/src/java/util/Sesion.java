package util;

import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpSession;
import modelo.Usuario;

/**
 * Acceso centralizado al usuario autenticado en la sesión.
 *
 * Antes cada controlador volvía a leer y castear el atributo "usuario"
 * (y cuatro repetían el mismo método esAdministrador). Aquí se concentra
 * esa lógica: los controladores solo preguntan quién es el usuario y si es
 * administrador, y la sesión deja de tocarse desde varios lugares.
 */
public final class Sesion {

    /** Atributo de sesión que guarda el usuario autenticado. */
    public static final String ATRIBUTO_USUARIO = "usuario";

    private Sesion() {
    }

    /**
     * Usuario autenticado de la petición, o {@code null} si la sesión no
     * existe o no contiene un usuario válido. No crea la sesión.
     */
    public static Usuario usuario(HttpServletRequest req) {
        return usuario(req.getSession(false));
    }

    /**
     * Usuario guardado en la sesión dada, o {@code null} si la sesión es
     * nula o el atributo no es un {@link Usuario}.
     */
    public static Usuario usuario(HttpSession sesion) {
        if (sesion == null) {
            return null;
        }
        Object valor = sesion.getAttribute(ATRIBUTO_USUARIO);
        return (valor instanceof Usuario) ? (Usuario) valor : null;
    }

    /**
     * {@code true} si la petición viene de una sesión con un usuario de
     * rol administrador. Complementa al filtro RequiereAdministrador
     * (defensa en profundidad dentro del propio controlador).
     */
    public static boolean esAdministrador(HttpServletRequest req) {
        Usuario u = usuario(req);
        return u != null && u.isAdmin();
    }
}
