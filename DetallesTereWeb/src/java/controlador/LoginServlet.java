package controlador;

import java.io.IOException;
import java.util.concurrent.ConcurrentHashMap;
import javax.servlet.ServletException;
import javax.servlet.annotation.WebServlet;
import javax.servlet.http.HttpServlet;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;
import javax.servlet.http.HttpSession;
import modelo.Usuario;
import dao.UsuarioDAO;
import filtro.CsrfFilter;

/**
 * Controlador de autenticación. Muestra y procesa el login.
 *
 * Protecciones de la Fase 7 / auditoría (H9):
 *  - Límite de intentos fallidos (5 en 15 minutos por usuario+IP).
 *  - Límite por dirección IP (20 fallos en la ventana) para frenar ataques
 *    que rotan usuarios desde un mismo origen.
 *  - Backoff exponencial a partir del 4.º fallo: 2 s, 4 s, 8 s ... 60 s.
 *  - Rotación del token CSRF tras autenticarse (session fixation).
 *  - Destino validado contra una ruta conocida (anti open-redirect).
 */
@WebServlet(name = "LoginServlet", urlPatterns = {"/login"})
public class LoginServlet extends HttpServlet {

    private final UsuarioDAO usuarioDAO = new UsuarioDAO();

    /** Intentos fallidos permitidos por usuario antes de bloquear. */
    static final int MAX_INTENTOS = 5;
    /** Fallos permitidos por dirección IP en la misma ventana. */
    static final int MAX_POR_IP = 20;
    /** Ventana de tiempo del bloqueo, en milisegundos (15 min). */
    static final long VENTANA_MS = 15 * 60 * 1000L;
    /** Fallos tras los cuales empieza el backoff. */
    static final int FALLOS_SIN_BACKOFF = 3;
    /** Backoff: 2 s tras el 4.º fallo, duplicando hasta el tope. */
    static final long BACKOFF_INICIAL_MS = 2000L;
    static final long BACKOFF_MAX_MS = 60 * 1000L;

    /**
     * Intentos fallidos por "usuario|ip" y por "ip". Cada registro es
     * {fallos, inicioDeVentana, ultimoFallo}. Se purgan solos al consultar:
     * solo se conserva lo caído dentro de la ventana.
     */
    private static final ConcurrentHashMap<String, long[]> INTENTOS =
            new ConcurrentHashMap<>();
    private static final ConcurrentHashMap<String, long[]> INTENTOS_IP =
            new ConcurrentHashMap<>();

    @Override
    protected void doGet(HttpServletRequest req, HttpServletResponse resp)
            throws ServletException, IOException {
        // Si ya tiene sesión, ir al panel
        HttpSession sesion = req.getSession(false);
        if (sesion != null && sesion.getAttribute("usuario") instanceof Usuario) {
            resp.sendRedirect(req.getContextPath() + "/panel");
            return;
        }
        req.getRequestDispatcher("/WEB-INF/vistas/login.jsp").forward(req, resp);
    }

    @Override
    protected void doPost(HttpServletRequest req, HttpServletResponse resp)
            throws ServletException, IOException {
        req.setCharacterEncoding("UTF-8");
        String username = req.getParameter("username");
        String password = req.getParameter("password");
        String destino = req.getParameter("destino");
        String ip = req.getRemoteAddr();
        String clave = claveIntento(req, username);

        String aviso = mensajeDeBloqueo(clave, ip);
        if (aviso != null) {
            req.setAttribute("error", aviso);
            req.setAttribute("username", username == null ? "" : username);
            req.getRequestDispatcher("/WEB-INF/vistas/login.jsp").forward(req, resp);
            return;
        }

        Usuario u = usuarioDAO.login(username, password);
        if (u == null) {
            registrarFallo(clave, ip);
            req.setAttribute("error", "Usuario o contraseña incorrectos.");
            req.setAttribute("username", username == null ? "" : username);
            req.getRequestDispatcher("/WEB-INF/vistas/login.jsp").forward(req, resp);
            return;
        }

        INTENTOS.remove(clave);

        HttpSession sesion = req.getSession(true);
        req.changeSessionId();                       // anti session fixation
        sesion.setAttribute("usuario", u);
        CsrfFilter.rotar(sesion);                    // token nuevo tras el login

        // Ir a la ruta pedida o al panel (solo destinos internos válidos)
        if (destinoValido(destino)) {
            resp.sendRedirect(req.getContextPath() + destino);
        } else {
            resp.sendRedirect(req.getContextPath() + "/panel");
        }
    }

