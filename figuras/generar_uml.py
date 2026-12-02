import sys, math, os
SALIDA = os.path.dirname(os.path.abspath(__file__))
from PIL import Image, ImageDraw, ImageFont
F = "C:/Windows/Fonts/"
def font(sz, b=False): return ImageFont.truetype(F + ("arialbd.ttf" if b else "arial.ttf"), sz)
INK = (24, 42, 58); GRID = (110, 125, 140); BOXBG = (255, 255, 255); INNER = (238, 243, 247)
COL = {'A': (31, 94, 168), 'S': (110, 110, 110), 'Q': (128, 60, 160), 'D': (30, 130, 70), 'C': (214, 110, 20), 'V': (24, 42, 58)}

def node(d, x0, y0, x1, y1, title, sub=None, depth=14, fill=BOXBG, tsz=26):
    d.polygon([(x0, y0), (x0 + depth, y0 - depth), (x1 + depth, y0 - depth), (x1, y0)], fill=(220, 229, 236), outline=INK)
    d.polygon([(x1, y0), (x1 + depth, y0 - depth), (x1 + depth, y1 - depth), (x1, y1)], fill=(205, 216, 226), outline=INK)
    d.rectangle([x0, y0, x1, y1], fill=fill, outline=INK, width=2)
    d.text((x0 + 16, y0 + 12), title, font=font(tsz, True), fill=INK)
    if sub: d.text((x0 + 16, y0 + 12 + tsz + 8), sub, font=font(tsz - 6), fill=INK)

def env(d, x0, y0, x1, y1, lines, bold_idx=(1,)):
    d.rectangle([x0, y0, x1, y1], fill=INNER, outline=GRID, width=2)
    y = y0 + 10
    for i, l in enumerate(lines):
        d.text((x0 + 12, y), l, font=font(21, i in bold_idx), fill=INK); y += 29

def art(d, x0, y0, x1, y1, l1, l2=None):
    d.rectangle([x0, y0, x1, y1], fill=(255, 255, 255), outline=GRID, width=2)
    d.text((x0 + 10, y0 + 7), "«artifact»", font=font(17), fill=GRID)
    d.text((x0 + 10, y0 + 28), l1, font=font(21, True), fill=INK)
    if l2: d.text((x0 + 10, y0 + 55), l2, font=font(17), fill=INK)

def dline(d, p, q, col, w=4, dash=None, arrow=True, both=False):
    if dash is None:
        d.line([p, q], fill=col, width=w)
    else:
        L = math.dist(p, q); step = dash[0] + dash[1]; n = int(L / step) + 1
        for i in range(n):
            a = i * step / L; b = min(1, (i * step + dash[0]) / L)
            if a >= 1: break
            d.line([(p[0] + (q[0] - p[0]) * a, p[1] + (q[1] - p[1]) * a), (p[0] + (q[0] - p[0]) * b, p[1] + (q[1] - p[1]) * b)], fill=col, width=w)
    def head(p, q):
        ang = math.atan2(q[1] - p[1], q[0] - p[0]); s = 18
        d.polygon([q, (q[0] - s * math.cos(ang - 0.4), q[1] - s * math.sin(ang - 0.4)), (q[0] - s * math.cos(ang + 0.4), q[1] - s * math.sin(ang + 0.4))], fill=col)
    if arrow: head(p, q)
    if both: head(q, p)

def label(d, xy, t, col, sz=19):
    f = font(sz, True); bb = d.textbbox(xy, t, font=f)
    d.rectangle([bb[0] - 5, bb[1] - 3, bb[2] + 5, bb[3] + 3], fill=(255, 255, 255), outline=col)
    d.text(xy, t, font=f, fill=col)

def dashed_rect(d, x0, y0, x1, y1, col, w=3, dash=(14, 9)):
    for p, q in [((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)), ((x0, y1), (x0, y0))]:
        dline(d, p, q, col, w, dash, arrow=False)

def para(d, x, y, lines, sz=20, bold_first=True, col=INK, lh=28):
    for i, l in enumerate(lines):
        d.text((x, y + i * lh), l, font=font(sz, bold_first and i == 0), fill=col)

# ---------- Figura B: laboratorio implementado ----------
W, H = 2400, 1900
im = Image.new("RGB", (W, H), (248, 250, 252)); d = ImageDraw.Draw(im)
d.text((40, 25), "B  Laboratorio implementado en Azure · una VM, dos instancias de SQL Server", font=font(38, True), fill=INK)
d.text((40, 78), "Las PCs son puestos de trabajo. VM-NEXO-LAB01 (East US, Standard_D2as_v7) aloja la web y dos instancias reales: sucursales (TCP 1433) y CORP (TCP 1435).", font=font(23), fill=INK)
pcs = [("«device» PC integrante 1", "Navegador · usuario de Norte", 180),
       ("«device» PC integrante 2", "Navegador · usuario de Central", 440),
       ("«device» PC técnica autorizada", "Escritorio remoto → SSMS en la VM", 760)]
