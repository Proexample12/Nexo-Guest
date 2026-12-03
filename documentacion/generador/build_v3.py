"""NexoGest · documentacion/generador/build_v3.py

Genera NexoGest_Propuesta_de_Diseno_v3.docx a partir del Word original del equipo
(documentacion/fuente/NexoGest_Propuesta_de_Diseno_v1.docx): conserva negocio, mapa,
modelos, presupuesto empresarial y anexos, y actualiza o agrega los incisos 3 a 14
con el estado real del laboratorio.

Uso:  py -3 documentacion/generador/build_v3.py
"""
import copy
import os
import sys

sys.stdout.reconfigure(encoding="utf-8")
import docx
from docx.oxml.ns import qn

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import Builder, set_text

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(RAIZ, "documentacion", "fuente", "NexoGest_Propuesta_de_Diseno_v1.docx")
OUT = os.path.join(RAIZ, "documentacion", "NexoGest_Propuesta_de_Diseno_v3.docx")
FIG = lambda n: os.path.join(RAIZ, "figuras", n)
EVI = lambda n: os.path.join(RAIZ, "documentacion", "evidencias", n)

doc = docx.Document(SRC)
body = doc.element.body
ch = list(body.iterchildren())
sect = ch[-1]
P = lambda i: docx.text.paragraph.Paragraph(ch[i], doc)
T = lambda i: docx.table.Table(ch[i], doc)
B = Builder(doc)

def tomar():
    r = list(B.out); B.out.clear(); return r

def escalar_imagen(par_el, factor):
    """Reduce una imagen ya insertada (ajusta wp:extent y a:ext)."""
    for tag in ("{http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing}extent",
                "{http://schemas.openxmlformats.org/drawingml/2006/main}ext"):
        for e in par_el.iter(tag):
            e.set("cx", str(int(int(e.get("cx")) * factor)))
            e.set("cy", str(int(int(e.get("cy")) * factor)))

escalar_imagen(ch[89], 0.86)   # figura 2: deja espacio para el pie y el enlace en la misma página

# =====================================================================
# 1. Contenido conservado con correcciones
# =====================================================================
set_text(P(10), "2 de diciembre de 2026 · versión 3: laboratorio implementado en Azure, aplicación y scripts")
set_text(P(21), "El documento separa dos cosas que no deben mezclarse. La propuesta para la empresa real usa cuatro servidores de sucursal y un servidor corporativo propios, unidos por VPN de sitio a sitio. El laboratorio académico está implementado en Azure: una máquina virtual con dos instancias de SQL Server (sucursales y corporativa) y la aplicación web; las PCs de los integrantes son solo puestos de trabajo. Esta versión desarrolla los incisos 1 a 14 y distingue en cada caso lo ejecutado en Azure, lo probado en la instancia de desarrollo y lo que queda pendiente.")
set_text(P(48), "Q · Consulta: las sedes leen el último saldo publicado por corporativo. D · Distribución: los datos maestros viajan desde corporativo hacia copias locales. C · Consolidación: corporativo recoge eventos de cada sucursal mediante servidores vinculados y una tarea programada. El caso exige consolidación posterior, pero no fija un intervalo; el equipo decidió 15 minutos (inciso 6.4). La dirección del dato no siempre coincide con la de quien abre la conexión.")
set_text(P(62), "La aplicación web NexoGest está implementada (Java 17 y Spring Boot) y publicada en Azure por HTTPS. Cada perfil ve solo sus pantallas; el backend valida usuario, perfil y sede y ejecuta cada operación con una cuenta de servicio de mínimo privilegio, actuando como el empleado (EXECUTE AS USER) para que SQL Server aplique sus permisos. Las credenciales SQL no llegan al navegador y el DBA administra por SSMS. El detalle está en la sección «Aplicación de gestión comercial».")
set_text(P(64), "UML de despliegue: A empresa y B laboratorio en Azure")
set_text(P(66), "Figura 1A. Empresa. Central, Norte, Sur y Este aparecen por separado, cada una con su servidor, su instancia y su base. Cada sede se une a corporativo por un túnel VPN; no hay enlaces entre sucursales. Los datos del almacén viven en Nexo_Corporativa: no hay sexto servidor.")
set_text(P(67), "En el laboratorio los servidores vinculados unen dos instancias distintas dentro de la VM (TCP 1433 y 1435, cifrado). La carga inicial del 2 de diciembre de 2026 ya los usó: la distribución del catálogo y los despachos (LS_NEXO_COR) y la consolidación inicial (LS_NEXO_SUC) terminaron sin errores. Ese enlace ocurre dentro de Azure, no por la LAN entre las laptops.")
set_text(P(74), "3.4 Correspondencia entre empresa y laboratorio")
set_text(P(106), "4.1 Capacidad y requerimientos por sede · empresa")
set_text(P(114), "4.2 Requisitos y costo por tipo de puesto · empresa")
set_text(P(121), "4.3 Presupuesto de puestos e infraestructura · empresa")
set_text(P(127), "4.4 Operación y costo del primer año · empresa")
set_text(P(132), "Primer año empresarial: US$58,693.43 de inversión inicial más US$10,447.20 de operación, para un subtotal de US$69,140.63 antes de las exclusiones indicadas. Incluye los cinco servidores propios. El laboratorio en Azure no sustituye la compra del servidor corporativo: su consumo se registra aparte (4.8) y no se suma a este subtotal.")
set_text(P(88), "5.1 Modelo físico corporativo")
set_text(P(93), "5.2 Modelo físico de sucursal")
set_text(P(98), "5.3 Validación del modelo y preparación de datos")
set_text(P(176), "5.8 Índices")
set_text(P(177), "Las claves primarias y los códigos únicos protegen la identidad de los registros. Además se crearon los siguientes índices (scripts 02a y 02b); en Nexo_Corporativa los no agrupados viven en el grupo de archivos FG_INDICES. Su utilidad se revisa con Query Store, activo en las cinco bases, y con el Job de mantenimiento semanal.")
set_text(P(179), "El diccionario de los anexos describe el diseño. La estructura definitiva, con nulabilidad, restricciones e índices, está en los scripts 02a y 02b, y puede extraerse del catálogo de SQL Server con la consulta de la sección 10.")

# Tabla 2.1: Vendedor/Cajero separados y Auditor
t21 = T(41)
for c, v in zip(t21.rows[1].cells, ["Vendedor y cajero", "Vendedor: registra pedidos y ventas. Cajero: registra cobros y abonos. Ambos leen precios.", "Ninguno cambia listas de precios; el cajero no administra usuarios ni aprueba devoluciones."]):
    set_text(c.paragraphs[0], v)
fila = copy.deepcopy(t21.rows[-1]._tr); t21._tbl.append(fila)
for c, v in zip(t21.rows[-1].cells, ["Auditor", "Consultar operaciones y registros de auditoría.", "No modifica operaciones ni permisos."]):
    set_text(c.paragraphs[0], v)

# Tabla de índices: rutas creadas además de las del diseño
tix = T(178)
for vals in [["Venta", "SedeOrigen, NumeroComprobante (unique)", "Buscar un comprobante legible e impedir dos números iguales en la sede."],
             ["EventoPendiente", "OperacionId, Tipo (unique)", "Impedir dos avisos para la misma operación."],
             ["LineaTraslado", "ProductoId incluye Despachado y RecibidoConfirmado", "Calcular unidades en tránsito y diferencias por aclarar."],
             ["MovimientoAlmacen", "ProductoId, FechaUTC", "Trazar entradas y salidas del almacén por producto."]]:
    r = copy.deepcopy(tix.rows[-1]._tr); tix._tbl.append(r)
    for c, v in zip(tix.rows[-1].cells, vals): set_text(c.paragraphs[0], v)

# =====================================================================
# 2. Figuras de despliegue
# =====================================================================
figA = B.img(FIG("uml_A_empresa.png"))
figB = B.img(FIG("uml_B_laboratorio.png"))
capB = B.cap("Figura 1B. Laboratorio implementado. VM-NEXO-LAB01 (East US, Standard_D2as_v7) aloja la web y dos instancias de SQL Server 2022: la predeterminada (TCP 1433) con las cuatro bases de sucursal y la instancia CORP (TCP 1435) con Nexo_Corporativa. Los servidores vinculados unen las dos instancias; las PCs solo usan la aplicación (HTTPS 443) o el escritorio remoto (3389) desde IP autorizadas.")
fig_section = [ch[64], figA, ch[66], B.br(), figB, capB, ch[67]]
B.out.clear()

