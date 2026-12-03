# NexoGest · Base de datos distribuida de Distribuidora Nexo Comercial

Proyecto de **Administración y Gestión de Bases de Datos** · Ingeniería en Sistemas de Información · Universidad Americana (UAM), Nicaragua · Docente: M.Sc. Armando J. López L.

**Equipo:** Erick Antonio Arana Espinoza · Josué Isaí Reyes Castillo · Brandon Javier Rocha Varela · Julian Alonso Torrez Valdivia · Kenneth Manuel Zamora Herrera

Distribuidora Nexo Comercial vende productos de limpieza y de uso diario en cuatro sucursales (Central, Norte, Sur y Este), con un Almacén Central y una Dirección Corporativa. NexoGest es la solución: cinco bases de datos SQL Server que se comunican con servidores vinculados, procesos de distribución y consolidación sin duplicados, seguridad por empleado, respaldos y una aplicación web para los empleados.

El documento completo del proyecto (incisos 1 a 14) está en [`documentacion/NexoGest_Propuesta_de_Diseno_v3.docx`](documentacion/NexoGest_Propuesta_de_Diseno_v3.docx).

---

## Arquitectura

| | Empresa real (propuesta) | Laboratorio (implementado en Azure) |
|---|---|---|
| Sucursales | 4 servidores propios, uno por sede | Instancia predeterminada de SQL Server (TCP 1433) con `Nexo_Central`, `Nexo_Norte`, `Nexo_Sur`, `Nexo_Este` |
| Corporativo y almacén | 1 servidor propio | Instancia con nombre `CORP` (TCP 1435) con `Nexo_Corporativa` |
| Comunicación | VPN de sitio a sitio | Servidores vinculados entre las dos instancias de la VM |
| Aplicación | Servidor de la empresa | Web Java en la misma VM, HTTPS 443 |

![Despliegue del laboratorio](figuras/uml_B_laboratorio.png)

Flujos principales:

- **D · Distribución** (Job cada 15 min en sucursales): catálogo, precios, clientes, usuarios de la app y despachos llegan desde corporativo por `LS_NEXO_COR`.
- **Clientes nuevos en sucursal:** el vendedor o el gerente registran al cliente en la tienda (`ops.usp_RegistrarCliente`, código con prefijo de la sede, p. ej. `NOR-C-000001`) y pueden venderle de inmediato. Viaja a corporativo como aviso `Cliente`, que se aplica antes que sus ventas, y la distribución lo entrega a las demás sedes con el mismo código.
- **C · Consolidación** (Job cada 15 min en CORP): ventas, abonos, devoluciones y recepciones llegan por `LS_NEXO_SUC`. Cada aviso se aplica **una sola vez**, aunque se reenvíe.
- **Q · Consulta técnica:** el DBA consulta la otra instancia por servidor vinculado desde SSMS.

---

## Estructura del repositorio

```
app/                 Aplicación web (Java 17, Spring Boot 3.5, Spring Security, Thymeleaf)
sql/                 Scripts en orden de ejecución (00 a 08)
sql/pruebas/         Pruebas: P01–P05 (solo desarrollo) y R1–R3 de recuperación
herramientas/        Instalación local, despliegue en Azure, empaquetado y pruebas
figuras/             Diagramas UML de despliegue (y el script que los dibuja)
documentacion/       Documento del proyecto (v3), generador, evidencias e historial
```

### Scripts SQL

| Script | Qué hace | Dónde se ejecuta |
|---|---|---|
| `00_inventario_instancia.sql` | Inventario de la instancia (solo lectura) | Cada instancia |
| `01a` · `01b` | Crea las bases; `Nexo_Corporativa` con 4 grupos de archivos y 6 archivos | Sucursales · CORP |
| `02a` · `02b` | Esquemas, tablas, restricciones e índices | Cada sucursal · CORP |
| `03a` · `03b` | Procedimientos y vistas (venta, abono, recepción, despacho, consolidación, reportes) | Cada sucursal · CORP |
| `04a`–`04d` | Logins sin contraseñas guardadas, roles, usuarios, RLS y SQL Server Audit | Ambas |
| `05a`–`05d` | Servidores vinculados, sinónimos, distribución y consolidación | Ambas |
| `06a` · `06b` | Mantenimiento de índices y Jobs de SQL Agent | Ambas |
| `07a`–`07c` | Datos de prueba (⚠ borran los datos actuales) | CORP → sucursales → CORP |
| `08a` · `08b` | Base `NexoDBA`, respaldos y Jobs de respaldo | Ambas |