for t, s_, y in pcs:
    node(d, 40, y, 560, y + 170, t, None, tsz=24)
    env(d, 58, y + 50, 540, y + 150, ["«executionEnvironment»", s_], bold_idx=(1,))
para(d, 40, 990, ["Las PCs no alojan bases.", "El NSG solo admite 443 y 3389 desde", "IP públicas autorizadas. Los puertos", "1433 y 1435 no se exponen a Internet:", "SSMS se usa dentro de la VM."], sz=21)
para(d, 40, 1700, ["Una IP autorizada", "permite llegar al servicio;", "no sustituye contraseña,", "rol ni sucursal."], sz=20)

dashed_rect(d, 760, 140, 2360, 1560, (0, 120, 212))
d.text((785, 152), "Límite de Azure · rg-nexogest-lab · East US · VNet vnet-eastus-1 · IP privada 172.16.0.4 · NSG", font=font(22, True), fill=(0, 120, 212))
node(d, 800, 240, 2320, 1520, "«device» VM-NEXO-LAB01", "Standard_D2as_v7 (2 vCPU, 8 GiB) · Windows Server 2022 · apagado automático 23:00", tsz=26)
env(d, 825, 330, 2295, 450, ["«executionEnvironment»", "Web NexoGest · Java 17 + Spring Boot · HTTPS 443 · tarea programada (SYSTEM)",
    "Claves de servicio en C:/NexoGest/secretos.properties (solo SYSTEM y Administradores)"], bold_idx=(1,))
# Instancia de sucursales
env(d, 825, 500, 1520, 1490, ["«executionEnvironment»", "SQL Server 2022 Developer CU25", "MSSQLSERVER · TCP 1433 · SQL Agent", "Instancia de sucursales"], bold_idx=(1,))
ys = [650, 830, 1010, 1190]
for (n, s_), y in zip([("Nexo_Central", "SedeId 1 · svc_app_central"), ("Nexo_Norte", "SedeId 2 · svc_app_norte"), ("Nexo_Sur", "SedeId 3 · svc_app_sur"), ("Nexo_Este", "SedeId 4 · svc_app_este")], ys):
    art(d, 850, y, 1300, y + 90, n, s_)
para(d, 850, 1310, ["Servidor vinculado aquí:", "LS_NEXO_COR → CORP (1435), solo lectura", "Job: NexoGest_Distribucion (15 min)"], sz=19, lh=26, col=COL['D'])
# Instancia corporativa
env(d, 1600, 500, 2295, 1490, ["«executionEnvironment»", "SQL Server 2022 Developer CU25", "Instancia con nombre CORP · TCP 1435", "Instancia corporativa"], bold_idx=(1,))
art(d, 1625, 650, 2270, 780, "Nexo_Corporativa", "Catálogos · almacén · consolidado · 4 grupos de archivos")
env(d, 1625, 830, 2270, 980, ["«artifact» Jobs de SQL Agent", "NexoGest_Consolidacion (15 min)", "Mantenimiento semanal"], bold_idx=(1,))
para(d, 1627, 1010, ["Servidor vinculado aquí:", "LS_NEXO_SUC → sucursales (1433)", "Sinónimos suc.* por sede"], sz=19, lh=26, col=COL['C'])

dline(d, (560, 280), (825, 370), COL['A']); dline(d, (560, 540), (825, 420), COL['A'])
label(d, (585, 300), "A · HTTPS 443", COL['A'])
dline(d, (1100, 450), (1100, 500), COL['A']); dline(d, (1900, 450), (1900, 500), COL['A'])
label(d, (1130, 462), "A · svc_app_<sede>", COL['A'], 16); label(d, (1930, 462), "A · svc_app_corp", COL['A'], 16)
dline(d, (560, 860), (825, 1440), COL['S'], dash=(16, 10))
label(d, (575, 890), "S · RDP 3389 → SSMS", COL['S'])
dline(d, (1625, 900), (1300, 700), COL['C']); dline(d, (1625, 920), (1300, 880), COL['C'])
label(d, (1340, 760), "C · LS_NEXO_SUC", COL['C'], 18)
dline(d, (1300, 1060), (1625, 740), COL['D'], dash=(10, 8))
label(d, (1340, 960), "D / Q · LS_NEXO_COR", COL['D'], 18)