# =====================================================================
# 3. 3.4 Correspondencia (reemplaza el bloque anterior)
# =====================================================================
B.p("En el laboratorio las cinco bases están en Azure, repartidas en dos instancias reales de SQL Server dentro de una máquina virtual. Las PCs de los integrantes abren la aplicación o el escritorio remoto, pero no alojan bases. Azure se usa para la práctica, no como implementación: la empresa real conserva sus servidores propios (figura 1A).")
B.tbl(["Unidad", "Empresa (propuesta)", "Laboratorio (Azure, implementado)", "Base"], [
    ["Sucursal Central", "SRV-CEN\\NEXO en la sede Central", "VM-NEXO-LAB01 · instancia predeterminada (TCP 1433)", "Nexo_Central"],
    ["Sucursal Norte", "SRV-NOR\\NEXO en la sede Norte", "VM-NEXO-LAB01 · instancia predeterminada (TCP 1433)", "Nexo_Norte"],
    ["Sucursal Sur", "SRV-SUR\\NEXO en la sede Sur", "VM-NEXO-LAB01 · instancia predeterminada (TCP 1433)", "Nexo_Sur"],
    ["Sucursal Este", "SRV-EST\\NEXO en la sede Este", "VM-NEXO-LAB01 · instancia predeterminada (TCP 1433)", "Nexo_Este"],
    ["Almacén Central", "Sin servidor propio; datos en SRV-COR", "Sin servidor propio; datos en Nexo_Corporativa", "Nexo_Corporativa"],
    ["Dirección Corporativa", "SRV-COR\\NEXO en la sede corporativa", "VM-NEXO-LAB01\\CORP (TCP 1435)", "Nexo_Corporativa"],
], [2, 3, 3.4, 2])
B.h2("Qué demuestra el laboratorio y qué no")
B.tbl(["Aspecto", "Lo que se demuestra", "Limitación declarada"], [
    ["Servidor vinculado", "LS_NEXO_SUC (en CORP) y LS_NEXO_COR (en sucursales) unen dos instancias distintas por TCP cifrado, con logins mapeados y permisos mínimos.", "Las dos instancias comparten la VM. En la empresa cada enlace cruzaría un túnel VPN entre edificios."],
    ["Independencia de sucursales", "Cada base tiene usuarios, roles y cuenta de servicio propios; no hay consultas directas entre bases.", "Las cuatro sucursales comparten instancia: si esa instancia falla, caen las cuatro. En la empresa solo caería una sede."],
    ["VPN de sitio a sitio", "No. El laboratorio usa la red virtual de Azure.", "La VPN pertenece a la propuesta empresarial y no se presenta como implementada."],
    ["Desconexión", "Se interrumpe solo la integración (login deshabilitado y conexiones cerradas); la venta queda en Nexo_Norte y se consolida una sola vez al restablecerla.", "Si una laptop pierde Internet no puede vender: el puesto no tiene almacenamiento local."],
    ["Red de la universidad", "Desde el campus solo se necesita HTTPS 443. Los servidores vinculados se ejecutan dentro de la VM y no pasan por la red universitaria.", "Si el campus bloquea 3389, la administración se hace desde otra red autorizada."],
    ["Enlace por LAN entre PCs", "No.", "Si el profesor exige instancias en dos PCs unidas por LAN, sería una prueba adicional a acordar."],
    ["Restauración alternativa", "La prueba R3 restaura el respaldo de Nexo_Corporativa en la otra instancia (la de sucursales).", "Misma VM y misma región: no demuestra un desastre regional."],
], [2, 4, 4])
B.p("Cada integrante puede representar cualquier sede: la sucursal la determina el usuario con el que inicia sesión, no la PC. Si dos compañeros comparten el mismo Wi-Fi, salen a Internet con la misma IP pública; la regla de red los deja llegar a ambos, pero cada uno entra con su propia cuenta.")
sec34 = tomar()

# =====================================================================
# 4. Inciso 4
# =====================================================================
B.h1("4 Requerimientos de infraestructura")
B.p("Este inciso contiene dos inventarios que no deben sumarse. Las secciones 4.1 a 4.4 describen la empresa real: servidores propios, puestos de trabajo y presupuesto. Las secciones 4.5 a 4.8 describen el laboratorio implementado en Azure, con valores comprobados en la VM. El DBA figura a US$25/h como supuesto académico, no como cotización. En ambos casos se usa la misma versión principal: SQL Server 2022 (16.x).")
B.h2("Inventario por nodo · empresa")
srow = lambda s, srv: [f"**{srv}** · {s}", "Dell T160: 4 núcleos, 16 GB RAM, 200 GB útiles", "Windows Server 2022 Std · SQL Server 2022 Standard · instancia NEXO", "TCP 1433 fijo dentro de la VPN", "C: sistema · D:\\SQLData · E:\\SQLLog · F:\\SQLBackup + copia externa", "LAN de la sede + VPN a corporativo", "Administrador de la sede (operación) · DBA (técnico)"]
B.tbl(["Nodo", "Hardware", "Sistema y SGBD", "Puerto", "Almacenamiento", "Conectividad", "Responsable"], [
    srow("Sucursal Central", "SRV-CEN"), srow("Sucursal Norte", "SRV-NOR"), srow("Sucursal Sur", "SRV-SUR"), srow("Sucursal Este", "SRV-EST"),
    ["**SRV-COR** · Corporativo y almacén", "Dell T360: 8 núcleos, 32 GB RAM, 500 GB útiles", "Windows Server 2022 Std · SQL Server 2022 Standard · instancia NEXO", "TCP 1433 fijo, solo desde los túneles", "Igual que sucursal; respaldo con rotación de dos discos externos", "LAN + cuatro túneles VPN", "DBA"],
], [1.7, 1.8, 2, 1.2, 2, 1.4, 1.6], size=8.5)
B.p("Memoria máxima de SQL Server: 12 GB de 16 en sucursal y 26 GB de 32 en corporativo, para dejar memoria al sistema operativo, al antivirus y a los respaldos. Crecimiento de archivos fijo, nunca por porcentaje. Los 23 puestos usan Windows 11 Pro y navegador; solo la estación del DBA tiene SSMS.")
sec4_intro = tomar()

B.h2("4.5 Inventario del laboratorio en Azure (comprobado)")
B.p("Valores obtenidos en la VM con el script 00_inventario_instancia.sql el 2 de diciembre de 2026.")
B.tbl(["Elemento", "Instancia de sucursales", "Instancia corporativa"], [
    ["Máquina", "VM-NEXO-LAB01 · East US · Standard_D2as_v7 (2 vCPU, 8 GiB) · Windows Server 2022 Datacenter", "La misma VM"],
    ["SQL Server", "2022 Developer, CU25 (16.0.4255.1), instancia predeterminada MSSQLSERVER", "2022 Developer, CU25 (16.0.4255.1), instancia con nombre CORP"],
    ["Puerto TCP", "1433", "1435 (fijo)"],
    ["Intercalación", "SQL_Latin1_General_CP1_CI_AS", "SQL_Latin1_General_CP1_CI_AS"],
    ["Bases", "Nexo_Central, Nexo_Norte, Nexo_Sur, Nexo_Este", "Nexo_Corporativa (multarchivo)"],
    ["Datos · log · respaldo", "F:\\data · G:\\log · F:\\Backup", "F:\\CORP\\Data · G:\\CORP\\Log · F:\\CORP\\Backup"],
    ["Memoria máxima", "2,560 MB", "2,560 MB"],
    ["SQL Agent", "Automático, en ejecución", "Automático, en ejecución"],
    ["Cuenta sa", "Deshabilitada", "Deshabilitada"],
    ["Servidor vinculado definido", "LS_NEXO_COR → tcp:localhost,1435", "LS_NEXO_SUC → tcp:localhost,1433"],
], [2, 4, 4], size=9)
B.p("Red: IP privada 172.16.0.4 en la red virtual vnet-eastus-1. El grupo de seguridad de red (NSG) solo admite 3389 (escritorio remoto) y 443 (aplicación) desde IP públicas autorizadas; 1433 y 1435 no se exponen a Internet, y SSMS se usa dentro de la VM. La aplicación corre en la misma VM como tarea programada de Windows. La VM se apaga sola a las 23:00 (UTC-6) y el equipo la detiene al terminar cada sesión.")
B.img(EVI("ssms_dos_instancias.png"), width_in=3.2)
B.cap("Evidencia 1. SSMS dentro de la VM conectado a las dos instancias: VM-NEXO-LAB01 y VM-NEXO-LAB01\\CORP (SQL Server 16.0).")
B.h2("4.6 Puestos de trabajo del laboratorio")
B.tbl(["Puesto", "Equipo", "Uso", "Acceso"], [
    ["PCs de los integrantes", "Laptops personales con Windows 10/11 y navegador", "Usar la aplicación como empleado de una sede", "HTTPS 443 a la IP pública de la VM, desde una IP autorizada"],
    ["PC técnica autorizada", "Laptop con cliente de escritorio remoto", "Administración con SSMS 20.2 dentro de la VM", "RDP 3389 desde una IP autorizada; login individual"],
], [2, 2.5, 3, 3])
B.p("La IP pública de salida es la dirección con la que la red del integrante sale a Internet; no es la IP privada del Wi-Fi (192.168.x.x). Una regla por IP permite llegar al servicio, pero no identifica al usuario ni sustituye su contraseña, rol o sucursal. El día de la defensa se agrega una regla para la IP del campus.")
B.h2("4.7 Herramientas y software")
B.tbl(["Herramienta", "Versión", "Licencia", "Propósito"], [
    ["SQL Server 2022", "Developer CU25 (laboratorio) · Standard (empresa)", "Developer: solo desarrollo y pruebas · Standard: por servidor + CAL", "Motor de base de datos"],
    ["SQL Server Agent", "Incluido", "Incluida", "Jobs de distribución, consolidación, mantenimiento y respaldo"],
    ["SSMS", "20.2.1", "Gratuita", "Administración por el DBA y demostraciones técnicas"],
    ["Microsoft OLE DB Driver for SQL Server", "MSOLEDBSQL", "Gratuito", "Proveedor de los servidores vinculados"],
    ["Eclipse Temurin (JDK)", "17.0.21", "Libre", "Ejecución de la aplicación"],
    ["Spring Boot · Spring Security · Thymeleaf", "3.5.16", "Libre", "Backend, autenticación y páginas"],
    ["Microsoft JDBC Driver for SQL Server", "El que gestiona Spring Boot", "Libre", "Conexión cifrada del backend"],
    ["Apache Maven", "3.10", "Libre", "Compilación"],
    ["Git y GitHub", "Actual", "Libre", "Versionar scripts, código y documentación, sin secretos"],
    ["Python + bcrypt", "3.13", "Libre", "Generar el hash de la contraseña de prueba"],
    ["Eraser", "Web", "Plan gratuito", "Diagramas del modelo"],
], [2.6, 2.4, 2.6, 2.8], size=9)
B.h2("4.8 Alternativas en Azure, decisión y costo")
B.p("Azure SQL Database, SQL Managed Instance y SQL Server en una máquina virtual no son equivalentes. La comparación se hizo antes de aprovisionar; las cifras de las opciones descartadas son estimaciones con una VM B2ms.")
B.tbl(["Opción", "Linked Server", "Jobs", "Multarchivo", "Restauración", "Veredicto"], [
    ["1 Azure SQL Database (5 bases)", "No; solo consulta elástica", "No; requiere trabajos elásticos", "Sin control de archivos", "Administrada a un punto en el tiempo", "No cumple"],
    ["2 SQL Managed Instance", "Sí, solo hacia SQL Server o SQL Database", "Sí", "Rutas administradas", "COPY_ONLY a URL", "Una gratis por suscripción; la segunda se paga"],
    ["3a Una VM, una instancia", "Solo en bucle", "Sí", "Sí", "Otra ubicación, no otra instancia", "Descartada: no demuestra enlace entre instancias"],
    ["3b Una VM, dos instancias", "Sí, entre dos instancias", "Sí", "Sí", "En la otra instancia", "IMPLEMENTADA"],
    ["4 Dos VMs", "Sí, por la red virtual", "Sí", "Sí", "En otra VM", "Duplica el costo sin cambiar lo que se demuestra"],
    ["5 Cinco VMs", "Sí", "Sí", "Sí", "Sí", "Excede la necesidad"],
], [2.2, 1.8, 1.4, 1.4, 1.8, 2.4], size=8.5)
B.p("Incidencias al aprovisionar: la suscripción tenía cuota 0 para la familia DSv3 en Mexico Central y la serie B no estaba disponible. Se cambió a East US y al tamaño Standard_D2as_v7 (2 vCPU, 8 GiB), el más cercano disponible con cuota. El portal mostró una tarifa de US$0.1830 por hora de cómputo con los créditos de la suscripción; con unas 60 horas al mes son cerca de US$11 de cómputo. Los discos y la IP pública se cobran aunque la VM esté detenida: el costo real se consulta en Administración de costos de Azure. Hay una alerta de presupuesto de US$50 al 50, 80 y 100 %. El crédito promocional de US$200 vence el 19 de diciembre de 2026 y no es presupuesto empresarial; después de la defensa se elimina el grupo de recursos rg-nexogest-lab.")
sec4_lab = tomar()

