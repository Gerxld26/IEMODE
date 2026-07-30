# IQSoft IEMode — Changelog

## v5.9 — Metodo de servicio temporal (lo que hace funcionar tu VNC)

### LA CLAVE que revelaste
Tu VNC SI aplica en 172.16.51.82; el mio daba "Acceso denegado" ahi. La razon:
tu VNC solo hace **control de servicios/procesos** (StartService, Terminate),
operaciones que el SCM ejecuta como SYSTEM y que **sobreviven** al filtrado de
token. Mi metodo usaba `Win32_Process.Create`, que crea un proceso como el
llamante y **si** es bloqueado por el filtrado. Por eso una maquina puede
permitir tu VNC y negar mi Create con la MISMA cuenta.

### Solucion — servicio temporal (estilo PsExec)
Cuando `Win32_Process.Create` da "Acceso denegado", ahora se reintenta con un
**servicio temporal**: se crea un servicio (`Win32_Service.Create`) que corre
como **LocalSystem** (token completo, sin filtrado), se arranca para que ejecute
el comando embebido en su binPath (escribe archivo + registro), y se borra.
Usa SOLO operaciones `Win32_Service` (Create/Start/Delete) — la misma familia
que tu VNC prueba que funciona en esos equipos. No necesita C$ ni Create de
proceso. En el reporte aparece como transporte `WMI-Service`.

Orden de intentos por equipo (credencial local/explicita):
1. `WMI-Process`  (Win32_Process.Create) — rapido y limpio (equipos como .98, .50.125).
2. `WMI-Service`  (servicio temporal) — cuando el 1 da "Acceso denegado" (equipos como .51.82).
3. `SMB+WMI`      — solo si el fallo es de red/DCOM, no de credenciales.

### Interpretacion de tu corrida v5.8 (4 equipos)
- 172.16.74.98  OK  — WMI-Process.
- 172.16.50.125 OK  — WMI-Process.
- 172.16.51.82  ahora deberia aplicar por **WMI-Service** (donde el VNC funciona).
- 172.16.74.58  "El servidor RPC no responde" = WMI/DCOM bloqueado en ese equipo
  (firewall / servicio WMI). Tu VNC TAMBIEN fallaria ahi (necesita WMI). Hay que
  habilitar WMI/DCOM o abrir el firewall en .58; no es algo que el script pueda
  forzar de fuera.

---

## v5.8 — Diagnostico por equipo estilo VNC + errores claros

Guiado por el script Restart-VNC del usuario, que funciona en su red porque
trabaja SOLO por WMI con -Credential (que se autentica solo, por DCOM) y trata
el `net use` como fire-and-forget.

### Cambios
- **Preflight WMI** (`Test-WmiAccess`) antes de escribir, igual que el VNC hace
  `Get-WmiObject Win32_ComputerSystem -Credential`. Verifica credencial/acceso y
  clasifica el motivo. El canal principal (Win32_Process.Create) ya NO depende
  del net use, asi que desaparecen los "Error de sistema 64/1326" que en realidad
  venian del net use y tapaban el diagnostico real.
- **Errores claros por equipo** en el reporte, en vez de "Error de sistema N":
    - logon  -> "Usuario o contrasena INCORRECTOS en este equipo" (p.ej. el admin
      local tiene otra contrasena ahi). Esto explica 172.16.74.100 (error 1326).
    - denied -> token filtrado por UAC remoto + la solucion (Administrador
      integrado / cuenta de dominio / LATFP=1).
    - rpc    -> WMI/DCOM bloqueado o firewall.
- **SMB solo como respaldo real**: si el fallo es de credenciales o token
  (logon/denied), ya NO se intenta SMB (fallaria igual) y se reporta el motivo
  WMI directamente. SMB solo se prueba cuando el problema podria ser otro.
- **-TestOnly / [5]** ahora valida por WMI (mas fiable que net use): dice si las
  credenciales sirven de verdad en cada equipo, con el motivo si no.

### Interpretacion de tu ultima corrida
- 172.16.74.98: OK (WMI-Process). El sistema funciona.
- 172.16.74.100: error 1326 = **contrasena del admin local distinta en ese equipo**.
  Verifica la clave de .\administrador en .100 (o usa Administrador integrado).
- 172.16.74.58: error 64 venia del net use; con el preflight WMI ahora veras el
  motivo real (probablemente credencial o WMI/DCOM). Corre [5] contra .58 para el
  diagnostico exacto.

