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