# =====================================================================
# 5. Inciso 5
# =====================================================================
B.h1("5 Modelo de datos y reglas de operación")
B.p("Se conserva el modelo de las figuras 2 y 3. No se renombraron tablas: cuando el enunciado sugiere otro nombre (ListaPrecio, Pago, RecepcionProveedor, MovimientoInventario, Transferencia) se documenta la equivalencia. Todo lo descrito en este inciso está implementado en los scripts 02a, 02b, 03a y 03b y desplegado en Azure.")
sec5_intro = tomar()

B.h2("5.4 Contraste con los procesos obligatorios")
B.tbl(["Proceso", "Tablas", "Estado", "Implementación"], [
    ["Productos, categorías, proveedores, clientes y listas de precios", "Corporativo: Producto, Categoria, Proveedor, Cliente, Precio · Sucursal: ProductoReplica, PrecioReplica, ClienteReplica", "Implementado", "Precio equivale a ListaPrecio (Lista + Desde). ProductoReplica incluye CategoriaId; ClienteReplica, el código corporativo. ModificadoUTC permite distribuir solo lo cambiado."],
    ["Pedidos y ventas con nodo de origen", "Pedido, LineaPedido, Venta, LineaVenta", "Implementado", "SedeOrigen con DEFAULT y CHECK por base; Usuario/Cajero; NumeroComprobante único por sede (NOR-000001)."],
    ["Inventario por sucursal y del almacén", "Existencia, Movimiento · ExistenciaAlmacen, MovimientoAlmacen", "Implementado", "Movimiento equivale a MovimientoInventario. MovimientoAlmacen traza entradas y despachos."],
    ["Recepción de proveedores y despacho", "EntradaProveedor, LineaEntrada, Traslado, LineaTraslado", "Implementado", "EntradaProveedor equivale a RecepcionProveedor; Traslado, a Transferencia."],
    ["Despachado, en tránsito y recibido", "Traslado, LineaTraslado, TrasladoLocal, LineaTrasladoLocal", "Implementado", "Estados restringidos. Lo despachado no suma al disponible de la sucursal hasta confirmar la recepción."],
    ["Devoluciones y cuentas por cobrar", "Devolucion, CuentaCobrar, Abono · AbonoConsolidado, DevolucionConsolidada", "Implementado", "Abono equivale a Pago. Saldo = importe original − abonos; no se admiten abonos mayores que el saldo."],
    ["Consolidación sin duplicados", "EventoPendiente, EventoRecibido, EventoAplicado, VentaConsolidada, SaldoPorSede", "Implementado", "Tres barreras (5.7) y bitácora BitacoraIntegracion."],
    ["Trazabilidad", "aud.Operacion en cada base", "Implementado", "Empleado, cuenta de conexión, sede, fecha e IP de cada operación (7.4)."],
], [2.2, 2.8, 1.2, 3.8], size=9)
B.h2("5.5 Claves e identificadores")
B.bul("SedeId fijo y común: 1 Central (CEN), 2 Norte (NOR), 3 Sur (SUR), 4 Este (EST), 8 Almacén Central (ALM), 9 Corporativo (COR). Cada base de sucursal guarda su sede en integ.ConfiguracionLocal.", "Sedes.")
B.bul("Pedido, Venta, LineaVenta, Abono, Devolucion, Movimiento, Traslado y EventoPendiente usan uniqueidentifier generado en el origen (NEWSEQUENTIALID). Cada sede crea identificadores únicos sin consultar a corporativo, incluso con la integración caída, y la versión secuencial reduce la fragmentación del índice agrupado.", "Operaciones.")
B.bul("NumeroComprobante = código de sede + correlativo de un SEQUENCE local (NOR-000001), con unique (SedeOrigen, NumeroComprobante). Sirve a las personas; la integración usa el GUID.", "Comprobante legible.")
B.bul("ClienteId (GUID) generado donde se registra el cliente. Corporativo asigna códigos CLI-000001 con cat.usp_GuardarCliente; una sucursal registra al cliente que llega a comprar con ops.usp_RegistrarCliente y un código con el prefijo de su sede (NOR-C-000001), de modo que dos sedes nunca generan el mismo código. El cliente queda disponible de inmediato para venderle y viaja a corporativo como aviso «Cliente», que se aplica antes que sus ventas; luego la distribución D1 lo entrega a las demás sedes con el mismo ClienteId y código. Mientras corporativo no lo confirma, en la sucursal aparece como «pendiente». La sucursal rechaza un nombre que ya existe entre sus clientes activos (error 50062); dos sedes que registren a la misma persona a la vez generan dos fichas, que corporativo puede unificar. Las ventas de contado sin cliente registrado usan el cliente genérico CLI-000000.", "Clientes.")
B.bul("Producto, Categoria, Precio y Proveedor usan int asignado en corporativo (IDENTITY). Las réplicas copian el valor recibido.", "Maestros.")
B.h2("5.6 Restricciones y reglas")
B.tbl(["Regla", "Implementación", "Objeto"], [
    ["Origen fijo de cada base", "DEFAULT y CHECK de SedeOrigen igual a la sede de la base", "Venta, Pedido"],
    ["Venta atómica", "SET XACT_ABORT ON y una transacción: Venta, LineaVenta, Movimiento, Existencia, EventoPendiente y auditoría", "ops.usp_RegistrarVenta"],
    ["No vender sin existencia ni lo que está en tránsito", "CHECK (Disponible >= 0) y UPDATE condicionado al saldo; error 50016", "Existencia"],
    ["La mercancía en tránsito no está disponible", "La sucursal solo suma al disponible al confirmar la recepción", "ops.usp_ConfirmarRecepcion"],
    ["No recibir más de lo despachado", "CHECK (Recibido BETWEEN 0 AND Despachado); igual con RecibidoConfirmado", "LineaTrasladoLocal, LineaTraslado"],
    ["Estados de traslado", "CHECK Estado IN ('Solicitado','Despachado','Recibido','RecibidoParcial','Cerrado','Anulado')", "Traslado, TrasladoLocal"],
    ["Abono no mayor que el saldo", "Saldo calculado con UPDLOCK; CHECK (Importe > 0); error 50022", "ops.usp_RegistrarAbono"],
    ["Devolución no mayor que lo vendido", "Valida vendido − ya devuelto. EstadoInspeccion IN ('Pendiente','Apta','Danada'); solo 'Apta' repone existencia", "ops.usp_RegistrarDevolucion"],
    ["El precio cobrado no cambia", "LineaVenta guarda PrecioCobrado; un precio nuevo es una vigencia nueva", "LineaVenta, Precio"],
    ["Cantidades positivas", "CHECK (Cantidad > 0)", "Todas las líneas"],
], [2.4, 5, 2.6], size=9)
B.p("Nota: el estado de inspección se escribe 'Danada' (sin ñ) en la base para evitar problemas de codificación entre herramientas; la aplicación lo muestra como «Dañada».")
B.h2("5.7 Prevención de duplicados y ejemplo de las escobas")
B.p("Tres barreras impiden contar dos veces una operación reenviada tras una falla. Primera: cada operación genera un solo aviso, con unique (OperacionId, Tipo) en EventoPendiente. Segunda: corporativo registra EventoId en EventoAplicado dentro de la misma transacción que aplica los datos; si ya existe, no los aplica. Tercera: VentaConsolidada usa como clave el mismo VentaId de la sucursal.")
B.p("Corporativo no descuenta inventario por las ventas que recibe: SaldoPorSede se reemplaza con la existencia que informa la sucursal y su hora de actualización. La tabla muestra el recorrido real con los datos de prueba (script 07), ejecutado desde la aplicación:")
B.tbl(["Paso", "Almacén", "En tránsito", "Norte disponible", "SaldoPorSede Norte", "Registro"], [
    ["Carga inicial", "240", "0", "0", "0", "Norte no recibe escobas en la carga inicial"],
    ["alm.central despacha 10", "230", "10", "0", "0", "Traslado en estado Despachado; MovimientoAlmacen −10"],
    ["inv.norte confirma 10", "230", "0", "10", "10 tras consolidar", "Movimiento +10; aviso de recepción"],
    ["vend.norte01 vende 1", "230", "0", "9", "9 tras consolidar", "Venta NOR-000001, Movimiento −1, aviso pendiente"],
    ["Se reenvía la misma venta", "230", "0", "9", "9", "EventoAplicado ya la tiene: solo se confirma"],
], [2.2, 1, 1, 1.3, 1.6, 3.4], size=9)
sec5_new = tomar()