Los scripts se pueden repetir: crean solo lo que falta (salvo los 07, que recargan los datos).

---

## Requisitos

- SQL Server 2022 o superior (Developer sirve) con **SQL Server Agent** y **autenticación mixta**.
- `sqlcmd` y, para administrar, SSMS.
- JDK 17 y Maven (o el Maven incluido en IntelliJ) para compilar la web.
- Python 3 con `bcrypt` (`py -3 -m pip install bcrypt`) para generar el hash de la contraseña de prueba.
- Windows PowerShell 5.1 o superior.

---

## Opción A · Probarlo en una PC (una sola instancia)

Todo en una instancia local; los servidores vinculados apuntan a la misma instancia.

1. **Elegir la contraseña de prueba** de los usuarios de la web y obtener su hash (la contraseña no se guarda en ningún archivo):
   ```powershell
   py -3 herramientas\generar_hash.py
   ```
2. **Instalar las bases** (scripts 01 a 08, en orden). Pide el hash:
   ```powershell
   powershell -ExecutionPolicy Bypass -File herramientas\instalar_local.ps1 -Instancia localhost\MIINSTANCIA
   ```
3. **Ver el puerto TCP** de la instancia (en SSMS):
   ```sql
   SELECT port FROM sys.dm_tcp_listener_states WHERE type_desc = 'TSQL' AND ip_address = '0.0.0.0';
   ```
4. **Iniciar la web.** El script asigna claves nuevas y aleatorias a las cuentas de servicio, compila si hace falta y abre http://localhost:8080:
   ```powershell
   powershell -ExecutionPolicy Bypass -File herramientas\iniciar_local.ps1 -Instancia localhost\MIINSTANCIA -Puerto 14330
   ```
5. En local los Jobs quedan **deshabilitados**. Para mover datos entre bases, lanzarlos desde SSMS:
   ```sql
   EXEC msdb.dbo.sp_start_job N'NexoGest_Distribucion';   -- catálogo y despachos hacia sucursales
   EXEC msdb.dbo.sp_start_job N'NexoGest_Consolidacion';  -- ventas y saldos hacia corporativo
   ```

---

## Opción B · Laboratorio en Azure (como se implementó)

1. **Crear la VM** desde la imagen *SQL Server 2022 Developer on Windows Server 2022*. Se usó East US, `Standard_D2as_v7`, puertos públicos en **Ninguno**, conectividad SQL **privada**, autenticación SQL habilitada y apagado automático.
2. **Abrir solo el escritorio remoto** en el NSG: regla de entrada 3389 con origen *Mi dirección IP*.
3. **Dentro de la VM:**
   - Instalar la segunda instancia con `C:\SQLServerFull\setup.exe`: instancia con nombre `CORP`, solo Database Engine, modo mixto, SQL Agent automático, datos en `F:\CORP\Data`, log en `G:\CORP\Log`.
   - Fijar el puerto **1435** en SQL Server Configuration Manager.
   - Limitar la memoria máxima de cada instancia (se usaron 2,560 MB).
   - Instalar **Temurin JDK 17**.
4. **En tu PC:** generar el hash (`py -3 herramientas\generar_hash.py`) y armar el paquete:
   ```powershell
   powershell -ExecutionPolicy Bypass -File herramientas\empaquetar.ps1
   ```