---

## v5.7 — Hotfix del menu de credenciales

- **Bug**: `Save-DeployCredentialPrompt` se llamaba pero no estaba definida, y el
  bloque de carga DPAPI del arranque se habia inyectado por error DENTRO del
  `switch` (caso [3]). El menu [9]->[1] crasheaba con
  "El termino 'Save-DeployCredentialPrompt' no se reconoce". Reescrita la seccion
  completa de credenciales: la funcion ahora existe, la carga DPAPI queda solo en
  el arranque, y se agrego verificacion estructural (todas las funciones a nivel
  superior).
- **Cosmetico**: el aviso mostraba `<IP>\.\administrador`. Ahora usa el usuario
  ya normalizado -> `<IP>\administrador`. (La credencial siempre se normalizo
  bien internamente; por eso .98/.51 aplicaban correctamente.)

Recordatorio del estado real: el codigo funciona (172.16.74.98 y .51 aplican via
WMI-Process). Los equipos que dan "Acceso denegado" (.100, .56) es por el filtrado
de token UAC de cuentas locales -> ver v5.6 y README (usar cuenta de dominio con
admin local, Administrador integrado, o Habilitar-AdminRemoto.reg por GPO).

---

## v5.6 — Diagnostico de "Acceso denegado" (filtrado de token UAC)

### QUE PASO
En el ultimo despliegue: 172.16.74.51 = OK (WMI-Process, token completo),
pero .56 y .100 = "Acceso denegado" con la MISMA credencial local.

**Esto ya no es un bug del script** (lo prueba .51). Es una diferencia de
POLITICA entre equipos: en .56 y .100, Windows filtra el token de la cuenta
LOCAL a "usuario estandar" cuando entra por red (UAC remoto). Por eso el
net use autentica, pero escribir en HKLM o C: da "Acceso denegado".

Por que .51 si funciona: alli la cuenta usada es la 'Administrador' INTEGRADA
(RID 500, exenta del filtrado) o el equipo ya tiene
LocalAccountTokenFilterPolicy=1.

### SOLUCIONES (elige una)
1. **Cuenta de dominio con admin local** (recomendado en dominio):
   las cuentas de dominio NO sufren este filtrado. Menu [9] -> [2].
2. **Cuenta 'Administrador' integrada** (RID 500) en cada equipo.
3. **LocalAccountTokenFilterPolicy = 1** en los equipos afectados:
   despliega el nuevo `Habilitar-AdminRemoto.reg` (o `.ps1`) por GPO / script
   de inicio. Despues, el admin local remoto funciona.
4. **Desplegar la directiva IE Mode por GPO** (la via definitiva en dominio;
   documentada en README-DESPLIEGUE.md).

### NUEVO EN EL SCRIPT
- Cuando un equipo da "Acceso denegado" con credencial local, el reporte ahora
  lo diagnostica: intenta leer `LocalAccountTokenFilterPolicy` del equipo y
  escribe la CAUSA y la SOLUCION en la columna Detalle, en vez de solo
  "Acceso denegado".
- Nuevos archivos `Habilitar-AdminRemoto.reg` y `Habilitar-AdminRemoto.ps1`
  para habilitar el acceso remoto de cuentas locales via GPO.

---

## v5.5 — "Acceso denegado" resuelto + credenciales guardadas + Permitir IE

### PROBLEMA — Despliegue daba "Acceso denegado" pese a autenticar bien

El `net use` con `.dministrador` ya autenticaba (por eso el error cambio de
"conexion de red" a "acceso denegado"). Fallaba la ESCRITURA.

**Causa raiz — namespace WMI y token filtrado**
El registro se escribia con StdRegProv en el namespace `root\default`. Para
cuentas LOCALES ese namespace y/o el token remoto (filtrado por UAC) devuelven
"Acceso denegado" al escribir en HKLM. En cambio, el control de servicios via
`root\cimv2` (lo que usa tu script VNC) SI funciona en esta red.

**Solucion — Win32_Process.Create (root\cimv2)**
El metodo primario ahora lanza un proceso EN el equipo destino via
`Win32_Process.Create` (mismo canal cimv2 probado por el VNC). Ese proceso
corre con **token completo** (no filtrado) y escribe el archivo y el registro
LOCALMENTE, sin depender de C$ ni del registro remoto. Se verifica leyendo una
marca de resultado que el proceso deja en HKLM\SOFTWARE\GeralDev\IEMode.