# =====================================================================
# 6. Inciso 6
# =====================================================================
B.h1("6 Interoperabilidad y distribución de información")
B.p("Un servidor vinculado permite consultar o ejecutar objetos remotos, pero no copia datos por sí mismo. Por eso cada flujo indica qué se consulta en vivo, qué se transfiere, quién inicia la conexión y qué evita duplicados. En el laboratorio los servidores vinculados unen las dos instancias de la VM; en la empresa unirían edificios distintos por VPN. El código y la seguridad son los mismos: solo cambia el destino.")
B.h2("6.1 Servidores vinculados y permisos")
B.tbl(["Servidor vinculado", "Definido en", "Destino", "Logins que pueden usarlo → login remoto", "Permisos en el destino", "Opciones"], [
    ["LS_NEXO_SUC", "CORP", "tcp:localhost,1433 (instancia de sucursales). En la empresa: LS_CENTRAL … LS_ESTE", "Cuenta del SQL Agent de CORP y el DBA que lo configuró → lnk_cor_integra", "En cada base de sucursal: SELECT en integ.vEventosPendientes e integ.vExistencia; EXECUTE en integ.usp_ConfirmarEventos", "MSOLEDBSQL, Encrypt=yes; data access y rpc out activados"],
    ["LS_NEXO_COR", "Sucursales", "tcp:localhost,1435 (CORP). En la empresa: SRV-COR", "Cuenta del SQL Agent de sucursales y el DBA → lnk_suc_lee_corp", "SELECT en integ.vCatalogoProducto, vCatalogoPrecio, vCatalogoCliente, vUsuarioApp, vDespachosPendientes, vExistenciaAlmacen y vSaldoPorSede", "MSOLEDBSQL, Encrypt=yes; rpc out desactivado: solo lectura"],
], [1.3, 1.1, 1.9, 2.1, 2.6, 1.6], size=8.5)
B.p("Se eliminó la asignación por defecto que deja usar el enlace a todos los logins: solo los logins listados pueden usarlo. Las cuentas remotas no son sysadmin ni db_owner y solo ven el esquema integ. Las claves de lnk_cor_integra y lnk_suc_lee_corp las generó al azar el despliegue y nadie necesita conocerlas. El login lnk_lectura_tecnica, de solo lectura, queda disponible para un perfil técnico que no sea DBA.")
B.h2("6.2 Sinónimos")
B.p("En Nexo_Corporativa, el esquema suc contiene sinónimos por sede: suc.Norte_EventosPendientes, suc.Norte_Existencia y suc.Norte_ConfirmarEventos apuntan a LS_NEXO_SUC.Nexo_Norte.integ.*. En cada base de sucursal, el esquema corp tiene sinónimos hacia las vistas integ de corporativo (por ejemplo corp.vExistenciaAlmacen). Aportan valor porque ocultan la ubicación: si Norte pasara a su propio servidor, como en la empresa, solo cambiarían el servidor vinculado y los sinónimos.")
B.h2("6.3 Flujos de información")
B.tbl(["Flujo", "Qué viaja", "Modo", "Quién inicia", "Mecanismo", "Frecuencia", "Control"], [
    ["D1 Catálogos", "Productos, precios, clientes y usuarios de la app (hash)", "Transferencia incremental", "Job NexoGest_Distribucion (sucursales)", "integ.usp_TraerCatalogo: lee solo lo modificado (ModificadoUTC) y aplica MERGE", "15 min", "integ.CatalogoAplicado: lote, filas, resultado"],
    ["D2 Despachos", "Traslados despachados a la sede", "Transferencia", "Mismo Job, después del catálogo", "integ.usp_TraerDespachos crea TrasladoLocal con el mismo TrasladoId", "15 min", "PK TrasladoId; estado en tránsito"],
    ["C1 Operaciones", "Clientes nuevos de la sucursal, ventas, abonos, devoluciones y recepciones", "Transferencia", "Job NexoGest_Consolidacion (CORP)", "integ.usp_ConsolidarSede: leer, aplicar una vez y confirmar", "15 min y a demanda", "EventoAplicado, PK de destino, BitacoraIntegracion"],
    ["C2 Saldos", "Existencia de cada sucursal", "Fotografía", "Mismo Job", "Reemplaza SaldoPorSede con su hora de actualización", "15 min", "Reemplaza; nunca descuenta"],
    ["Q1 Consulta técnica", "Existencia del almacén o de una sucursal", "En vivo", "DBA en SSMS", "SELECT por el servidor vinculado", "A demanda", "Sin pantalla en la aplicación"],
    ["Q2 Consulta corporativa", "Ventas consolidadas, saldos, traslados", "Datos consolidados", "Aplicación (svc_app_corp)", "Vistas rpt.*", "A demanda", "Muestra la hora del último dato por sede"],
], [1.4, 1.8, 1.2, 1.6, 2.1, 1.1, 1.6], size=8)
B.h2("6.4 Justificación de las frecuencias")
B.p("El caso exige consolidación posterior, pero no fija un intervalo: 15 minutos es decisión técnica del equipo. Mientras tanto la venta no se pierde, porque permanece en la base de la sucursal; el intervalo solo define qué tan reciente es la vista corporativa, y los reportes de supervisión y cierre toleran ese retraso. El catálogo también se distribuye cada 15 minutos y en el mismo Job que los despachos, porque un despacho de un producto nuevo necesita que el producto ya esté en la sucursal; como solo se leen los cambios, el costo es bajo. En la defensa los Jobs se lanzan a demanda.")
B.h2("6.5 Protocolo de consolidación y reintentos")
B.lp("1 · Registro local", "El procedimiento de venta guarda la operación y su aviso pendiente en una sola transacción de la base de sucursal.")
B.lp("2 · Lectura", "El Job corporativo lee hasta 500 avisos pendientes de cada sede por LS_NEXO_SUC (con SQL dinámico, para que un fallo del enlace se pueda registrar) y los pasa a EventoRecibido.")
B.lp("3 · Aplicación", "Cada aviso se aplica en su propia transacción local. Si EventoId ya está en EventoAplicado, se cuenta como duplicado ignorado.")
B.lp("4 · Confirmación", "Corporativo ejecuta integ.usp_ConfirmarEventos por el servidor vinculado con la lista aplicada; devuelve el conteo como parámetro de salida, sin transacciones distribuidas.")
B.lp("5 · Reintento", "Si falla el paso 3 o el 4, los avisos siguen pendientes. La siguiente ejecución los vuelve a leer, el paso 3 los reconoce y el paso 4 los confirma.")
B.lp("6 · Bitácora", "BitacoraIntegracion registra corrida, sede, leídos, aplicados, duplicados, error y horas. Una sede con error no detiene a las demás; el Job queda en rojo y se ve en su historial.")
B.h2("6.6 Prueba de interrupción y resultado")
B.p("Perder Internet en una laptop no es lo mismo que interrumpir la consolidación: sin Internet la laptop no puede usar la aplicación, porque el puesto no tiene almacenamiento local. La prueba exigida interrumpe solo la integración:")
B.lp("1 ·", "Deshabilitar el login lnk_cor_integra en la instancia de sucursales y cerrar con KILL sus conexiones abiertas. Este paso es necesario: deshabilitar un login no corta las conexiones del enlace que ya están abiertas.")
B.lp("2 ·", "Registrar una venta en Norte: la aplicación sigue funcionando porque usa svc_app_norte.")
B.lp("3 ·", "Consolidar: falla, la bitácora registra «18470: Login failed for user 'lnk_cor_integra'. Reason: The account is disabled.» y la venta no está en corporativo.")
B.lp("4 ·", "Habilitar el login y consolidar dos veces: la venta queda una sola vez y deja de estar pendiente.")
B.p("Resultado (herramientas/prueba_R4.ps1, instancia de desarrollo, 2/12/2026, venta NOR-000002): correcta. P03 verificó además la confirmación perdida: 0 aplicados y 1 duplicado ignorado.")
sec6 = tomar()

