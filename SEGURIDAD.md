# SEGURIDAD — hallazgos de la auditoría (rama JSP)

Estado de los hallazgos de seguridad del sistema **DetallesTereWeb** y cómo
quedaron resueltos. Corresponde a la rama `JSP` del curso de **Ingeniería de
Software** (UPSJB). Ninguna clave real aparece en este documento ni en el
repo: las credenciales viven solo en `C:\xampp\tomcat\bin\setenv.bat` y en
`C:\xampp\tomcat\conf\server.xml` (ambos fuera del repositorio).

## Resumen

| Hallazgo | Qué era | Estado | Solución |
|---|---|---|---|
| **H1** | La aplicación conectaba a SQL Server como `sa` | ✅ Resuelto | Login dedicado `detallestere` con permisos mínimos (DB) + `setenv.bat` |
| **H3** | El sitio se servía solo por HTTP, sin HTTPS | ✅ Resuelto | Puerto 8443 con certificado autofirmado (`keytool`) + cookie de sesión `Secure` |
| **H4** | Un empleado podía operar sobre pedidos ajenos y abonar de más en el servidor | ✅ Resuelto | Validación de propiedad y tope de abono en `PedidoServlet` (commit `eb1956d`) |
| **H6** | Credenciales legibles por cualquier usuario del equipo | ✅ Resuelto | `icacls` restringe `setenv.bat` y el almacén de claves a Administradores/SYSTEM/usuario |
| **H9** | Fuerza bruta sin límite efectivo en el login | ✅ Resuelto | Límite por usuario e IP con backoff exponencial en `LoginServlet` (commit `a30a572`) |

---

## H1 — login dedicado en lugar de `sa`

La app no debe usar la cuenta `sa` (superusuario, dueña de toda la
instancia). Se creó un login dedicado con permisos **solo sobre
`DetallesTereDB`**:

```sql
-- En master (administrador)
CREATE LOGIN detallestere WITH PASSWORD = '<clave-fuerte>',
     CHECK_POLICY = ON, DEFAULT_DATABASE = DetallesTereDB;
-- En DetallesTereDB
CREATE USER detallestere FOR LOGIN detallestere;
ALTER ROLE db_datareader ADD MEMBER detallestere;
ALTER ROLE db_datawriter ADD MEMBER detallestere;
```

`setenv.bat` quedó con `-DDB_USER=detallestere` (antes: `sa`). Verificado:
el login funciona de extremo a extremo contra las 22 tablas.

> La cuenta `sa` sigue habilitada solo para administración manual de la
> base de datos. Recomendación: rotar su contraseña y desactivarla cuando
> el sistema pase a producción (ver *Pendientes*).

---

## H3 — HTTPS en el puerto 8443

**1. Certificado autofirmado** generado con `keytool` del JDK 25
(`C:\Program Files\Eclipse Adoptium\jdk-25.0.5.8-hotspot\bin\keytool.exe`):

```powershell
keytool -genkeypair -alias localhost -keyalg RSA -keysize 2048 `
  -validity 3650 -storetype JKS `
  -keystore C:\xampp\tomcat\conf\localhost-rsa.jks `
  -storepass <clave-del-almacen> -keypass <clave-del-almacen> `
  -dname "CN=localhost, OU=DetallesTere, O=UPSJB, L=Ica, ST=Ica, C=PE" `
  -ext "SAN=dns:localhost,ip:127.0.0.1"
```

**2. Conector SSL activado** en `C:\xampp\tomcat\conf\server.xml`
(el que venía comentado, puerto 8443, protocolo NIO):

```xml
<Connector port="8443" protocol="org.apache.coyote.http11.Http11NioProtocol"
           maxThreads="150" SSLEnabled="true" maxParameterCount="1000">
    <SSLHostConfig>
        <Certificate certificateKeystoreFile="conf/localhost-rsa.jks"
                     certificateKeystorePassword="<clave-del-almacen>"
                     type="RSA" />
    </SSLHostConfig>
</Connector>
```

**3. Cookie de sesión segura** en
`DetallesTereWeb/web/WEB-INF/web.xml` (commit en esta rama):

```xml
<cookie-config>
    <http-only>true</http-only>
    <secure>true</secure>