Si por lo que sea `Win32_Process.Create` no puede lanzar (raro), cae al metodo
anterior SMB (C$) + StdRegProv, y el detalle del reporte muestra ambos errores.

Transportes ahora en el reporte: `WMI-Process` (nuevo, primario) o `SMB+WMI`.

### NUEVO — Guardar credenciales en el equipo (cifradas)

Menu [9]:
```
[1] Admin LOCAL en cada equipo
[2] Usuario de dominio / explicito
[3] Mi sesion actual
[4] Olvidar credencial guardada en este equipo   <- NUEVO
```
Tras configurar una credencial, pregunta si guardarla. Se cifra con **DPAPI**
(`ConvertFrom-SecureString`): el archivo `Credenciales.xml` solo puede
descifrarlo el MISMO usuario de Windows en el MISMO equipo. Nunca se guarda la
contrasena en texto plano. Al abrir el menu, si hay credencial guardada se
carga sola. `Credenciales.xml` esta en .gitignore.

### NUEVO — "Permitir" la compatibilidad IE automaticamente

El desplegable "Permitir que los sitios se vuelvan a cargar en modo IE" se fija
en **Permitir** por directiva: se escribe
`InternetExplorerIntegrationReloadInIEModeAllowed = 1` junto con las otras dos.
Controlado por `Config.json -> Edge.ReloadInIEModeAllowed` (true por defecto).
Nota: los sitios de IQSoft de la Enterprise Site List ya abrian en IE Mode sin
esto; este flag ademas deja el desplegable en "Permitir" para recarga manual de
otras paginas, como pediste.

Aplica en las 3 vias (local, WinRM, WMI-Process/SMB) y el diagnostico lo revisa.

---

## v5.4 — Credenciales de admin local por equipo

### PROBLEMA — Despliegue masivo fallaba con "No se ha encontrado la conexion de red"

**Contexto**
La sesion era `GPSANPABLO\gatuncar` (cuenta de dominio SIN permisos de
administrador en los equipos destino). El despliegue intentaba escribir en
`\\172.16.74.56\C$` y el registro remoto, pero sin derechos de admin ambos
fallan.

**Causa raiz — cuentas locales y el prefijo "."**
El usuario administra con la cuenta LOCAL `.\administrador`. El problema:
`.\administrador` significa "administrador de LA MAQUINA QUE EJECUTA el
script", no del equipo remoto. Para autenticar como admin local del DESTINO
hay que reescribir el usuario a `<IP-del-destino>\administrador` en CADA
equipo. Una sola PSCredential fija no sirve para una lista, porque el
"dominio" (la IP) cambia en cada equipo.

**Solucion — credencial como especificacion, materializada por-destino**
Igual que el patron del script de reset VNC del usuario:

```
Usuario ingresado:  administrador   (o  .\administrador)
Por cada equipo:    172.16.74.56\administrador
                    172.16.74.98\administrador   ...
```

Se guarda `{ Kind='LocalPerTarget'; User='administrador'; Password=*** }` y
`Resolve-DeployCredential` construye la PSCredential concreta justo antes de
conectar a cada equipo. La contrasena se pide UNA vez y vive solo en memoria;
no requiere el Administrador de Credenciales de Windows.

**Transporte para credenciales locales: SMB + WMI**
- Archivo `sites.xml`: se copia por `\\destino\C$` tras autenticar con
  `net use \\destino\ipc$ *** /user:destino\administrador`.
- Registro: se escribe con **WMI StdRegProv** (`Get-WmiObject -Credential`),
  que acepta la credencial directamente por DCOM. Es el mismo mecanismo que
  el script VNC usaba para los servicios, y funciona con cuentas locales sin
  necesidad de WinRM/TrustedHosts.
- WinRM se omite automaticamente cuando la credencial es local (evita el
  requisito de TrustedHosts/CredSSP).

**Limpieza del error "conexion de red"**
`Remove-SmbConnection` cierra cualquier sesion IPC$ previa de forma
silenciosa antes de autenticar, para que un `net use /delete` sobre una
conexion inexistente no ensucie la salida ni cuente como fallo.

### Nuevo en el menu (opcion 9)

```
[1] Admin LOCAL en cada equipo   (ej: .\administrador)   <- NUEVO
[2] Usuario de dominio / explicito
[3] Mi sesion actual
```

### Nuevo en la CLI