# =====================================================================
# 7. Inciso 7
# =====================================================================
B.h1("7 Seguridad y control de acceso")
B.h2("7.1 Política")
B.bul("Usuarios finales, cuentas de servicio, cuentas de integración y DBA. No se comparten cuentas para operar.", "Cuatro tipos de cuenta.")
B.bul("Inician sesión en la aplicación. La contraseña se guarda con hash bcrypt en seg.UsuarioApp (corporativo) y en una copia de solo lectura en cada sucursal; la aplicación la valida con seg.usp_ObtenerCredencial, primero en corporativo y, si no responde, en la copia de la sucursal. No tienen login de SQL Server: cada empleado es un usuario de base de datos sin inicio de sesión (WITHOUT LOGIN), miembro de su rol.", "Usuarios finales.")
B.bul("svc_app_central, _norte, _sur, _este (cada una solo en su base) y svc_app_corp. Solo tienen CONNECT, IMPERSONATE sobre los empleados de su base y EXECUTE sobre seg.usp_ObtenerCredencial; ningún permiso directo sobre tablas. El backend ejecuta cada operación con EXECUTE AS USER = '<empleado>' y REVERT en el mismo lote. Sus claves las genera al azar el despliegue y quedan en C:\\NexoGest\\secretos.properties, legible solo por SYSTEM y Administradores: nunca en Git, Word ni capturas.", "Cuentas de servicio.")
B.bul("lnk_cor_integra, lnk_suc_lee_corp y lnk_lectura_tecnica (6.1).", "Cuentas de integración.")
B.bul("Login individual por integrante técnico, miembro de sysadmin, no usado en la aplicación. La cuenta sa está deshabilitada en ambas instancias.", "DBA.")
B.bul("Cada sucursal tiene su base y su cuenta de servicio; ningún usuario de una sede existe en la base de otra. TRUSTWORTHY y DB_CHAINING desactivados. En Nexo_Corporativa, Row-Level Security filtra VentaConsolidada, DetalleConsolidado, AbonoConsolidado y DevolucionConsolidada: el gerente de sucursal ve solo su sede (seg.UsuarioSede).", "Separación por sucursal.")
B.bul("Solo el DBA crea, modifica o elimina cuentas y permisos; los cambios quedan en SQL Server Audit y en seg.BitacoraPrivilegios.", "Altas, bajas y cambios.")
B.bul("La regla de IP decide quién llega al servicio; la identidad la deciden la cuenta, el rol y la sede.", "Red.")
B.h2("7.2 Roles de base de datos (scripts 04b y 04c)")
B.tbl(["Rol", "Base", "Concedido", "Denegado o ausente"], [
    ["rol_vendedor", "Sucursal", "EXECUTE ops.usp_RegistrarVenta y ops.usp_RegistrarCliente; SELECT cat.vPrecioVigente, cat.ClienteReplica, ops.vExistencia", "DENY INSERT/UPDATE/DELETE en cat.PrecioReplica; abonos"],
    ["rol_cajero", "Sucursal", "EXECUTE ops.usp_RegistrarAbono; SELECT ops.vSaldosCliente, ops.Venta", "Administrar usuarios o precios"],
    ["rol_inventario", "Sucursal", "EXECUTE ops.usp_ConfirmarRecepcion, ops.usp_InspeccionarDevolucion; SELECT ops.vExistencia, ops.vTrasladosEnTransito, ops.Movimiento", "Vender; despachar"],
    ["rol_gerente_sucursal", "Sucursal + rpt (RLS)", "SELECT esquemas ops y cat; EXECUTE ops.usp_RegistrarDevolucion y ops.usp_RegistrarCliente; SELECT rpt.* en corporativo", "Ver ventas de otra sede"],
    ["rol_cxc", "Sucursal / corporativo", "SELECT ops.vSaldosCliente, ops.CuentaCobrar, ops.Abono · cons.AbonoConsolidado, rpt.vVentasPorSede", "Insertar o anular abonos"],
    ["rol_almacen", "Corporativa", "EXECUTE alm.usp_RegistrarEntrada, alm.usp_CrearTraslado, alm.usp_Despachar; SELECT integ.vExistenciaAlmacen, rpt.vTraslados, cat.Producto, cat.Proveedor, cat.Sede", "Confirmar la recepción en destino"],
    ["rol_admin_comercial", "Corporativa", "EXECUTE cat.usp_GuardarProducto, cat.usp_GuardarPrecio, cat.usp_GuardarCliente; SELECT esquema cat", "DENY INSERT/UPDATE/DELETE en cons"],
    ["rol_gerente_general", "Corporativa", "SELECT esquema rpt", "Leer tablas sin pasar por reportes; modificar"],
    ["rol_auditor", "Todas", "SELECT en los esquemas de datos y aud; VIEW DEFINITION; usuarios de la app sin el hash", "DENY DML y EXECUTE de operación; DENY SELECT de HashClave"],
    ["rol_integracion", "Todas", "SELECT integ.v*; EXECUTE integ.usp_ConfirmarEventos (sucursales)", "Leer o modificar ops directamente"],
], [1.9, 1.5, 4.4, 2.2], size=8.5)
B.h2("7.3 Matriz de usuarios y pruebas (resultado)")
B.p("La prueba sql/pruebas/P02_matriz_permisos_local.sql ejecutó 29 comprobaciones con EXECUTE AS en la instancia de desarrollo el 1 de diciembre de 2026, con los mismos scripts desplegados en Azure: 29 de 29 correctas. Extracto:")
B.tbl(["Usuario", "Rol", "Acción permitida (resultado)", "Acción denegada (resultado)"], [
    ["vend.norte01", "rol_vendedor", "Vender 1 escoba (permitido)", "Modificar la lista de precios (error 229)"],
    ["caja.norte01", "rol_cajero", "Abono de C$100 (permitido)", "Crear un usuario (error 15247)"],
    ["inv.norte", "rol_inventario", "Consultar existencias (permitido)", "Registrar una venta (error 229)"],
    ["cxc.norte", "rol_cxc", "Consultar saldos (permitido)", "Insertar un abono directo (error 229)"],
    ["aud.general", "rol_auditor", "Consultar la bitácora y los usuarios sin hash (permitido)", "Borrar auditoría (229); ver hashes (230)"],
    ["svc_app_norte", "Cuenta de servicio", "Actuar como vend.norte01 (permitido)", "Actuar como dbo (15517); entrar a Nexo_Sur (916)"],
    ["lnk_cor_integra", "rol_integracion", "Leer avisos pendientes (permitido)", "Leer la tabla de ventas (error 229)"],
    ["gg.direccion", "rol_gerente_general", "Reporte de ventas de todas las sedes", "Leer la tabla consolidada directa (229); modificar precios (229)"],
    ["gs.norte / gs.sur", "rol_gerente_sucursal", "gs.norte ve su sede en el reporte", "gs.sur ve 0 filas de Norte (RLS)"],
    ["com.admin", "rol_admin_comercial", "Publicar un precio nuevo (permitido)", "Modificar una venta consolidada (error 229)"],
    ["alm.central", "rol_almacen", "Crear un traslado a Sur (permitido)", "Cambiar precios (error 229)"],
    ["svc_app_corp", "Cuenta de servicio", "—", "Entrar a Nexo_Norte (error 916)"],
], [1.6, 1.7, 3.3, 3.4], size=8.5)
B.h2("7.4 Trazabilidad: quién hizo qué, cuándo y desde qué sede")
B.bul("Cada base tiene aud.Operacion: operación, tipo, objeto, empleado (USER_NAME() bajo EXECUTE AS), cuenta de conexión (ORIGINAL_LOGIN()), sede, fecha UTC, IP informada por el backend y resultado, escritos en la misma transacción que la operación. Ejemplo real: Venta · empleado vend.norte01 · cuenta svc_app_norte · sede 2 · OK; Despacho · alm.central · svc_app_corp.", "Operaciones de negocio.")
B.bul("Venta.Cajero, Movimiento.Usuario, Devolucion.AutorizadoPor y TrasladoLocal.RecibidoPor guardan al empleado, no la cuenta de servicio.", "Columnas de origen.")
B.bul("SQL Server Audit (NexoGest_Auditoria) registra inicios de sesión exitosos y fallidos, cambios de roles, logins y permisos; en cada base, cambios de precios y borrados en ops, cons y aud.", "Auditoría de servidor.")
B.bul("La aplicación registra cada inicio de sesión exitoso o fallido con la IP de origen.", "Aplicación.")
B.bul("La IP registrada identifica una red, no a una persona.", "Límite.")
B.h2("7.5 Correspondencia con los perfiles del enunciado")
B.p("Administrador de sucursal = Gerente de Sucursal; Dirección = Gerente General; Contabilidad = consulta de cuentas por cobrar; Compras y Administración comercial = rol_admin_comercial. Se agrega Auditor. De los dos puestos de caja, uno es Vendedor y otro Cajero. La aplicación implementa nueve perfiles.")
sec7 = tomar()