lx, ly = 790, 1590
d.rectangle([lx - 10, ly - 10, 2360, 1880], fill=(255, 255, 255), outline=GRID)
d.text((lx, ly), "Leyenda (los enlaces C, D y Q unen dos instancias distintas dentro de la VM, por TCP cifrado; no pasan por las laptops)", font=font(20, True), fill=INK)
items = [('A', None, "A · Acceso de la aplicación: PC → web (HTTPS); web → base con cuenta de servicio y EXECUTE AS USER del empleado"),
         ('S', (16, 10), "S · Administración: escritorio remoto solo desde IP autorizadas y SSMS dentro de la VM, con login individual"),
         ('Q', (10, 8), "Q · Consulta técnica por servidor vinculado (en SSMS, no en la app)"),
         ('D', (10, 8), "D · Distribución: el Job de sucursales trae catálogo y despachos de CORP (LS_NEXO_COR)"),
         ('C', None, "C · Consolidación: el Job de CORP lee pendientes, aplica una sola vez y confirma (LS_NEXO_SUC)")]
for i, (k, dash, t) in enumerate(items):
    y = ly + 40 + i * 44
    dline(d, (lx, y + 12), (lx + 90, y + 12), COL[k], dash=dash, arrow=False)
    d.text((lx + 110, y), t, font=font(20), fill=INK)
im.save(os.path.join(SALIDA, "uml_B_laboratorio.png"))

# ---------- Figura A: empresa ----------
W, H = 2400, 1480
im = Image.new("RGB", (W, H), (246, 249, 247)); d = ImageDraw.Draw(im)
d.text((40, 25), "A  Empresa real · despliegue propuesto", font=font(38, True), fill=INK)
d.text((40, 78), "Cuatro servidores de sucursal y un servidor corporativo propios. Cada sucursal se une a corporativo por VPN de sitio a sitio; no hay enlaces entre sucursales.", font=font(23), fill=INK)
sedes = [("Central", "SRV-CEN", "Nexo_Central"), ("Norte", "SRV-NOR", "Nexo_Norte"), ("Sur", "SRV-SUR", "Nexo_Sur"), ("Este", "SRV-EST", "Nexo_Este")]
for i, (s, srv, db) in enumerate(sedes):
    y = 160 + i * 300
    dashed_rect(d, 30, y - 20, 1180, y + 255, GRID, w=2, dash=(8, 6))
    d.text((45, y - 14), f"Sucursal {s} · LAN de la sede", font=font(20, True), fill=GRID)
    node(d, 50, y + 30, 400, y + 225, "«device» 4 puestos", "2 caja · inventario · admin", tsz=22)
    node(d, 470, y + 30, 950, y + 225, f"«device» {srv}", "Windows Server 2022", tsz=20)
    env(d, 488, y + 95, 932, y + 215, ["«executionEnvironment»", "SQL Server 2022 Std · instancia NEXO", f"«artifact» {db}"], bold_idx=(1, 2))
    node(d, 1000, y + 70, 1160, y + 190, "«device»", "Gateway VPN", tsz=20)
    dline(d, (400, y + 130), (470, y + 130), COL['A'])
    dline(d, (950, y + 130), (1000, y + 130), INK, arrow=False)
    dline(d, (1160, y + 130), (1560, 560 + i * 50), COL['V'], w=3, arrow=False)
dashed_rect(d, 1540, 330, 2370, 1150, GRID, w=2, dash=(8, 6))
d.text((1555, 336), "Sede corporativa · LAN", font=font(20, True), fill=GRID)
node(d, 1560, 470, 1760, 760, "«device»", "Gateway VPN", tsz=20)
node(d, 1820, 400, 2340, 780, "«device» SRV-COR", "Windows Server 2022", tsz=24)
env(d, 1840, 480, 2320, 760, ["«executionEnvironment»", "SQL Server 2022 Std · NEXO", "«artifact» Nexo_Corporativa", "Catálogos · almacén · consolidación"], bold_idx=(1, 2))
dline(d, (1760, 595), (1820, 595), INK, arrow=False)
node(d, 1820, 870, 2340, 1110, "«device» 7 puestos", "Almacén (2) · oficinas (4) · DBA (1)", tsz=24)
dline(d, (2080, 870), (2080, 780), COL['A'])
d.text((1250, 1200), "Leyenda", font=font(22, True), fill=INK)
dline(d, (1250, 1252), (1340, 1252), COL['V'], w=3, arrow=False); d.text((1360, 1240), "Túnel VPN de sitio a sitio · TDS 1433 con TLS dentro del túnel", font=font(20), fill=INK)
dline(d, (1250, 1292), (1340, 1292), COL['A']); d.text((1360, 1280), "Acceso de usuarios a la aplicación dentro de la LAN", font=font(20), fill=INK)
para(d, 1250, 1320, ["Por los túneles viajan: Q consulta de saldos, D distribución de catálogos y",
                     "C consolidación (Job corporativo con LS_CENTRAL, LS_NORTE, LS_SUR, LS_ESTE).",
                     "El almacén no tiene sexto servidor: sus datos viven en Nexo_Corporativa."], sz=20, bold_first=False)
im.save(os.path.join(SALIDA, "uml_A_empresa.png"))
print("ok")