5. **Copiar** `dist\NexoGest_despliegue.zip` a la VM y extraerlo. Luego, en **PowerShell como Administrador**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File herramientas\desplegar_azure.ps1 -Bases -Web
   ```
   Crea las cinco bases en sus dos instancias, la seguridad, los servidores vinculados, los Jobs (habilitados) y los datos de prueba. Instala la web en `C:\NexoGest` como tarea programada con HTTPS 443 y certificado autofirmado.
6. **Abrir la web:** en el NSG agregar una regla **443** solo para las IP públicas autorizadas y entrar a `https://<IP pública de la VM>`. El aviso del navegador se debe al certificado autofirmado; el canal sí va cifrado.
7. **Opcional · respaldos y pruebas de recuperación:**
   ```powershell
   powershell -ExecutionPolicy Bypass -File herramientas\desplegar_azure.ps1 -Respaldos
   powershell -ExecutionPolicy Bypass -File herramientas\pruebas_recuperacion.ps1 -Responsable "Nombre Apellido"
   ```

> 💸 La VM cobra mientras está encendida, y los discos e IP aunque esté detenida. **Detenerla** al terminar y eliminar el grupo de recursos cuando ya no se use.

---

## Usuarios de prueba de la aplicación

Todos usan la contraseña de prueba elegida en el paso del hash.

| Sede | Vendedor | Cajero | Inventario | Gerente | Cuentas por cobrar |
|---|---|---|---|---|---|
| Central | `vend.central01` | `caja.central01` | `inv.central` | `gs.central` | |
| Norte | `vend.norte01` | `caja.norte01` | `inv.norte` | `gs.norte` | `cxc.norte` |
| Sur | `vend.sur01` | | `inv.sur` | `gs.sur` | |
| Este | `vend.este01` | | `inv.este` | `gs.este` | |

Corporativo: `alm.central` (almacén) · `com.admin` (precios y clientes) · `gg.direccion` (reportes) · `aud.general` (auditoría).

**Demostración (ejemplo de las escobas):**
1. `alm.central` despacha 10 escobas a Norte.
2. Distribución.
3. `inv.norte` confirma la recepción.
4. `vend.norte01` vende 1 y quedan 9.
5. Consolidación.
6. `gg.direccion` ve la venta una sola vez y el saldo de Norte en 9.
7. `gs.sur` no ve ventas de Norte (Row-Level Security).

---

## Seguridad

- **Ningún archivo del repositorio contiene contraseñas.** Las cuentas de servicio e integración se crean con claves aleatorias; los scripts de instalación las renuevan y se las pasan solo a quien las usa. En Azure quedan en `C:\NexoGest\secretos.properties`, legible solo por SYSTEM y Administradores.
- **Usuarios finales:** entran a la web; la contraseña se guarda como hash bcrypt. No tienen login de SQL Server.
- **El backend:** usa una cuenta de servicio por base y ejecuta cada operación como el empleado (`EXECUTE AS USER`), así SQL Server aplica sus permisos y la auditoría registra quién hizo qué.
- **SQL Server no se expone a Internet.** La administración se hace por SSMS dentro de la VM.

## Pruebas

| Prueba | Archivo | Resultado |
|---|---|---|
| Flujo de las escobas (19 comprobaciones) | `sql/pruebas/P01_flujo_escobas_local.sql` | Correcta (desarrollo) |
| Matriz de permisos (29 comprobaciones) | `sql/pruebas/P02_matriz_permisos_local.sql` | Correcta (desarrollo) |
| Servidores vinculados, interrupción y reintento (21) | `sql/pruebas/P03_integracion_y_reintento_local.sql` | Correcta (desarrollo) |
| Jobs | `sql/pruebas/P04_jobs_local.sql` | Correcta (desarrollo) |
| Cliente nuevo registrado en sucursal (14) | `sql/pruebas/P05_cliente_en_sucursal_local.sql` | Correcta (desarrollo) |
| R1–R4 · recuperación | `sql/pruebas/R1…R3`, `herramientas/prueba_R4.ps1` | Correctas (desarrollo) |

⚠ P01–P05 están pensadas solo para la instancia local de desarrollo: P01 y P03 vacían Norte y corporativo antes de empezar.

## Regenerar el documento

```powershell
py -3 figuras\generar_uml.py
py -3 documentacion\generador\build_v3.py
```