# =====================================================================
# Aplicación
# =====================================================================
B.h1("Aplicación de gestión comercial (entregable 11)")
B.p("NexoGest es una aplicación web con tres capas: páginas generadas en el servidor (Thymeleaf), lógica y seguridad (Spring Boot y Spring Security) y datos (las cinco bases). El navegador nunca recibe credenciales SQL; la política de seguridad de contenido solo permite scripts y estilos del propio servidor (más las fuentes tipográficas de Google Fonts) y las cookies de sesión son HttpOnly y SameSite estricto.")
B.tbl(["Perfil", "Usuario de prueba", "Pantalla", "Base y operación"], [
    ["Vendedor", "vend.<sede>01", "Registrar venta, registrar cliente nuevo y ver existencias", "Sucursal · ops.usp_RegistrarVenta y ops.usp_RegistrarCliente"],
    ["Cajero", "caja.<sede>01", "Cuentas por cobrar y abonos", "Sucursal · ops.usp_RegistrarAbono"],
    ["Cuentas por cobrar", "cxc.norte", "Consultar saldos", "Sucursal · ops.vSaldosCliente"],
    ["Encargado de inventario", "inv.<sede>", "Mercancía en tránsito y recepción", "Sucursal · ops.usp_ConfirmarRecepcion"],
    ["Gerente de sucursal", "gs.<sede>", "Existencias, ventas, clientes y consolidado de su sede", "Sucursal + corporativo con RLS"],
    ["Encargado de almacén", "alm.central", "Existencias del almacén y despachos", "Corporativo · alm.usp_CrearTraslado y alm.usp_Despachar"],
    ["Administración comercial", "com.admin", "Precios y clientes", "Corporativo · cat.usp_GuardarPrecio y cat.usp_GuardarCliente"],
    ["Gerente general", "gg.direccion", "Reportes consolidados", "Corporativo · rpt.*"],
    ["Auditor", "aud.general", "Operaciones y corridas de integración", "Corporativo · aud.Operacion y BitacoraIntegracion"],
], [2, 1.8, 3, 3.2], size=9)
B.p("Despliegue en Azure: el script herramientas/desplegar_azure.ps1 copia la aplicación a C:\\NexoGest, genera claves nuevas para las cuentas de servicio y un certificado autofirmado de 180 días, y registra una tarea programada que inicia la aplicación con Windows (HTTPS 443, cuenta SYSTEM). El navegador muestra una advertencia porque el certificado es autofirmado: el canal está cifrado con TLS, pero ninguna autoridad respalda la identidad del servidor; en la empresa se usaría un certificado emitido para el dominio interno.")
B.p("Flujo probado de punta a punta en la aplicación (1 de diciembre de 2026, instancia de desarrollo): alm.central despachó 10 escobas a Norte (almacén 240 → 230); tras la distribución, inv.norte vio 10 en tránsito y 0 disponibles y confirmó la recepción; vend.norte01 vendió 1 (NOR-000001, quedan 9); tras la consolidación, gg.direccion vio la venta de C$250.00 y el saldo de Norte en 9. En Azure se comprobó el acceso desde una PC autorizada por HTTPS el 2 de diciembre de 2026.")
B.img(EVI("web_desde_pc_azure.png"), width_in=5.4)
B.p("Después de la actualización del 2 de diciembre de 2026 (clientes en sucursal y nueva interfaz), la web en Azure muestra el diseño nuevo:")
B.img(EVI("web_nueva_interfaz_azure.png"), width_in=4.2)
B.cap("Evidencia 2. La aplicación en Azure abierta desde la PC de un integrante (HTTPS a la IP pública de la VM), con el usuario vend.central01; la credencial se validó en corporativo.")
sec_app = tomar()

# =====================================================================
# 8. Respaldo y recuperación
# =====================================================================
B.h1("8 Aseguramiento, respaldo y recuperación")
B.h2("8.1 Política de respaldos")
B.tbl(["Tipo", "Frecuencia", "Bases", "Destino y retención", "Propósito"], [
    ["Completo + RESTORE VERIFYONLY", "Diario, 18:30 (hora del servidor, UTC)", "Las cinco bases, NexoDBA, master y msdb", "F:\\Backup (sucursales) · F:\\CORP\\Backup (CORP) · 7 días", "Base de toda restauración; incluye logins, Jobs e historial"],
    ["Diferencial", "Cada 6 h", "Bases con un completo previo (no master)", "Mismas carpetas · 7 días", "Acortar la cadena de logs"],
    ["Log de transacciones", "Cada 15 min", "Bases en modelo FULL", "Mismas carpetas · 7 días", "RPO de 15 min y recuperación a un instante"],
], [2.1, 1.8, 2.2, 2.4, 2.1], size=9)
B.p("Todos los respaldos usan CHECKSUM y compresión y se nombran <base>_<tipo>_<fecha>. Las cinco bases operativas están en modelo de recuperación FULL; NexoDBA, msdb y master, en SIMPLE. Regla 3-2-1 adaptada: copia 1, en el disco de datos de la VM; copia 2, fuera de la VM (Blob Storage privado o descarga cifrada por el DBA); copia 3, en otro medio del equipo. En el laboratorio está implementada la copia 1; las copias 2 y 3 están definidas pero no implementadas para no generar costos adicionales. En la empresa, la rotación de dos discos externos del presupuesto cumple la copia fuera del servidor.")
B.h2("8.2 Objetivos de recuperación")
B.tbl(["Entorno", "RPO", "RTO", "Justificación"], [
    ["Bases de sucursal", "15 min", "1 h", "Una venta registrada después del último log puede perderse, pero el cliente tiene su comprobante y la sucursal puede reingresarla. La restauración de una base pequeña tarda segundos; el resto del tiempo es diagnóstico y reconexión."],
    ["Base corporativa", "15 min (y 0 para operaciones de sucursal)", "2 h", "Lo consolidado se puede reconstruir: los avisos siguen en las sucursales hasta que corporativo los confirma, y SaldoPorSede se vuelve a informar."],
    ["Aplicación web", "No guarda datos", "30 min", "Se reinstala con desplegar_azure.ps1 -Web."],
], [2, 1.6, 1, 5.4], size=9)
B.h2("8.3 Pruebas obligatorias")
B.p("NexoDBA (script 08a) aporta los procedimientos para respaldar, limpiar y restaurar cadenas, y la tabla dbo.PruebaRecuperacion, que registra fecha, responsable, respaldo usado, duración, pérdida de datos, validación y resultado. Las restauraciones de prueba siempre crean una base con otro nombre: nunca reemplazan la original.")
B.tbl(["Prueba", "Escenario y procedimiento", "Resultado en la instancia de desarrollo (2 dic. 2026)"], [
    ["R1 · Recuperar una sucursal", "Pérdida de Nexo_Norte: completo + diferencial + log restaurados en Nexo_Norte_R1; CHECKDB y comparación con la original", "Correcta · 1 s · sin pérdida (1 venta, C$250.00 y 149 unidades iguales)"],
    ["R2 · Datos eliminados", "DELETE accidental de la lista mayorista; restauración a un instante anterior (STOPAT) en Nexo_Corporativa_R2 y reinserción con los Id originales", "Correcta · 6 s · 8 de 8 precios recuperados"],
    ["R3 · Corporativo en otra instancia", "Restaurar el último completo de Nexo_Corporativa en la otra instancia como Nexo_Corporativa_R3; listar usuarios a reasociar", "Correcta · 1 s · 4 grupos de archivos y 6 archivos, CHECKDB sin errores"],
    ["R4 · Reanudar la consolidación", "Interrupción de la integración, venta durante el corte y consolidación posterior (6.6)", "Correcta · la venta NOR-000002 llegó una sola vez"],
], [2.2, 4.4, 3.4], size=9)
B.p("Estado en Azure: los scripts de respaldo y las pruebas están en el paquete de despliegue (desplegar_azure.ps1 -Respaldos y pruebas_recuperacion.ps1), pero el equipo decidió no ejecutarlos en Azure en esta entrega. Por eso los resultados de esta tabla corresponden a la instancia de desarrollo y no a la VM.")
B.h2("8.4 Otros escenarios y respuesta prevista")
B.tbl(["Escenario", "Respuesta"], [
    ["Pérdida del disco de datos (F:)", "Recrear el disco, restaurar desde la copia fuera de la VM (copia 2) y reconsolidar; las sucursales conservan sus pendientes."],
    ["Caída de la VM", "Reiniciar desde el portal; si no arranca, restaurar en una VM nueva con el despliegue y los respaldos. Los Jobs y la web arrancan solos."],
    ["Credenciales comprometidas", "Deshabilitar el login afectado; renovar claves de servicio e integración (desplegar_azure.ps1 -Web y reconfigurar los enlaces); revisar SQL Server Audit."],
    ["Incidente de seguridad en la web", "Quitar la regla 443 del NSG, revisar el registro de la aplicación y aud.Operacion, y restaurar a un instante anterior si hubo alteraciones."],
], [3, 7], size=9)
B.p("La restauración de una base no garantiza por sí sola la coherencia de las operaciones distribuidas: tras restaurar corporativo se vuelve a ejecutar la consolidación, que trae los avisos aún pendientes en cada sucursal y reconoce los ya aplicados.")
sec8 = tomar()