</cookie-config>
```

Con esto la sesión solo se transmite por TLS. Los navegadores aceptan
cookies `Secure` sobre `http://localhost` (origen de confianza), así que el
acceso de desarrollo en 8080 sigue funcionando; si se entra desde otro
dispositivo por IP o nombre, hay que usar **https://\<equipo\>:8443**.

**Verificación:** `https://localhost:8443/DetallesTereWeb/login` carga y el
login completa (302 → `/panel`), y el login por `http://localhost:8080`
también entra al panel en un navegador real.

> El certificado es autofirmado: el navegador avisa la primera vez (se acepta
> una vez o se importa la excepción). Vale 10 años desde el 02/12/2026.

---

## H6 — permisos de archivos con credenciales

Los archivos que contienen secretos se restringieron al usuario actual,
`Administradores` y `SYSTEM`, quitando la herencia (antes cualquier usuario
del equipo los leía):

```powershell
$userSid = (whoami /user | Select-String 'S-1-5-21-\S+').Matches[0].Value
icacls C:\xampp\tomcat\bin\setenv.bat /inheritance:r `
  /grant:r "*${userSid}:(F)" "*S-1-5-32-544:(F)" "*S-1-5-18:(F)"
icacls C:\xampp\tomcat\conf\localhost-rsa.jks /inheritance:r `
  /grant:r "*${userSid}:(F)" "*S-1-5-32-544:(F)" "*S-1-5-18:(F)"
```

> `server.xml` guarda la clave del almacén; su ACL no se pudo cambiar sin
> elevación (Windows solo concede `Modify` a usuarios autentificados), pero
> el archivo `.jks` con la clave privada ya está restringido. Para cerrar
> del todo, ejecutar el segundo comando de arriba con una terminal elevada
> sobre `server.xml`.

---

## H4 y H9 — ya corregidos en código

- **H9 (fuerza bruta):** `LoginServlet` limita a 5 fallos por usuario+IP en
  15 minutos y 20 fallos por IP en la misma ventana, con backoff
  exponencial (2 s, 4 s, 8 s … 60 s) desde el cuarto fallo. Commit
  `a30a572`.
- **H4 (autorización en pedidos):** `PedidoServlet` valida en el servidor
  que el pedido pertenezca al usuario en sesión y que ningún abono supere
  el saldo pendiente (antes se confiaba en lo que mandaba el cliente).
  Commit `eb1956d`.

Se suman las protecciones que ya traía el sistema: contraseñas con BCrypt
(cost 10), token CSRF en todos los POST con rotación tras el login,
cabeceras anti-clickjacking/sniffing, roles (403 a empleados en módulos de
administración), sesión que expira a los 30 minutos y comparación de
tiempo de respuesta en el login para no revelar usuarios existentes.

---

## Verificación rápida

```powershell
# Puertos
Test-NetConnection localhost -Port 8080   # HTTP
Test-NetConnection localhost -Port 8443   # HTTPS

# Login por HTTPS (PowerShell 7)
$base = 'https://localhost:8443/DetallesTereWeb'
$r = Invoke-WebRequest "$base/login" -SkipCertificateCheck -SessionVariable s -UseBasicParsing
$t = [regex]::Match($r.Content, 'name="csrfToken"\s+value="([^"]+)"').Groups[1].Value
Invoke-WebRequest "$base/login" -SkipCertificateCheck -WebSession $s -Method Post -SkipHttpErrorCheck `
  -Body @{csrfToken=$t; username='admin'; password='<clave-del-admin>'}
```

---

## Pendientes (recomendados, no urgentes)

1. **Restringir `server.xml`** con `icacls` desde una terminal elevada
   (mismo comando del H6).
2. **Deshabilitar `sa`** (`ALTER LOGIN sa DISABLE`) una vez confirmado que
   nadie la usa, o al menos rotarle la contraseña.
3. **Forzar HTTPS en todas las rutas** agregando una restricción de
   transporte en `web.xml` (`<transport-guarantee>CONFIDENTIAL</...>`):
   redirige 8080 → 8443 automáticamente. Se deja opcional porque rompe las
   pruebas que usan `http://localhost:8080` (EXPORTAR.md, guías).
4. **Copias de respaldo diarias** de `DetallesTereDB` (ver DB.tex,
   recomendaciones).