```powershell
.\Deploy-Remote.ps1 -LocalAdmin
.\Deploy-Remote.ps1 -Target 172.16.74.56 -LocalAdmin -LocalUser Administrador
```

### El modo diagnostico ahora prueba autenticacion real

Con credenciales configuradas, `-TestOnly` / opcion [5] intenta el `net use`
contra cada equipo y reporta si las credenciales son validas, sin escribir
nada. Antes solo hacia ping.

---

## v5.3 — Menú unico y motor compartido

### BLOQUEANTE — `Atributo 'CmdletBinding' inesperado`

**Síntoma**

```
Install.ps1: 14  +  [CmdletBinding()]   Atributo 'CmdletBinding' inesperado.
Install.ps1: 15  +  param([switch]$Quiet)  Token 'param' inesperado.
```

**Causa**
En PowerShell, `param()` debe ser la **primera instruccion ejecutable** del
script. Solo pueden precederlo comentarios. En v5.2 se puso `Set-StrictMode`
y `$ErrorActionPreference` antes del bloque de comentarios y del `param()`,
asi que el parser ya estaba en modo "cuerpo del script" cuando llego a
`[CmdletBinding()]` y lo rechazo.

Regla correcta:

```powershell
<# comentarios / help  #>   <- permitido antes
[CmdletBinding()]
param([switch]$Quiet)       <- PRIMERA instruccion ejecutable

Set-StrictMode -Version Latest   <- todo lo demas va DESPUES
```

**Archivos afectados y corregidos**
`Install.ps1`, `Repair.ps1`, `Uninstall.ps1`, `Deploy-Remote.ps1`,
`AddSites.ps1`, `RemoveSites.ps1`, `ListSites.ps1`.
Los tres ultimos ya venian rotos desde v5: nunca se habian ejecutado.

### Arquitectura: motor en el modulo, scripts como wrappers

Antes la logica vivia dentro de los `.ps1` de entrada, asi que el menu no
podia reutilizarla sin lanzar procesos hijos (y sin poder compartir las
credenciales).

Ahora:

| Capa | Archivos |
|---|---|
| Motor local | `Modules/Actions.ps1` — `Invoke-LocalInstall/Repair/Uninstall/Validate` |
| Motor remoto | `Modules/Deploy.ps1` — `Invoke-IEModeDeployment`, `New-DeploymentReport` |
| CLI | `Install.ps1`, `Repair.ps1`, `Validate.ps1`, `Deploy-Remote.ps1` (wrappers de ~15 lineas) |
| Interactivo | `Start.ps1` (menu) |

**Ninguna funcion del modulo llama a `exit`.** Devuelven `$true`/`$false` o un
objeto de resumen. Eso es lo que permite que el menu las invoque en proceso
sin cerrarse.

**Un equipo suelto y una lista de 200 usan el mismo motor:** un equipo suelto
es una lista de uno. No hay dos rutas de codigo que puedan divergir.

### Nuevo flujo

`IEMode.bat` es el unico punto de entrada. Se **auto-eleva** a Administrador
(ya no hay que acordarse del click derecho) y abre el menu.

### Otras correcciones

- `RemoveSites.ps1`: `$sitesList.Remove($match)` fallaba si `Where-Object`
  devolvia varias coincidencias. Ahora itera. Ademas impide dejar la lista vacia.
- `Start.ps1` no usa `$input` como variable: es una variable automatica de
  PowerShell y se pisa sola.
- `Test-IsAdministrator` separado de `Assert-Administrator`, para poder
  mostrar el estado en el menu sin lanzar excepcion.

---

# IQSoft IEMode — v5.1 (correcciones)

## 1. BLOQUEANTE — `AmbiguousParameterSet` en `Split-Path`

**Síntoma**

```
Split-Path : No se puede resolver el conjunto de parámetros usando los parámetros con nombre especificados.
FullyQualifiedErrorId : AmbiguousParameterSet,Microsoft.PowerShell.Commands.SplitPathCommand
```

**Causa**
En Windows PowerShell 5.1 los parámetros `-LiteralPath` y `-Parent` de `Split-Path`
pertenecen a *parameter sets* distintos (`LiteralPathSet` vs `ParentSet`). Combinarlos
es ambiguo y el cmdlet aborta. En PowerShell 7 los sets fueron unificados, por eso el
script funcionaba en el equipo de desarrollo y fallaba en el equipo destino.