# =====================================================================
# 9. Multarchivo
# =====================================================================
B.h1("9 Almacenamiento físico multarchivo")
B.p("Nexo_Corporativa (script 01b) usa varios archivos y grupos de archivos. En Azure sus archivos de datos están en F:\\CORP\\Data y el log en G:\\CORP\\Log.")
B.tbl(["Grupo de archivos", "Archivo lógico", "Archivo físico", "Tamaño inicial", "Crecimiento", "Contenido"], [
    ["PRIMARY", "NexoCorp_Primario", "Nexo_Corporativa.mdf", "32 MB", "32 MB", "Solo objetos de sistema"],
    ["FG_MAESTROS", "NexoCorp_Maestros1", "Nexo_Corp_Maestros1.ndf", "64 MB", "64 MB", "Catálogos (cat.*) y seguridad de la app (seg.*)"],
    ["FG_OPERACIONES (por defecto)", "NexoCorp_Operaciones1", "Nexo_Corp_Operaciones1.ndf", "128 MB", "64 MB", "Almacén (alm.*), consolidado (cons.*), integración (integ.*) y auditoría (aud.*)"],
    ["FG_OPERACIONES", "NexoCorp_Operaciones2", "Nexo_Corp_Operaciones2.ndf", "128 MB", "64 MB", "Segundo archivo del mismo grupo: SQL Server reparte las páginas entre ambos"],
    ["FG_INDICES", "NexoCorp_Indices1", "Nexo_Corp_Indices1.ndf", "64 MB", "64 MB", "Seis índices no agrupados"],
    ["(registro)", "NexoCorp_Log", "Nexo_Corporativa_log.ldf", "128 MB", "64 MB", "Registro de transacciones"],
], [1.9, 1.8, 2.1, 1, 1, 2.6], size=8.5)
B.p("Distribuir bases en distintos nodos (cuatro sucursales y corporativo) reparte la operación entre sedes y servidores; distribuir archivos dentro de una base organiza su almacenamiento. Varios archivos no mejoran el rendimiento por sí solos: en el laboratorio todos están en el mismo disco F:. El beneficio aquí es administrativo: separar datos maestros, operativos e índices, controlar el crecimiento por grupo y permitir respaldos o mantenimiento por grupo de archivos. En la empresa los grupos podrían ir en discos distintos.")
B.p("Verificación (en SSMS, conectado a CORP): SELECT fg.name, df.name, df.physical_name, df.size*8/1024 AS MB FROM Nexo_Corporativa.sys.database_files df LEFT JOIN Nexo_Corporativa.sys.filegroups fg ON fg.data_space_id = df.data_space_id; la prueba R3 confirmó que la restauración conserva los 4 grupos y los 6 archivos.")
sec9 = tomar()

# =====================================================================
# 10. Documentación técnica y trazabilidad
# =====================================================================
B.h1("10 Documentación técnica y trazabilidad")
B.p("Todo está versionado en el repositorio del proyecto (https://github.com/Proexample12/Nexo-Guest), con instrucciones en el README. Ningún archivo contiene contraseñas.")
B.tbl(["Documento o evidencia", "Dónde está"], [
    ["Inventario de infraestructura", "Inciso 4.5; sql/00_inventario_instancia.sql; despliegue.log en la VM"],
    ["Diagramas UML de despliegue", "Figuras 1A y 1B (figuras/generar_uml.py)"],
    ["Modelo de datos y diccionario", "Figuras 2 y 3, anexos; sql/02a y 02b (estructura definitiva)"],
    ["Política y matriz de seguridad", "Inciso 7; sql/04a a 04d; sql/pruebas/P02"],
    ["Diseño de interoperabilidad", "Inciso 6; sql/05a a 05d; sql/pruebas/P03"],
    ["Plan de respaldo y recuperación", "Inciso 8; sql/08a, 08b; sql/pruebas/R1 a R3; herramientas/prueba_R4.ps1"],
    ["Documentación de objetos", "Comentarios de cabecera de cada script: propósito, variables, dónde se ejecuta y orden"],
    ["Mantenimiento y monitoreo", "sql/06a y 06b: CHECKDB e índices semanales (dba.BitacoraMantenimiento), historial de Jobs, BitacoraIntegracion, Query Store activo en las cinco bases"],
    ["Arquitectura de la aplicación", "Sección «Aplicación de gestión comercial»; app/LEEME.md"],
    ["Bitácora de pruebas y cambios", "Tabla 10.1; NexoDBA.dbo.PruebaRecuperacion; historial de Git"],
], [3.5, 6.5], size=9)
B.p("Diccionario desde el catálogo: SELECT s.name AS esquema, t.name AS tabla, c.name AS columna, ty.name AS tipo, c.max_length, c.is_nullable FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id JOIN sys.columns c ON c.object_id = t.object_id JOIN sys.types ty ON ty.user_type_id = c.user_type_id ORDER BY s.name, t.name, c.column_id;")
B.h2("10.1 Bitácora de pruebas, incidencias y acciones correctivas")
B.tbl(["Fecha", "Evento", "Resultado o acción correctiva"], [
    ["01/12/2026", "Scripts 01–07 en la instancia de desarrollo; pruebas P01 (19), P02 (29), P03 (21) y P04 (Jobs)", "Todas correctas"],
    ["01/12/2026", "Índice filtrado rechazado por QUOTED_IDENTIFIER desactivado en sqlcmd", "Se agregó SET QUOTED_IDENTIFIER ON a los scripts 02"],
    ["01/12/2026", "La limpieza de historial de Jobs (sp_purge_jobhistory solo con fecha) borró 102 registros antiguos de otros Jobs de la PC de desarrollo", "Corregido: ahora limpia Job por Job y solo los de NexoGest"],
    ["01/12/2026", "Primera ejecución del Job de distribución: tiempo agotado en Nexo_Este (107 s); Norte sí recibió el traslado", "La siguiente ejecución tardó menos de 1 s. Causa no confirmada; se vigila con el historial del Job"],
    ["01/12/2026", "Contraseña de prueba de la app en texto plano dentro de un script", "Bloqueado antes de guardarse; el script recibe solo el hash bcrypt"],
    ["01/12/2026", "Creación de la VM: cuota 0 de vCPU en Mexico Central y nombre ocupado por el intento fallido", "Cambio a East US, tamaño D2as_v7 y nombre VM-NEXO-LAB01"],
    ["02/12/2026", "sqlcmd de la VM no aceptaba rutas como F:\\data en -v", "Las variables se pasan como variables de entorno del proceso"],
    ["02/12/2026", "keytool escribe por stderr y detuvo el script; PowerShell 5.1 rechazó el certificado al verificar", "Se evalúa el código de salida; la verificación usa curl -k"],
    ["02/12/2026", "Despliegue en Azure: 44 pasos de bases, web HTTPS y acceso desde una PC autorizada", "Correcto"],
    ["02/12/2026", "Pruebas R1–R4 de recuperación en la instancia de desarrollo", "Correctas (8.3); en Azure no ejecutadas por decisión del equipo"],
    ["02/12/2026", "Revisión del diseño: la sucursal no podía registrar clientes nuevos (solo corporativo)", "Se agregó ops.usp_RegistrarCliente y el aviso «Cliente»; prueba P05 en la instancia de desarrollo: 14 de 14 correctas. Desplegado en Azure el 2/12/2026"],
    ["02/12/2026", "Rediseño de la interfaz web a pedido del equipo (tipografía, espaciado, tablas, total estimado de la venta)", "Revisadas todas las pantallas en la instancia de desarrollo, en escritorio y celular. Desplegado en Azure el 2/12/2026 con herramientas/actualizar_azure.ps1, sin borrar datos"],
], [1.3, 4.6, 4.1], size=8.5)
sec10 = tomar()

# =====================================================================
# 11, 12 y 14
# =====================================================================
B.h1("11 Entregables")
B.tbl(["N.º", "Entregable", "Estado", "Evidencia"], [
    ["1", "Arquitectura e infraestructura", "Completo", "Incisos 3 y 4; figuras 1A y 1B; inventario comprobado"],
    ["2", "Nodos implementados", "Completo en Azure", "VM-NEXO-LAB01 con dos instancias y cinco bases"],
    ["3", "Modelo de datos y objetos SQL", "Completo", "Scripts 01–03; inciso 5"],
    ["4", "Política y matriz de seguridad", "Completo y probado", "Scripts 04; P02 (29/29)"],
    ["5", "Interoperabilidad distribuida", "Completo y probado", "Scripts 05; P03 (21/21) y P05 (14/14, cliente nuevo en sucursal); carga inicial en Azure por servidores vinculados"],
    ["6", "Base multarchivo", "Completo en Azure", "Script 01b; inciso 9"],
    ["7", "Plan de aseguramiento y recuperación", "Diseñado y probado en desarrollo", "Inciso 8; R1–R4 correctas en desarrollo; pendientes en Azure"],
    ["8", "Mantenimiento, automatización y monitoreo", "Completo en Azure", "Scripts 06; Jobs habilitados; bitácoras"],
    ["9", "Expediente técnico y scripts", "Completo", "Repositorio GitHub; inciso 10"],
    ["10", "Presentación y defensa", "Guion listo", "Inciso 13"],
    ["11", "Aplicación de gestión comercial", "Completo en Azure", "Nueve perfiles; flujo de las escobas probado; HTTPS"],
], [0.6, 3, 2.2, 4.2], size=9)
B.h1("12 Secuencia de trabajo seguida")
B.p("1) Análisis del caso y matriz de brechas; 2) arquitectura y UML; 3) aprovisionamiento de la VM y la segunda instancia (script 00 para el inventario); 4) bases, modelo y datos de prueba (01, 02, 07); 5) procedimientos (03); 6) seguridad y auditoría (04); 7) servidores vinculados, distribución y consolidación (05); 8) Jobs de mantenimiento (06); 9) respaldo y pruebas de recuperación (08); 10) aplicación web; 11) despliegue integrado en Azure con herramientas/desplegar_azure.ps1 y versionado en GitHub.")
sec1112 = tomar()

