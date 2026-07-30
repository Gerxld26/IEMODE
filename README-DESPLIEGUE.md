```
  ____                     _  ____
 / ___|  ___  _ __   __ _ | ||  _ \   ___
| |  _  / _ \| '__| / _` || || | | | / _ \__   __
| |_| ||  __/| |   | (_| || || |_| ||  __/\ \ / /
 \____| \___||_|    \__,_||_||____/  \___| \_/
```

# IQSoft IEMode v5.9 — Guía de despliegue

Clínica San Pablo · Sistemas

---

## Qué resuelve

Los sitios de IQSoft (Oracle Forms / Discoverer) necesitan Internet Explorer.
Agregarlos a mano en `edge://settings/defaultBrowser` funciona, pero **caduca
a los 30 días** y hay que rehacerlo en cada PC.

Este paquete aplica la **Enterprise Site List por directiva**, un mecanismo
distinto que **no caduca**:

| | Lista manual | Enterprise Site List |
|---|---|---|
| Origen | Usuario, botón "Agregar una página" | `sites.xml` + directiva HKLM |
| Caduca | Sí, 30 días | **No** |
| Se ve en | `edge://settings/defaultBrowser` | `edge://compat/enterprise` |
| Alcance | Un perfil de Edge | Todo el equipo |

---

## Cómo se usa

**Doble clic en `IEMode.bat`.** Se auto-eleva a Administrador y abre el menú:

```
   [ APLICAR LA DIRECTIVA ]
   [1]  Este equipo                      (instalacion local)
   [2]  Un equipo remoto                 (IP, nombre o rango)
   [3]  Despliegue masivo                (lista Targets.txt)

   [ VERIFICAR ]
   [4]  Diagnosticar este equipo
   [5]  Probar alcance de equipos remotos (no modifica nada)

   [ MANTENIMIENTO ]
   [6]  Gestionar sitios (ver / agregar / quitar)
   [7]  Reparar este equipo
   [8]  Desinstalar de este equipo
   [9]  Credenciales de despliegue remoto
   [0]  Salir
```

Las credenciales se piden **una vez** (opción 9) y se reutilizan en toda la
sesión. Viven solo en memoria: se pierden al cerrar la ventana.

## Archivos

| Archivo | Para qué |
|---|---|
| **`IEMode.bat`** | **Punto de entrada. Doble clic aquí.** |
| `Deploy.bat` | Atajo: instala solo en este equipo, sin menú |
| `Start.ps1` | El menú interactivo |
| `Install.ps1` / `Repair.ps1` / `Uninstall.ps1` / `Validate.ps1` | CLI local (aceptan `-Quiet`) |
| `Deploy-Remote.ps1` | CLI remoto (`-Target`, `-TargetsFile`, `-TestOnly`) |
| `Config.json` | Los sitios y las rutas |
| `Targets.txt` | Los equipos del despliegue masivo |
| `Modules\Actions.ps1` | Motor local |
| `Modules\Deploy.ps1` | Motor remoto |

Todo lo interactivo pasa por el menú; los `.ps1` existen para scripting,
tareas programadas y GPO.

## Despliegue masivo

### 1. Llenar `Targets.txt`

Un equipo por línea. Formatos aceptados:

```
192.168.10.25                   # IP suelta
PC-ADMISION-01                  # nombre NetBIOS o FQDN
192.168.10.20-45                # rango del último octeto (20 al 45)
192.168.10.20-192.168.10.45     # rango completo
```

Todo lo que va después de `#` es comentario.

### 2. Diagnosticar primero (no modifica nada)

```powershell
.\Deploy-Remote.ps1 -TestOnly
.\Deploy-Remote.ps1 -Target 192.168.10.25 -TestOnly
```

Dice qué equipos responden y qué transporte usará en cada uno. **Hazlo
siempre antes del despliegue real.**

### 3. Desplegar

```powershell
# Con tu sesión actual (si ya eres admin de dominio)
.\Deploy-Remote.ps1

# Con credenciales explícitas
.\Deploy-Remote.ps1 -Credential (Get-Credential CLINICA\admin.ti)

# Forzando un transporte
.\Deploy-Remote.ps1 -Transport WinRM
```

O simplemente `DeployRemote.bat`, que ofrece las 3 opciones en un menú.

### 4. Revisar el reporte

Se genera en `.\Reports\`:

- `Despliegue-<fecha>.html` — reporte visual con cobertura y detalle por equipo
- `Despliegue-<fecha>.csv` — mismo dato para Excel
- `Pendientes.txt` — regenerado con los equipos que fallaron

Para reintentar solo los que faltaron:

```powershell
.\Deploy-Remote.ps1 -TargetsFile .\Pendientes.txt
```

---

## Credenciales (léelo si el despliegue falla)

El error **"No se ha encontrado la conexión de red"** o **"Acceso denegado"**
casi siempre significa que la cuenta con la que corres **no es administrador
de los equipos destino**.

Tienes tres modos (menú opción **[9]**, o parámetros en la CLI):

### 1. Admin local en cada equipo — para entornos SIN dominio

Si administras con la cuenta local `.\administrador` de cada PC:

- Menú: **[9] → [1]**, escribe `administrador` y la contraseña **una vez**.
- CLI: `.\Deploy-Remote.ps1 -LocalAdmin`

El script reescribe el usuario **por equipo** automáticamente:

```
lo que escribes:   administrador
172.16.74.56  ->   172.16.74.56\administrador
172.16.74.98  ->   172.16.74.98\administrador
```

Esto es lo que resuelve tu caso: `.\administrador` no funciona tal cual
contra un equipo remoto porque el `.` apunta a **tu** PC, no al destino.
No necesitas meter nada en el Administrador de Credenciales de Windows.

El despliegue prueba, en orden, tres canales WMI (ninguno usa WinRM):

1. **WMI-Process** — `Win32_Process.Create`: lanza un proceso en el destino con
   token completo que escribe archivo + registro localmente. Rápido y limpio.
2. **WMI-Service** — si el anterior da "Acceso denegado" por filtrado de token,
   crea un **servicio temporal** que corre como LocalSystem (token completo, sin
   filtrado), ejecuta el trabajo y se borra. Usa solo operaciones `Win32_Service`
   (las mismas que sobreviven el filtrado, como el control de servicios).
3. **SMB+WMI** — último recurso, solo si el fallo es de red/DCOM.

Un equipo que responde "El servidor RPC no responde" tiene **WMI/DCOM bloqueado**
(firewall o servicio WMI apagado): hay que habilitarlo en ese equipo; ningún
método remoto funciona sin WMI.

### 2. Usuario de dominio — si tu cuenta de dominio SÍ es admin

- Menú: **[9] → [2]**, ej. `CLINICA\admin.ti`
- CLI: `.\Deploy-Remote.ps1 -Credential (Get-Credential CLINICA\admin.ti)`

### 3. Sesión actual — solo si ya eres admin de dominio en todo

Comportamiento por defecto.

### Guardar la credencial (para no re-escribirla)

Tras elegir el modo 1 o 2, el menú pregunta si quieres **guardarla en este
equipo**. Se cifra con **DPAPI**: el archivo `Credenciales.xml` solo puede
descifrarlo el mismo usuario de Windows en el mismo PC. La contraseña nunca se
guarda en texto plano. La próxima vez que abras `IEMode.bat`, la credencial se
carga sola. Para borrarla: **[9] → [4]**.

### Verifica antes de lanzar

Con credenciales configuradas, **[5] Probar alcance** (o `-TestOnly`) intenta
autenticar de verdad contra cada equipo y te dice si las credenciales sirven,
sin escribir nada. Úsalo siempre antes del despliegue real.

### Si un equipo da "Acceso denegado" (con credenciales correctas)

Significa que **Windows filtró el token de la cuenta local a usuario estándar**
al entrar por red (UAC remoto). El `net use` autentica, pero escribir en el
registro o en el disco se deniega. Es una política del equipo, no del script
(en la misma corrida, otros equipos aplican bien).

Elige una:

1. **Cuenta de dominio con admin local** — la más limpia en dominio. Las
   cuentas de dominio no sufren este filtrado. Menú **[9] → [2]**.
2. **Cuenta `Administrador` integrada** (RID 500) — está exenta del filtrado.
3. **Habilitar admin remoto local** en los equipos afectados: despliega
   `Habilitar-AdminRemoto.reg` (pone `LocalAccountTokenFilterPolicy=1`) por
   GPO o script de inicio. Luego el admin local remoto funciona.
4. **Desplegar por GPO** toda la directiva (ver abajo) — evita el problema
   por completo.

El reporte HTML ya te dice, por equipo, la causa y la solución en la columna
Detalle.

### Requisitos en los equipos destino (modo local)

- **Compartir archivos e impresoras** habilitado (para `C$`).
- Puertos 135 + 445 abiertos (SMB/DCOM) — lo estándar en LAN.
- La cuenta local debe ser administrador. En equipos muy restringidos,
  `LocalAccountTokenFilterPolicy=1` en
  `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System`
  permite el acceso administrativo remoto de cuentas locales.

---

## Cómo funciona por dentro

En cada equipo remoto solo se escriben **tres cosas**. No se copia el paquete.

```
C:\ProgramData\IQSoft\sites.xml

HKLM\SOFTWARE\Policies\Microsoft\Edge
    InternetExplorerIntegrationLevel     REG_DWORD   1
    InternetExplorerIntegrationSiteList  REG_SZ      file:///C:/ProgramData/IQSoft/sites.xml
```

### Transportes

Con `-Transport Auto` (por defecto) se intenta en este orden:

**1. WinRM** — `Invoke-Command`. El más fiable y el que devuelve mejor
diagnóstico. Requiere WinRM habilitado en el destino:

```powershell
# En el equipo destino, una sola vez
Enable-PSRemoting -Force

# O para todo el dominio, por GPO:
# Computer Configuration > Policies > Administrative Templates >
#   Windows Components > Windows Remote Management (WinRM) >
#   WinRM Service > Allow remote server management through WinRM
```

**2. SMB** — copia por `C$` + registro remoto. Requiere:

- Recursos administrativos accesibles (`\\EQUIPO\C$`)
- Servicio **RemoteRegistry** iniciado en el destino
- Firewall permitiendo *Compartir archivos e impresoras*

### Errores frecuentes

| Mensaje | Causa | Solución |
|---|---|---|
| `SIN RED` | Apagado, fuera de red, o ICMP bloqueado | Encender el equipo, o desplegar con `-Transport WinRM` si el ping está bloqueado por política |
| `Acceso denegado` | Credenciales sin permisos de admin local | Usar `-Credential` con una cuenta admin de dominio |
| `No se pudo autenticar contra IPC$` | Recursos administrativos deshabilitados | Habilitar WinRM y usar `-Transport WinRM` |
| `El servidor RPC no está disponible` | RemoteRegistry detenido o firewall | Iniciar el servicio, o usar WinRM |

---

## Alternativa: GPO (recomendado a largo plazo)

Si la clínica tiene Active Directory, lo ideal es no ejecutar nada por PC.
Este script sirve para **poner al día el parque hoy**; la GPO lo mantiene solo.

1. Copia `sites.xml` a un recurso de red de solo lectura,
   por ejemplo `\\servidor\netlogon\iqsoft\sites.xml`
2. En la GPO, con las plantillas administrativas de Microsoft Edge:
   - *Configure the Enterprise Mode Site List* →
     `\\servidor\netlogon\iqsoft\sites.xml`
   - *Configure Internet Explorer Integration* → **Internet Explorer mode**
3. Cambias el XML en un solo sitio y se propaga a toda la clínica.

> **Importante:** cada vez que edites el XML, **sube el atributo `version`**.
> Edge no recarga la lista si el número no aumenta.
> `AddSites.ps1` y `RemoveSites.ps1` ya lo incrementan automáticamente.

---

## Red de seguridad: tarea programada

Para que la configuración se reaplique sola si alguien la borra:

```powershell
$acc = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "C:\IQSoft\IEMODE\Repair.ps1" -Quiet'

$trg = New-ScheduledTaskTrigger -AtStartup

Register-ScheduledTask -TaskName 'IQSoft - IE Mode' -Action $acc -Trigger $trg `
    -User 'SYSTEM' -RunLevel Highest -Force
```

`Repair.ps1 -Quiet` no muestra ventana ni pide interacción.

---

## Gestión de sitios

```powershell
.\ListSites.ps1                                          # ver los actuales
.\AddSites.ps1 -Urls "nuevo.sistema.com:7778" -Apply     # agregar y aplicar
.\RemoveSites.ps1 -Urls "viejo.sistema.com:7778" -Apply  # quitar y aplicar
```

Una entrada a nivel de **host:puerto** cubre todas sus rutas. Es decir,
`oasiqsoft.sanpablo.com.pe:7778` ya cubre `/forms/...` y `/pls/...`.
Es mejor que reglas por ruta: si mañana IQSoft cambia un path, sigue funcionando.

Tras cambiar sitios, vuelve a correr el despliegue masivo para propagarlo.

---

GeralDev · IQSoft IEMode v5.9