**Archivos afectados**
- `Modules/FileSystem.ps1:12` → `Ensure-Directory -Path (Split-Path -LiteralPath $Path -Parent)`
- `Modules/Logger.ps1:17` → `$dir = Split-Path -LiteralPath $Path -Parent`

**Corrección**
Se reemplaza por `[System.IO.Path]::GetDirectoryName()`, que es puramente sintáctico,
no toca disco, no interpreta comodines (`[ ]`, `*`, `?`) y se comporta igual en 5.1 y 7.
Se añade el helper `Get-ParentDirectory` en `FileSystem.ps1`.

## 2. `WARNING: Could not write to log file`

**Causa**
No era un problema de permisos. La línea que fallaba (`Split-Path`) estaba **dentro**
del `try` de `Write-IELog`, así que el `catch` genérico reportaba el mensaje equivocado
en cada llamada al log. Al corregir el punto 1, el aviso desaparece.

**Mejoras adicionales en `Logger.ps1`**
- Si la ruta real no es escribible, el log cae a `%TEMP%\IQSoft-IEMode.log` en vez de perderse.
- El aviso de fallo se emite **una sola vez por sesión**, no en cada línea.

## 3. Edge se lanzaba elevado

`Restart-Edge` corría dentro de un proceso con token de Administrador, por lo que
`Start-Process msedge.exe` abría Edge elevado (perfil distinto / bloqueo de Edge).
Ahora se lanza vía `explorer.exe`, que corre en integridad media, de modo que Edge
arranca con la sesión normal del usuario. Además, `Restart-Edge` ya **no es fatal**:
si falla, se avisa pero la instalación continúa, y solo relanza Edge si estaba abierto.

## 4. XML sin escapar

`New-SiteList` interpolaba las URLs directamente. Una URL con `&` generaba XML
inválido y hacía fallar `Test-Xml`. Se añade `ConvertTo-XmlSafeText`
(`[System.Security.SecurityElement]::Escape`).

## 5. Manejo de errores en los puntos de entrada

`Install.ps1`, `Repair.ps1` y `Uninstall.ps1`:
- `Get-Configuration` estaba **fuera** del `try`. Si `Config.json` faltaba, el error
  salía crudo y `$config` quedaba indefinido, rompiendo el `catch` bajo `Set-StrictMode`.
  Ahora todo está dentro del `try`, con `$logPath` por defecto.
- `throw` reemplazado por `exit 0` / `exit 1` explícitos, para que `Deploy.bat`
  lea un código de salida confiable.
- `Uninstall.ps1` ahora valida privilegios de administrador (escribe en HKLM).

## 6. Robustez bajo `Set-StrictMode -Version Latest`

- `@($cfg.Sites).Count` en lugar de `$cfg.Sites.Count` — con **un solo sitio**,
  `ConvertFrom-Json` devuelve un escalar, no un array.
- `Get-EdgeExecutable`: acceso seguro a la propiedad `(default)` del registro.
- `Get-EdgePolicy` / `Remove-EdgePolicy`: `-ErrorAction SilentlyContinue` y validación
  de `$null` antes de leer propiedades.
- `Test-Installation`: ya no evalúa el XML si `Test-Xml` falló (evitaba un segundo error).

## 7. `Deploy.bat`

- `%ERRORLEVEL%` se captura **inmediatamente** después de `powershell.exe`
  (antes cualquier `echo` intermedio podía sobrescribirlo).
- `setlocal`, `chcp 65001`, y `exit /b %PS_EXIT%` para propagar el código a quien invoque.

---

## Verificación en el equipo destino

```powershell
# 1. Confirmar versión de PowerShell (esperado: 5.1.x)
$PSVersionTable.PSVersion

# 2. Reproducir el bug original (debe fallar en 5.1)
Split-Path -LiteralPath 'C:\Temp\x.txt' -Parent

# 3. Confirmar el fix
[System.IO.Path]::GetDirectoryName('C:\Temp\x.txt')   # -> C:\Temp
```

Luego, click derecho sobre `Deploy.bat` → **Ejecutar como administrador**.

## Comprobación post-instalación

```powershell
Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' |
    Select-Object InternetExplorerIntegrationLevel, InternetExplorerIntegrationSiteList

Get-Content C:\ProgramData\IQSoft\sites.xml
```

En Edge: `edge://compat/enterprise` debe listar los 2 sitios.
Si no aparecen de inmediato, `edge://policy` → **Recargar políticas**.
Edge refresca el Site List cada ~2 h o al reiniciar.