B.h1("14 Criterios de calidad: autoevaluación")
B.tbl(["Dimensión", "Cómo se cumple"], [
    ["Coherencia arquitectónica", "Cinco bases con papeles distintos, dos instancias, flujos D/C/Q documentados y probados"],
    ["Corrección técnica", "Scripts idempotentes que se ejecutan de principio a fin; integridad con claves, CHECK y transacciones"],
    ["Seguridad", "Mínimo privilegio, EXECUTE AS por empleado, RLS, auditoría, sin contraseñas en archivos ni en Git, sa deshabilitado"],
    ["Resiliencia", "Respaldos verificados y cuatro pruebas de recuperación correctas (en desarrollo)"],
    ["Interoperabilidad", "Intercambio controlado, reintentos sin duplicados y bitácora de cada corrida"],
    ["Administración y rendimiento", "Jobs de mantenimiento, Query Store, índices revisados, memoria máxima configurada"],
    ["Documentación", "Este documento, README, cabeceras de scripts, bitácoras y evidencias"],
    ["Trabajo colaborativo", "Repositorio compartido y guion de defensa con un papel para cada integrante"],
    ["Aplicación de usuario", "Nueve perfiles, integración real con las bases y separación entre la aplicación y SSMS"],
], [3, 7], size=9)
sec14 = tomar()

# =====================================================================
# 13. Demostración (bloque conservado y actualizado)
# =====================================================================
set_text(P(181), "13 Demostración y defensa")
set_text(P(182), "La defensa se hace sobre el laboratorio en Azure. Antes de empezar: encender VM-NEXO-LAB01, agregar en el NSG una regla 443 para la IP del campus y comprobar que la aplicación abre. El escritorio remoto (3389) se usa desde una red que lo permita; si el campus lo bloquea, la parte de SSMS se muestra desde otra red o con capturas de respaldo.")
set_text(P(183), "Todos los usuarios de prueba comparten la contraseña de laboratorio elegida por el equipo (no está en el repositorio). Ninguna captura debe mostrar contraseñas ni el archivo secretos.properties.")
set_text(P(185), "Entrar como alm.central, mostrar 240 escobas en el almacén y despachar 10 a Norte: el almacén baja a 230 y el traslado queda en tránsito. Despachar no equivale a recibir.", bold_label="1 · Almacén")
set_text(P(186), "Lanzar NexoGest_Distribucion (o esperar 15 min). Entrar como inv.norte: 10 en tránsito y 0 disponibles. Confirmar la recepción: 10 disponibles.", bold_label="2 · Inventario")
set_text(P(187), "Entrar como vend.norte01 y vender 1 escoba: comprobante NOR-000001 y quedan 9. Mostrar que el vendedor no tiene opción para cambiar precios.", bold_label="3 · Ventas")
set_text(P(188), "Lanzar NexoGest_Consolidacion. Entrar como gg.direccion: la venta aparece una vez y el saldo de Norte es 9, no 8. Entrar como gs.sur: el consolidado no muestra ventas de Norte (RLS). Opcional: herramientas/prueba_R4.ps1 para la interrupción y el reintento.", bold_label="4 · Corporativo")
set_text(P(189), "En SSMS dentro de la VM: consulta técnica por servidor vinculado (SELECT * FROM LS_NEXO_COR.Nexo_Corporativa.integ.vExistenciaAlmacen desde la instancia de sucursales), bitácora de integración, archivos y grupos de Nexo_Corporativa, historial de los Jobs, un permiso denegado con EXECUTE AS USER y la auditoría.", bold_label="5 · Administración")
set_text(P(194), "La venta demuestra la integración, no la recuperación. Las pruebas de recuperación se ejecutan con scripts que nunca reemplazan la base original.")
set_text(P(195), "sql/pruebas/R1_recuperar_sucursal.sql: restaura la cadena de Nexo_Norte en Nexo_Norte_R1, comprueba integridad y compara con la original.", bold_label="R1 · Recuperar una sucursal")
set_text(P(196), "sql/pruebas/R2_recuperar_datos_eliminados.sql: borra la lista mayorista, restaura a un instante anterior y reinserta las filas.", bold_label="R2 · Recuperar datos eliminados")
set_text(P(197), "sql/pruebas/R3_restaurar_corporativo_otra_instancia.sql: restaura Nexo_Corporativa en la instancia de sucursales.", bold_label="R3 · Recuperar corporativo")
set_text(P(198), "herramientas/prueba_R4.ps1: interrumpe solo la integración, registra una venta, la restablece y comprueba que la venta llega una vez.", bold_label="R4 · Reanudar la consolidación")
set_text(P(200), "Cada prueba queda en NexoDBA.dbo.PruebaRecuperacion con responsable, fecha, respaldo usado, duración, pérdida de datos, validación y resultado; en la defensa se muestra esa tabla. RPO = pérdida máxima tolerable (15 min); RTO = tiempo objetivo para recuperar el servicio (1 h sucursal, 2 h corporativo).")
set_text(P(202), "Multarchivo: consulta de sys.database_files y sys.filegroups (inciso 9). Mantenimiento: historial de NexoGest_Mantenimiento_* y dba.BitacoraMantenimiento. Seguridad: probar permisos por rol y sucursal sin usar la cuenta DBA como usuario de ventas. Explicar también las incidencias de la tabla 10.1.")
set_text(P(203), "Referencia: enunciado del proyecto, incisos 1 a 14.")

# =====================================================================
# Fuentes adicionales
# =====================================================================
extra_src = [
    B.link("Microsoft Learn · Diferencias de T-SQL entre SQL Server y Azure SQL Database", "https://learn.microsoft.com/azure/azure-sql/database/transact-sql-tsql-differences-sql-server"),
    B.link("Microsoft Learn · Comparación de características de Azure SQL Database y SQL Managed Instance", "https://learn.microsoft.com/azure/azure-sql/database/features-comparison"),
    B.link("Microsoft Learn · Oferta gratuita de SQL Managed Instance", "https://learn.microsoft.com/azure/azure-sql/managed-instance/free-offer"),
    B.link("Microsoft Learn · Servidores vinculados (motor de base de datos)", "https://learn.microsoft.com/sql/relational-databases/linked-servers/linked-servers-database-engine"),
    B.link("Microsoft Learn · Información general de copias de seguridad (SQL Server)", "https://learn.microsoft.com/sql/relational-databases/backup-restore/backup-overview-sql-server"),
    B.link("Microsoft Learn · Seguridad de nivel de fila", "https://learn.microsoft.com/sql/relational-databases/security/row-level-security"),
    B.link("Azure · Precios de máquinas virtuales Windows", "https://azure.microsoft.com/pricing/details/virtual-machines/windows/"),
    B.link("Spring Boot · Documentación de referencia", "https://docs.spring.io/spring-boot/"),
    B.link("Repositorio del proyecto NexoGest", "https://github.com/Proexample12/Nexo-Guest"),
]
B.out.clear()

# =====================================================================
# Orden final del cuerpo
# =====================================================================
pb = lambda: B.br()
R = lambda a, b: ch[a:b + 1]
def salto_antes(el):
    docx.text.paragraph.Paragraph(el, doc).paragraph_format.page_break_before = True

order = []
order += R(0, 63)                      # portada → 3.3
order += fig_section + [ch[68]]        # UML A y B
order += R(69, 73)                     # componentes
order += [ch[74]] + sec34              # 3.4
salto_antes(sec4_intro[0]); order += sec4_intro + [pb()]
order += R(106, 132) + [pb()]          # 4.1–4.4 empresa
order += sec4_lab                      # 4.5–4.8 laboratorio
salto_antes(sec5_intro[0]); order += sec5_intro
P(93).paragraph_format.page_break_before = True
order += R(88, 91) + R(93, 105)        # 5.1–5.3
order += sec5_new + [pb()]
order += R(176, 179)                   # 5.8 índices (sin el salto 180: la sección 6 ya empieza en página nueva)
for bloque in (sec6, sec7, sec_app, sec8, sec9, sec10, sec1112):
    salto_antes(bloque[0]); order += bloque
salto_antes(ch[181]); order += R(181, 203)   # 13 demostración
salto_antes(sec14[0]); order += sec14
salto_antes(ch[134]); order += R(134, 150) + extra_src + [ch[151]]
order += R(152, 175)                   # anexos

for el in list(body.iterchildren()):
    body.remove(el)
for el in order:
    body.append(el)
ultimo = list(body.iterchildren())[-1]
if ultimo.tag == qn("w:p") and ultimo.find(".//" + qn("w:br")) is not None and not "".join(ultimo.itertext()).strip():
    body.remove(ultimo)
body.append(sect)
doc.core_properties.title = "NexoGest · Diseño e implementación de la base de datos distribuida (v3)"
doc.save(OUT)
print("guardado", OUT)
