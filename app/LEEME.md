# NexoGest · aplicación web

Aplicación de gestión comercial para los empleados de Distribuidora Nexo Comercial.
Java 17 · Spring Boot 3.5 · Spring Security · Thymeleaf · Microsoft JDBC Driver.

## Arquitectura

```
Navegador ──HTTPS──► Backend NexoGest (Spring Boot) ──TDS cifrado──► SQL Server
   (sin credenciales SQL)   │ inicia sesión con bcrypt            svc_app_<sede> → solo su base
                            │ EXECUTE AS USER = '<empleado>'       permisos del rol del empleado
                            └ autorización por perfil              auditoría: empleado + cuenta
```

- **Usuarios finales**: inician sesión en la app (usuario y contraseña). La contraseña se valida con
  bcrypt contra `seg.usp_ObtenerCredencial`, primero en corporativo y, si no responde, en la copia
  de usuarios de cada sucursal.
- **Cuentas de servicio**: `svc_app_central`, `svc_app_norte`, `svc_app_sur`, `svc_app_este`,
  `svc_app_corp`. Cada una entra solo a su base y solo puede *actuar como* los empleados de esa base.
- **Doble barrera**: la app muestra a cada perfil solo sus pantallas, y SQL Server aplica los permisos
  del rol del empleado en cada operación (`EXECUTE AS USER` en el mismo lote que la operación).
- **DBA**: administra por SSMS con su login individual; no usa esta aplicación.

## Perfiles y pantallas

| Perfil | Pantalla | Base |
|---|---|---|
| Vendedor (`vend.norte01`, …) | Registrar venta, ver existencias | Sucursal |
| Cajero (`caja.norte01`, …) | Cuentas por cobrar y abonos | Sucursal |
| Cuentas por cobrar (`cxc.norte`) | Consultar saldos | Sucursal |
| Inventario (`inv.norte`, …) | Mercancía en tránsito y recepción | Sucursal |
| Gerente de sucursal (`gs.norte`, …) | Existencias, ventas y consolidado de su sede (RLS) | Sucursal + corporativo |
| Almacén (`alm.central`) | Existencias y despachos | Corporativo |
| Administración comercial (`com.admin`) | Precios y clientes | Corporativo |
| Gerente general (`gg.direccion`) | Reportes consolidados | Corporativo |
| Auditor (`aud.general`) | Operaciones y corridas de integración | Corporativo |

Los usuarios y sus hashes se cargan con `sql/07a_datos_corporativo.sql`
(la contraseña de prueba se elige con `herramientas/generar_hash.py`; no está en el repositorio).

## Ejecutar en una PC de desarrollo

Requisitos: JDK 17, Maven (o el de IntelliJ) y las bases creadas con los scripts 01–07 en una
instancia local.

```powershell
powershell -ExecutionPolicy Bypass -File herramientas\iniciar_local.ps1 -Instancia localhost\BD -Puerto 14330
```

El script renueva las claves de las cuentas de servicio en la instancia local, compila si hace falta
e inicia la app en http://localhost:8080. Ninguna clave se guarda en disco.

## Desplegar en la VM de Azure (VM-NEXO-LAB01)

1. Copiar `target/nexogest.jar` a la VM (por ejemplo `C:\NexoGest\nexogest.jar`) e instalar un JDK 17.
2. El DBA asigna las claves reales de las cuentas de servicio en SSMS (sin guardarlas en archivos):
   `ALTER LOGIN [svc_app_norte] WITH PASSWORD = N'...';` (cada una en su instancia).
3. Definir como **variables de entorno del sistema** de la VM (o del servicio):
   `NEXO_URL_SUC = jdbc:sqlserver://localhost:1433;encrypt=true;trustServerCertificate=true`
   `NEXO_URL_CORP = jdbc:sqlserver://localhost:1435;encrypt=true;trustServerCertificate=true`
   `NEXO_CLAVE_SVC_CENTRAL`, `NEXO_CLAVE_SVC_NORTE`, `NEXO_CLAVE_SVC_SUR`, `NEXO_CLAVE_SVC_ESTE`, `NEXO_CLAVE_SVC_CORP`.
4. HTTPS: generar un certificado para el laboratorio y arrancar con
   `--server.port=443 --server.ssl.key-store=... --server.ssl.key-store-password=...`
   (la clave del almacén también por variable de entorno).
5. Abrir en el NSG el puerto 443 **solo** para las IP públicas autorizadas (con confirmación del equipo).

## Notas

- Las fechas se muestran en UTC, como se guardan en la base.
- Si una base no responde, la pantalla muestra un aviso en lugar de fallar por completo.
- Los inicios de sesión exitosos y fallidos quedan en el registro de la app con la IP de origen.