    // ------------------------------------------------------------------
    // Límite de intentos (H9): por usuario+IP, por IP y con backoff
    // ------------------------------------------------------------------
    private String claveIntento(HttpServletRequest req, String username) {
        String usuario = username == null ? "" : username.trim().toLowerCase();
        return usuario + "|" + req.getRemoteAddr();
    }

    /** null si se puede intentar; si no, el mensaje que se muestra al usuario. */
    private String mensajeDeBloqueo(String clave, String ip) {
        long ahora = System.currentTimeMillis();

        // Tope por dirección IP (atacante que rota usuarios)
        long[] porIp = INTENTOS_IP.get(ip);
        if (porIp != null) {
            if (ahora - porIp[1] >= VENTANA_MS) {
                INTENTOS_IP.remove(ip, porIp);
            } else if (porIp[0] >= MAX_POR_IP) {
                return "Demasiados intentos desde esta dirección. "
                        + "Vuelve a intentarlo en unos minutos.";
            }
        }

        long[] registro = INTENTOS.get(clave);
        if (registro == null) {
            return null;
        }
        if (ahora - registro[1] >= VENTANA_MS) {
            INTENTOS.remove(clave, registro);
            return null;
        }
        if (registro[0] >= MAX_INTENTOS) {
            return "Demasiados intentos fallidos. "
                    + "Vuelve a intentarlo en unos minutos.";
        }
        // Backoff exponencial a partir del 4.º fallo: 2 s, 4 s, 8 s ... 60 s
        if (registro[0] > FALLOS_SIN_BACKOFF) {
            int exponente = (int) Math.min(registro[0] - FALLOS_SIN_BACKOFF - 1, 5);
            long espera = Math.min(BACKOFF_INICIAL_MS << exponente, BACKOFF_MAX_MS);
            long desdeUltimoFallo = ahora - registro[2];
            if (desdeUltimoFallo < espera) {
                long segundos = (espera - desdeUltimoFallo + 999) / 1000;
                return "Espera " + segundos + " segundo" + (segundos == 1 ? "" : "s")
                        + " antes de volver a intentar.";
            }
        }
        return null;
    }

    private void registrarFallo(String clave, String ip) {
        long ahora = System.currentTimeMillis();
        INTENTOS.compute(clave, (k, r) ->
                (r == null || ahora - r[1] >= VENTANA_MS)
                        ? new long[]{1, ahora, ahora}
                        : new long[]{r[0] + 1, r[1], ahora});
        INTENTOS_IP.compute(ip, (k, r) ->
                (r == null || ahora - r[1] >= VENTANA_MS)
                        ? new long[]{1, ahora, ahora}
                        : new long[]{r[0] + 1, r[1], ahora});
    }

    // ------------------------------------------------------------------
    // Destino: solo rutas internas conocidas del sistema
    // ------------------------------------------------------------------
    private static final String[] RUTAS_PERMITIDAS = {
        "/panel", "/caja", "/venta", "/pedidos", "/inventario",
        "/reportes", "/usuarios", "/ingresos", "/terminos"
    };

    private boolean destinoValido(String destino) {
        if (destino == null || destino.isEmpty() || !destino.startsWith("/")) {
            return false;
        }
        // Sin "//" (protocolo relativo), sin ":" ni "\" (variantes de open
        // redirect) y sin saltos de ruta.
        if (destino.startsWith("//") || destino.contains(":")
                || destino.contains("\\") || destino.contains("..")) {
            return false;
        }
        String ruta = destino.split("\\?", 2)[0];
        for (String permitida : RUTAS_PERMITIDAS) {
            if (ruta.equals(permitida) || ruta.startsWith(permitida + "/")) {
                return true;
            }
        }
        return false;
    }
}
