# -*- coding: utf-8 -*-
"""
NexoGest · Presentación del equipo (PowerPoint)
Genera documentacion/NexoGest_Presentacion.pptx con diagramas nativos (editables).
Uso:  py -3 documentacion/presentacion/generar_presentacion.py
Requiere: py -3 -m pip install python-pptx
"""
from pathlib import Path
from pptx import Presentation
from pptx.util import Inches, Pt, Emu
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_SHAPE, MSO_CONNECTOR
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from pptx.oxml.ns import qn
from lxml import etree

RAIZ = Path(__file__).resolve().parents[2]
SALIDA = RAIZ / "documentacion" / "NexoGest_Presentacion.pptx"
EVID = RAIZ / "documentacion" / "evidencias"

# ---------------------------------------------------------------- paleta
NAVY = "0E3B43"     # petróleo profundo (dominante en portadas)
TEAL = "13A89E"     # aqua limpio (acento principal)
AQUA = "E6F4F2"     # fondo de tarjetas
AQUA2 = "C9E9E5"
CITRUS = "F2B134"   # acento cálido (lo importante)
CITRUS_L = "FDF1D6"
CORAL = "D9534F"    # lo que NO se permite
CORAL_L = "FBE3E2"
INK = "1F2D30"
MUTED = "5B6B6E"
WHITE = "FFFFFF"
LINE = "9FB8B5"

HEAD = "Cambria"
BODY = "Calibri"

prs = Presentation()
prs.slide_width = Inches(13.333)
prs.slide_height = Inches(7.5)
BLANK = prs.slide_layouts[6]
SW = 13.333


def rgb(h):
    return RGBColor.from_string(h)


# ---------------------------------------------------------------- utilidades
def text(slide, x, y, w, h, content, size=16, color=INK, bold=False, font=BODY,
         align=PP_ALIGN.LEFT, anchor=MSO_ANCHOR.TOP, italic=False, spacing=None, name=None):
    """content: str | list[str | list[(texto, {opciones})]] — cada elemento es un párrafo."""
    tb = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    if name:
        tb.name = name
    tf = tb.text_frame
    tf.word_wrap = True
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    tf.vertical_anchor = anchor
    paras = content if isinstance(content, list) else [content]
    for i, p in enumerate(paras):
        para = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        para.alignment = align
        if spacing:
            para.space_after = Pt(spacing)
        runs = p if isinstance(p, list) else [(p, {})]
        for t, o in runs:
            r = para.add_run()
            r.text = t
            f = r.font
            f.name = o.get("font", font)
            f.size = Pt(o.get("size", size))
            f.bold = o.get("bold", bold)
            f.italic = o.get("italic", italic)
            f.color.rgb = rgb(o.get("color", color))
    return tb


def bullets(slide, x, y, w, h, items, size=16, color=INK, gap=8):
    tb = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = tb.text_frame
    tf.word_wrap = True
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    for i, it in enumerate(items):
        para = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        para.space_after = Pt(gap)
        pPr = para._p.get_or_add_pPr()
        pPr.set("marL", str(Emu(Inches(0.28))))
        pPr.set("indent", str(-Emu(Inches(0.28))))
        bu = etree.SubElement(pPr, qn("a:buFont"))
        bu.set("typeface", "Arial")
        ch = etree.SubElement(pPr, qn("a:buChar"))
        ch.set("char", "•")
        runs = it if isinstance(it, list) else [(it, {})]
        for t, o in runs:
            r = para.add_run()
            r.text = t
            r.font.name = BODY
            r.font.size = Pt(o.get("size", size))
            r.font.bold = o.get("bold", False)
            r.font.color.rgb = rgb(o.get("color", color))
    return tb


def box(slide, x, y, w, h, fill=AQUA, line=None, shape=MSO_SHAPE.ROUNDED_RECTANGLE,
        radius=0.08, lw=1.0, dash=False, shadow=False, name=None):
    s = slide.shapes.add_shape(shape, Inches(x), Inches(y), Inches(w), Inches(h))
    if name:
        s.name = name
    if fill is None:
        s.fill.background()
    else:
        s.fill.solid()
        s.fill.fore_color.rgb = rgb(fill)
    if line is None:
        s.line.fill.background()
    else:
        s.line.color.rgb = rgb(line)
        s.line.width = Pt(lw)
        if dash:
            s.line.dash_style = 4  # dash
    if shape == MSO_SHAPE.ROUNDED_RECTANGLE:
        s.adjustments[0] = radius
    if not shadow:
        sp = s._element.spPr
        etree.SubElement(sp, qn("a:effectLst"))
    s.text_frame.text = ""
    return s


def shape_text(s, content, size=14, color=INK, bold=False, font=BODY, align=PP_ALIGN.CENTER,
               anchor=MSO_ANCHOR.MIDDLE, margin=0.08):
    tf = s.text_frame
    tf.word_wrap = True
    tf.margin_left = tf.margin_right = Inches(margin)
    tf.margin_top = tf.margin_bottom = Inches(0.03)
    tf.vertical_anchor = anchor
    paras = content if isinstance(content, list) else [content]
    for i, p in enumerate(paras):
        para = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        para.alignment = align
        runs = p if isinstance(p, list) else [(p, {})]
        for t, o in runs:
            r = para.add_run()
            r.text = t
            r.font.name = o.get("font", font)
            r.font.size = Pt(o.get("size", size))
            r.font.bold = o.get("bold", bold)
            r.font.italic = o.get("italic", False)
            r.font.color.rgb = rgb(o.get("color", color))


def circle(slide, x, y, d, fill, label, size=20, color=WHITE, font=HEAD):
    s = box(slide, x, y, d, d, fill=fill, shape=MSO_SHAPE.OVAL)
    shape_text(s, label, size=size, color=color, bold=True, font=font, margin=0)
    return s


def line(slide, x1, y1, x2, y2, color=LINE, width=1.75, arrow=False, both=False, dash=False):
    c = slide.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Inches(x1), Inches(y1), Inches(x2), Inches(y2))
    c.line.color.rgb = rgb(color)
    c.line.width = Pt(width)
    ln = c.line._get_or_add_ln()
    if dash:
        d = etree.SubElement(ln, qn("a:prstDash"))
        d.set("val", "dash")
    if both:
        h = etree.SubElement(ln, qn("a:headEnd"))
        h.set("type", "triangle")
    if arrow or both:
        t = etree.SubElement(ln, qn("a:tailEnd"))
        t.set("type", "triangle")
    return c


def bg(slide, color):
    f = slide.background.fill
    f.solid()
    f.fore_color.rgb = rgb(color)


NUM = {"n": 0}


def new_slide(kicker=None, title=None, dark=False, notes=None):
    s = prs.slides.add_slide(BLANK)
    NUM["n"] += 1
    if dark:
        bg(s, NAVY)
    else:
        bg(s, WHITE)
    if kicker:
        text(s, 0.6, 0.38, 10, 0.3, kicker.upper(), size=12, color=TEAL, bold=True)
    if title:
        text(s, 0.6, 0.66, 12.1, 0.75, title, size=34, color=WHITE if dark else NAVY, bold=True, font=HEAD,
             name="Título")
    if not dark:
        text(s, 0.6, 7.03, 8, 0.25, "NexoGest · Distribuidora Nexo Comercial · UAM", size=10, color=MUTED)
        text(s, 11.7, 7.03, 1.03, 0.25, str(NUM["n"]), size=10, color=MUTED, align=PP_ALIGN.RIGHT)
    if notes:
        s.notes_slide.notes_text_frame.text = notes
    return s


def card(slide, x, y, w, h, head, body, fill=AQUA, head_color=NAVY, body_size=15, icon=None, icon_fill=TEAL):
    box(slide, x, y, w, h, fill=fill)
    tx = x + 0.3
    if icon:
        circle(slide, x + 0.3, y + 0.3, 0.6, icon_fill, icon, size=16)
        tx = x + 1.1
    text(slide, tx, y + 0.3, w - (tx - x) - 0.3, 0.6, head, size=19, color=head_color, bold=True,
         anchor=MSO_ANCHOR.MIDDLE if icon else MSO_ANCHOR.TOP)
    text(slide, x + 0.3, y + (1.05 if icon else 0.8), w - 0.6, h - (1.2 if icon else 0.95), body,
         size=body_size, color=INK, spacing=6)


def section(num, title, sub, notes):
    s = new_slide(dark=True, notes=notes)
    circle(s, 0.9, 2.55, 1.5, TEAL, str(num), size=48)
    text(s, 2.8, 2.45, 9.5, 1.0, title, size=44, color=WHITE, bold=True, font=HEAD)
    text(s, 2.8, 3.55, 9.5, 1.2, sub, size=20, color=AQUA2)
    return s


# ===================================================================== 1. Portada
s = new_slide(dark=True, notes=(
    "Buenos días. Somos el equipo de NexoGest. Vamos a presentar la base de datos distribuida que diseñamos "
    "para Distribuidora Nexo Comercial: primero el negocio y sus reglas, luego cómo repartimos los datos "
    "entre las sedes y, al final, cómo lo montamos en Azure."))
for (cx, cy, d, col) in [(9.3, 0.7, 3.4, TEAL), (10.9, 3.6, 2.2, CITRUS), (8.6, 4.4, 1.4, AQUA2)]:
    box(s, cx, cy, d, d, fill=col, shape=MSO_SHAPE.OVAL)
text(s, 9.3, 1.85, 3.4, 1.2, [[("4", {"size": 54, "bold": True, "font": HEAD, "color": WHITE})],
                              [("sucursales", {"size": 18, "color": WHITE})]], align=PP_ALIGN.CENTER)
text(s, 10.9, 4.25, 2.2, 1.0, [[("1", {"size": 40, "bold": True, "font": HEAD, "color": NAVY})],
                               [("almacén", {"size": 15, "color": NAVY})]], align=PP_ALIGN.CENTER)
text(s, 8.6, 4.75, 1.4, 0.8, [[("1", {"size": 26, "bold": True, "font": HEAD, "color": NAVY})],
                              [("corporativo", {"size": 11, "color": NAVY})]], align=PP_ALIGN.CENTER)
text(s, 0.8, 0.9, 8, 0.4, "ADMINISTRACIÓN Y GESTIÓN DE BASES DE DATOS", size=14, color=AQUA2, bold=True)
text(s, 0.8, 1.5, 8, 1.3, "NexoGest", size=66, color=WHITE, bold=True, font=HEAD)
text(s, 0.8, 2.75, 7.6, 1.1, "Base de datos distribuida para Distribuidora Nexo Comercial", size=24, color=AQUA2)
text(s, 0.8, 4.25, 7.5, 1.9, [
    "Erick Antonio Arana Espinoza",
    "Josué Isaí Reyes Castillo",
    "Brandon Javier Rocha Varela",
    "Julian Alonso Torrez Valdivia",
    "Kenneth Manuel Zamora Herrera"], size=15, color=WHITE, spacing=2)
text(s, 0.8, 6.45, 9, 0.6, "Docente: M.Sc. Armando J. López L.  ·  Universidad Americana (UAM)  ·  Diciembre 2026",
     size=13, color=AQUA2)

# ===================================================================== 2. Agenda
s = new_slide("Agenda", "Lo que vamos a contar", notes=(
    "La presentación tiene tres partes. La más importante es la primera: si se entiende el negocio, "
    "todo lo técnico tiene sentido."))
items = [("1", "El negocio", "Qué vende la empresa, cómo se mueve la mercancía y qué reglas sigue", TEAL),
         ("2", "La arquitectura", "Cinco bases de datos, cómo viaja la información y los diagramas", TEAL),
         ("3", "El laboratorio en Azure", "Cómo lo montamos en la nube y cómo se entra de forma segura", CITRUS)]
for i, (n, h, d, col) in enumerate(items):
    x = 0.6 + i * 4.1
    box(s, x, 1.9, 3.85, 4.4, fill=AQUA if col == TEAL else CITRUS_L)
    circle(s, x + 0.3, 2.2, 1.0, col, n, size=30, color=WHITE if col == TEAL else NAVY)
    text(s, x + 0.3, 3.45, 3.3, 0.9, h, size=22, color=NAVY, bold=True, font=HEAD)
    text(s, x + 0.3, 4.45, 3.3, 1.7, d, size=15, color=INK)

# ===================================================================== 3. Parte 1
section(1, "El negocio", "Antes de hablar de bases de datos: qué hace la empresa y qué reglas no se pueden romper",
        "Empezamos por el negocio. Todo el diseño técnico sale de aquí.")

# ===================================================================== 4. La empresa
s = new_slide("Inciso 1 · El negocio", "Distribuidora Nexo Comercial", notes=(
    "La empresa compra productos de limpieza y de uso diario y los revende. Le vende a familias que llevan "
    "pocas unidades y a comercios que compran al por mayor. Tiene cuatro tiendas, un almacén central que "
    "recibe a los proveedores y una dirección corporativa que fija precios y mira los reportes. "
    "Ojo: NexoGest es el nombre de nuestra solución, no de la empresa."))
text(s, 0.6, 1.65, 5.2, 2.2, [
    [("Compra ", {}), ("productos de limpieza y de uso diario", {"bold": True}), (" y los revende.", {})],
    [("Vende al ", {}), ("detalle", {"bold": True}), (" (familias, pocas unidades) y al ", {}),
     ("por mayor", {"bold": True}), (" (comercios).", {})],
    [("NexoGest", {"bold": True, "color": TEAL}), (" es nuestra solución para coordinar sus datos.", {})]],
     size=18, spacing=12)
box(s, 0.6, 4.35, 5.2, 1.55, fill=CITRUS_L)
text(s, 0.9, 4.55, 4.6, 1.2, [
    [("Dato clave", {"bold": True, "color": NAVY, "size": 18})],
    [("La Sucursal Central es una tienda: ", {}), ("no es el almacén", {"bold": True}),
     (" y no comparte su inventario.", {})]], size=16, spacing=6)
# mapa de sedes
sedes = [("Central", "Tienda"), ("Norte", "Tienda"), ("Sur", "Tienda"), ("Este", "Tienda")]
for i, (n, t) in enumerate(sedes):
    x = 6.4 + (i % 2) * 3.25
    y = 1.65 + (i // 2) * 1.45
    b = box(s, x, y, 3.0, 1.2, fill=AQUA)
    circle(s, x + 0.2, y + 0.25, 0.7, TEAL, n[0], size=20)
    text(s, x + 1.1, y + 0.2, 1.8, 0.8, [[(f"Sucursal {n}", {"bold": True, "size": 17, "color": NAVY})],
                                        [("vende y cobra", {"size": 13, "color": MUTED})]])
for i, (n, d, col) in enumerate([("Almacén Central", "recibe y despacha", CITRUS),
                                 ("Dirección Corporativa", "precios y reportes", NAVY)]):
    x = 6.4 + i * 3.25
    box(s, x, 4.65, 3.0, 1.2, fill=CITRUS_L if col == CITRUS else AQUA2)
    circle(s, x + 0.2, 4.9, 0.7, col, "A" if i == 0 else "D", size=20, color=NAVY if col == CITRUS else WHITE)
    text(s, x + 1.1, 4.85, 1.85, 0.8, [[(n, {"bold": True, "size": 15, "color": NAVY})],
                                      [(d, {"size": 13, "color": MUTED})]])
text(s, 6.4, 6.1, 6.3, 0.5, "4 tiendas + 1 almacén + 1 oficina central = 6 lugares de trabajo",
     size=15, color=MUTED, italic=True)

# ===================================================================== 5. Del proveedor al mostrador
s = new_slide("Inciso 1 · Cómo se mueve la mercancía", "Del proveedor al mostrador", notes=(
    "Sigamos una caja de escobas. El proveedor la entrega en el almacén, donde la cuentan. Cuando Norte pide "
    "escobas, el almacén las despacha: en ese momento ya no están en el almacén, pero tampoco en Norte; están "
    "en camino. Solo cuando Norte las recibe y las cuenta pasan a su inventario, y entonces el cajero puede "
    "venderlas. Esa es la regla más importante: lo que va en camino no se puede vender."))
pasos = [("1", "Proveedor", "Entrega la mercancía en el almacén"),
         ("2", "Almacén", "Cuenta y registra lo que de verdad llegó"),
         ("3", "Despacho", "Sale hacia la tienda: queda en tránsito"),
         ("4", "Sucursal", "Recibe, cuenta y confirma"),
         ("5", "Venta", "El cajero ya puede venderla")]
for i, (n, h, d) in enumerate(pasos):
    x = 0.6 + i * 2.5
    col = CITRUS if n == "3" else TEAL
    circle(s, x + 0.65, 1.85, 1.0, col, n, size=28, color=NAVY if n == "3" else WHITE)
    if i < 4:
        line(s, x + 1.75, 2.35, x + 3.05, 2.35, color=LINE, width=2.25, arrow=True)
    text(s, x, 3.05, 2.3, 0.45, h, size=20, color=NAVY, bold=True, font=HEAD, align=PP_ALIGN.CENTER)
    text(s, x + 0.05, 3.55, 2.2, 1.0, d, size=15, color=INK, align=PP_ALIGN.CENTER)
box(s, 0.6, 5.0, 12.13, 1.6, fill=NAVY)
circle(s, 0.95, 5.35, 0.9, CITRUS, "!", size=30, color=NAVY)
text(s, 2.15, 5.2, 10.3, 1.2, [
    [("Regla de oro: ", {"bold": True, "color": CITRUS}), ("lo que va en camino no se puede vender.", {"color": WHITE})],
    [("Mientras viajan, las escobas no cuentan ni en el almacén ni en la tienda.", {"color": AQUA2, "size": 16})]],
     size=21, anchor=MSO_ANCHOR.MIDDLE, spacing=4)

# ===================================================================== 6. El problema
s = new_slide("Inciso 1 · El problema", "Dos preguntas que el negocio necesita responder", notes=(
    "Primer caso: una clienta está en Sur y pregunta si hay tres escobas en Norte. Sur necesita ver cuántas "
    "hay disponibles en Norte y a qué hora se actualizó ese dato. Pero mirar no es apartar: Sur no puede "
    "reservar ni cambiar el inventario de Norte. Segundo caso: al cierre, la dirección quiere saber cuánto "
    "vendieron las cuatro tiendas. Si una venta de Norte llega dos veces, se contaría doble. NexoGest evita eso."))
card(s, 0.6, 1.7, 5.9, 3.6, "“¿Hay 3 escobas en Norte?”", [
    [("Una clienta pregunta en la Sucursal Sur.", {})],
    [("Sur necesita ver ", {}), ("cuántas hay disponibles", {"bold": True}), (" en Norte y ", {}),
     ("a qué hora", {"bold": True}), (" se actualizó el dato.", {})],
    [("Mirar no es apartar: ", {"bold": True, "color": CORAL}), ("Sur no puede reservar ni cambiar lo de Norte.", {})]],
     icon="?", body_size=16)
card(s, 6.83, 1.7, 5.9, 3.6, "“¿Cuánto vendimos hoy?”", [
    [("La dirección quiere el total de las ", {}), ("cuatro tiendas juntas", {"bold": True}), (".", {})],
    [("Una venta de Norte que llega a la oficina central ", {}), ("sigue siendo una sola venta", {"bold": True}), (".", {})],
    [("Si llegara dos veces, ", {"bold": True, "color": CORAL}), ("los reportes mentirían.", {})]],
     icon="$", body_size=16)
box(s, 0.6, 5.6, 12.13, 1.05, fill=CITRUS_L)
text(s, 0.95, 5.6, 11.5, 1.05, [[("Objetivo de NexoGest: ", {"bold": True, "color": NAVY}),
                                 ("cada sede responde por lo que hizo, y la dirección junta todo sin contar nada dos veces.", {})]],
     size=18, anchor=MSO_ANCHOR.MIDDLE)

# ===================================================================== 7. Organización
s = new_slide("Inciso 2 · Escenario organizacional", "23 puestos de trabajo en 6 lugares", notes=(
    "Cada sucursal tiene cuatro puestos: dos cajeros, un encargado de inventario y un administrador; son 16 en "
    "total. El almacén tiene dos personas que cuentan lo recibido y registran los despachos. Corporativo tiene "
    "cinco: compras, administración comercial, contabilidad, dirección y el administrador de bases de datos. "
    "Estos 23 puestos son del escenario de la empresa, no somos los cinco estudiantes."))
stats = [("16", "en sucursales", "4 por tienda: 2 cajeros, 1 de inventario y 1 administrador", TEAL),
         ("2", "en el almacén", "Cuentan lo que llega del proveedor y registran los despachos", CITRUS),
         ("5", "en corporativo", "Compras, administración comercial, contabilidad, dirección y DBA", NAVY)]
for i, (n, l, d, col) in enumerate(stats):
    x = 0.6 + i * 4.1
    box(s, x, 1.75, 3.85, 4.1, fill=AQUA if col != CITRUS else CITRUS_L)
    text(s, x + 0.35, 1.95, 3.2, 1.4, n, size=80, color=col if col != CITRUS else "B7791F", bold=True, font=HEAD)
    text(s, x + 0.35, 3.45, 3.2, 0.5, l, size=22, color=NAVY, bold=True)
    text(s, x + 0.35, 4.05, 3.2, 1.6, d, size=16, color=INK)
text(s, 0.6, 6.1, 12.1, 0.6, [[("Las funciones se separan a propósito: ", {"bold": True, "color": NAVY}),
                              ("quien despacha no puede confirmar su propia entrega.", {})]], size=18)

# ===================================================================== 8. Reglas: ventas y crédito
s = new_slide("Inciso 2 · Reglas del negocio", "Reglas de ventas y crédito", notes=(
    "Corporativo decide los precios; la tienda guarda el precio que realmente cobró, para que un cambio de "
    "precio mañana no altere la factura de hoy. El cliente tiene el mismo código en toda la empresa. "
    "Si alguien compra a crédito mil córdobas y abona trescientos, la venta sigue valiendo mil y el saldo queda "
    "en setecientos; nadie puede abonar más de lo que debe. Y lo más técnico: la venta, el descuento del "
    "inventario y el aviso para corporativo se guardan juntos, todo o nada."))
reglas = [("P", "Precios", "Los fija corporativo. La factura guarda el precio que de verdad se cobró."),
          ("C", "Clientes", "Un mismo código en toda la empresa, compre en la tienda que compre."),
          ("T", "Todo o nada", "Venta + descuento de inventario + aviso a corporativo se guardan juntos."),
          ("≤", "Abonos", "Nunca se puede abonar más de lo que se debe.")]
for i, (ic, h, d) in enumerate(reglas):
    x = 0.6 + (i % 2) * 3.45
    y = 1.7 + (i // 2) * 2.5
    box(s, x, y, 3.2, 2.25, fill=AQUA)
    circle(s, x + 0.25, y + 0.25, 0.6, TEAL, ic, size=18)
    text(s, x + 1.0, y + 0.25, 2.0, 0.6, h, size=19, color=NAVY, bold=True, anchor=MSO_ANCHOR.MIDDLE)
    text(s, x + 0.25, y + 1.0, 2.75, 1.2, d, size=15)
# ejemplo de crédito
box(s, 7.65, 1.7, 5.08, 4.75, fill=NAVY)
text(s, 8.0, 1.95, 4.4, 0.5, "Ejemplo de crédito", size=20, color=CITRUS, bold=True, font=HEAD)
filas = [("Venta a crédito", "C$ 1,000", WHITE), ("Abono del cliente", "− C$ 300", AQUA2), ("Saldo pendiente", "C$ 700", CITRUS)]
for i, (k, v, col) in enumerate(filas):
    y = 2.75 + i * 0.95
    text(s, 8.0, y, 2.5, 0.6, k, size=17, color=AQUA2, anchor=MSO_ANCHOR.MIDDLE)
    text(s, 10.3, y, 2.1, 0.6, v, size=26 if i == 2 else 22, color=col, bold=True, align=PP_ALIGN.RIGHT,
         anchor=MSO_ANCHOR.MIDDLE, font=HEAD)
    if i == 1:
        line(s, 8.0, y + 0.8, 12.4, y + 0.8, color=AQUA2, width=1.25)
text(s, 8.0, 5.5, 4.4, 0.8, "La venta sigue valiendo C$ 1,000: el abono baja la deuda, no cambia la factura.",
     size=14, color=AQUA2)

# ===================================================================== 9. Reglas: inventario y devoluciones
s = new_slide("Inciso 2 · Reglas del negocio", "Reglas de inventario y devoluciones", notes=(
    "Del lado del inventario: Sur puede mirar el saldo de Norte, pero no reservar ni mover su mercancía. "
    "No hay traslados directos entre sucursales: todo sale del almacén. En las devoluciones, no se puede "
    "devolver más de lo que se vendió menos lo que ya se devolvió. Y aunque el administrador autorice la "
    "devolución, el producto no vuelve al inventario hasta que alguien lo inspecciona y dice que está bueno."))
col_si = [("Sur puede ver el saldo de Norte, con la hora de actualización.", None),
          ("Las tiendas se abastecen solo desde el almacén central.", None),
          ("Una devolución siempre apunta a la venta original.", None),
          ("El producto devuelto vuelve a la venta solo después de inspeccionarlo.", None)]
col_no = ["Reservar o mover la mercancía de otra sucursal.",
          "Hacer traslados directos de una tienda a otra.",
          "Devolver más unidades de las vendidas (menos las ya devueltas).",
          "Reponer inventario solo porque se autorizó la devolución."]
for j, (head, lst, col, light, ic) in enumerate([("Sí se permite", [c for c, _ in col_si], TEAL, AQUA, "✓"),
                                                  ("No se permite", col_no, CORAL, CORAL_L, "✕")]):
    x = 0.6 + j * 6.23
    box(s, x, 1.7, 5.9, 4.95, fill=light)
    circle(s, x + 0.3, 1.95, 0.65, col, ic, size=20, font=BODY)
    text(s, x + 1.15, 1.95, 4.4, 0.65, head, size=22, color=NAVY, bold=True, anchor=MSO_ANCHOR.MIDDLE)
    for k, t in enumerate(lst):
        y = 2.95 + k * 0.92
        box(s, x + 0.3, y, 5.3, 0.78, fill=WHITE)
        text(s, x + 0.5, y, 4.95, 0.78, t, size=15, anchor=MSO_ANCHOR.MIDDLE)

# ===================================================================== 10. Responsabilidades
s = new_slide("Inciso 2.1 · Responsabilidades y permisos", "Cada quien hace lo suyo, y nada más", notes=(
    "Esta tabla resume quién puede hacer qué. La idea es separar funciones: el vendedor registra la venta, el "
    "cajero cobra, el de inventario recibe, el almacén despacha. Nadie puede hacer el trabajo completo solo. "
    "Cada movimiento queda con usuario, hora, sede y operación, así siempre sabemos quién hizo qué."))
filas = [("Vendedor", "Registra pedidos y ventas", "Cambiar precios"),
         ("Cajero", "Registra cobros y abonos", "Aprobar devoluciones"),
         ("Inventario de sucursal", "Recibe y cuenta la mercancía", "Confirmar salidas del almacén"),
         ("Administrador de sucursal", "Autoriza devoluciones y ajustes", "Tocar datos de otra sede"),
         ("Almacén", "Registra entradas y despachos", "Confirmar la recepción en la tienda"),
         ("Administración comercial", "Mantiene precios, productos y clientes", "Modificar facturas pasadas"),
         ("Dirección", "Consulta reportes consolidados", "Modificar datos de origen"),
         ("DBA", "Cuentas, respaldos y sincronización", "Usar su cuenta para vender o cobrar"),
         ("Auditor", "Consulta la bitácora de auditoría", "Modificar operaciones o permisos")]
rows = len(filas) + 1
tbl = s.shapes.add_table(rows, 3, Inches(0.6), Inches(1.6), Inches(12.13), Inches(0.5 * rows)).table
tbl.columns[0].width = Inches(3.4)
tbl.columns[1].width = Inches(4.5)
tbl.columns[2].width = Inches(4.23)
hdr = ("Perfil", "Puede", "No puede")
for r in range(rows):
    tbl.rows[r].height = Inches(0.5)
    for c in range(3):
        cell = tbl.cell(r, c)
        cell.margin_left = cell.margin_right = Inches(0.15)
        cell.margin_top = cell.margin_bottom = Inches(0.04)
        cell.vertical_anchor = MSO_ANCHOR.MIDDLE
        val = hdr[c] if r == 0 else filas[r - 1][c]
        cell.fill.solid()
        if r == 0:
            cell.fill.fore_color.rgb = rgb(NAVY)
        else:
            cell.fill.fore_color.rgb = rgb(AQUA if r % 2 else WHITE)
        tf = cell.text_frame
        tf.text = ""
        run = tf.paragraphs[0].add_run()
        run.text = val
        run.font.name = BODY
        run.font.size = Pt(15)
        run.font.bold = (r == 0) or (c == 0)
        run.font.color.rgb = rgb(WHITE if r == 0 else (NAVY if c == 0 else (CORAL if c == 2 else INK)))

# ===================================================================== 11. Diez escobas
s = new_slide("Inciso 1 · Ejemplo completo", "Diez escobas y una sola venta", notes=(
    "Este ejemplo junta todas las reglas. El almacén despacha diez escobas a Norte: están en tránsito. "
    "Norte las recibe: tiene diez disponibles. Vende una: quedan nueve. Cuando esa venta llega a corporativo "
    "se cuenta una vez, aunque el aviso llegue dos veces por un corte de conexión."))
etapas = [("10", "en tránsito", "El almacén despacha 10 escobas a Norte", CITRUS),
          ("10", "disponibles", "Norte las recibe y confirma", TEAL),
          ("9", "quedan", "Un cajero de Norte vende una escoba", TEAL),
          ("1", "venta en corporativo", "Se cuenta una sola vez, aunque el aviso llegue dos veces", NAVY)]
for i, (n, l, d, col) in enumerate(etapas):
    x = 0.6 + i * 3.1
    box(s, x, 1.8, 2.8, 3.9, fill=CITRUS_L if col == CITRUS else (AQUA2 if col == NAVY else AQUA))
    text(s, x + 0.3, 2.0, 2.2, 1.4, n, size=72, color="B7791F" if col == CITRUS else col, bold=True, font=HEAD)
    text(s, x + 0.3, 3.4, 2.3, 0.5, l, size=18, color=NAVY, bold=True)
    text(s, x + 0.3, 4.0, 2.25, 1.5, d, size=15)
    if i < 3:
        line(s, x + 2.82, 3.75, x + 3.08, 3.75, color=MUTED, width=2.0, arrow=True)
text(s, 0.6, 6.0, 12.1, 0.7, [[("El almacén no vuelve a descontar: ", {"bold": True, "color": NAVY}),
                              ("cada lugar resta solo lo que le toca.", {})]], size=18)

# ===================================================================== 12. Parte 2
section(2, "La arquitectura", "Cómo repartimos los datos entre las sedes y cómo viaja la información",
        "Ahora que conocemos el negocio, veamos cómo lo convertimos en bases de datos.")

# ===================================================================== 13. Cinco bases
s = new_slide("Inciso 3 · Arquitectura distribuida", "Cinco bases de datos, una por lugar", notes=(
    "Pensémoslo como cuadernos. Cada tienda tiene su propio cuaderno donde anota sus ventas: Nexo_Central, "
    "Nexo_Norte, Nexo_Sur y Nexo_Este. La oficina central tiene el cuaderno maestro, Nexo_Corporativa, con "
    "precios, clientes, el inventario del almacén y el resumen de todas las tiendas. Las tiendas no se "
    "hablan entre sí: todas se comunican solo con corporativo. Así, si se cae el servidor de una tienda, "
    "las demás siguen vendiendo."))
for i, n in enumerate(["Central", "Norte", "Sur", "Este"]):
    y = 1.65 + i * 1.3
    c = box(s, 0.6, y, 2.9, 1.05, fill=TEAL, shape=MSO_SHAPE.CAN)
    shape_text(c, [[(f"Nexo_{n}", {"bold": True, "size": 17, "color": WHITE})],
                   [(f"Sucursal {n}", {"size": 12, "color": WHITE})]], margin=0.05)
    line(s, 3.55, y + 0.55, 6.15, 3.95, color=LINE, width=2.0, both=True)
cp = box(s, 6.2, 2.75, 3.0, 2.4, fill=NAVY, shape=MSO_SHAPE.CAN)
shape_text(cp, [[("Nexo_", {"bold": True, "size": 19, "color": WHITE})],
                [("Corporativa", {"bold": True, "size": 19, "color": WHITE})],
                [("precios · clientes · almacén · resumen", {"size": 12, "color": AQUA2})]])
text(s, 6.2, 5.4, 3.1, 0.8, "Las sucursales no se conectan entre sí: se enteran de las otras a través de corporativo.",
     size=14, color=MUTED, italic=True)
box(s, 9.6, 1.65, 3.13, 2.55, fill=CITRUS_L)
text(s, 9.85, 1.85, 2.65, 2.2, [[("Como cuadernos", {"bold": True, "color": NAVY, "size": 18})],
                                [("Cada tienda anota sus ventas en su cuaderno. La oficina central guarda el cuaderno maestro.", {})]],
     size=15, spacing=6)
box(s, 9.6, 4.4, 3.13, 2.25, fill=AQUA)
text(s, 9.85, 4.6, 2.65, 1.9, [[("¿Y el almacén?", {"bold": True, "color": NAVY, "size": 18})],
                               [("No tiene base propia: sus datos viven en Nexo_Corporativa.", {})]],
     size=15, spacing=6)

# ===================================================================== 14. Flujos
s = new_slide("Inciso 3.1 · Cómo viaja la información", "Tres caminos para la información", notes=(
    "La información viaja por tres caminos. D, distribución: de corporativo hacia las tiendas bajan el "
    "catálogo, los precios, los clientes, los usuarios y los despachos. C, consolidación: de las tiendas "
    "hacia corporativo suben las ventas, abonos, devoluciones y recepciones. Ambos corren solos cada 15 "
    "minutos con trabajos programados de SQL Server Agent. Q, consulta: el administrador puede mirar la "
    "otra instancia. El puente que permite que un SQL Server le pregunte a otro se llama servidor vinculado."))
flujos = [("D", "Distribución", "Corporativo → sucursales", "Baja el catálogo, los precios, los clientes, los usuarios y los despachos.", TEAL),
          ("C", "Consolidación", "Sucursales → corporativo", "Suben las ventas, los abonos, las devoluciones y las recepciones.", NAVY),
          ("Q", "Consulta", "Para el administrador (DBA)", "Mira datos de la otra instancia sin copiarlos.", CITRUS)]
for i, (l, h, dir_, d, col) in enumerate(flujos):
    x = 0.6 + i * 4.1
    box(s, x, 1.7, 3.85, 3.55, fill=CITRUS_L if col == CITRUS else AQUA)
    circle(s, x + 0.3, 1.95, 0.9, col, l, size=28, color=NAVY if col == CITRUS else WHITE)
    text(s, x + 1.4, 1.98, 2.3, 0.45, h, size=21, color=NAVY, bold=True)
    text(s, x + 1.4, 2.45, 2.4, 0.4, dir_, size=14, color=MUTED, bold=True)
    text(s, x + 0.3, 3.15, 3.25, 1.9, d, size=16)
box(s, 0.6, 5.5, 12.13, 1.15, fill=NAVY)
text(s, 0.95, 5.5, 11.5, 1.15, [
    [("D y C corren solas cada 15 minutos ", {"bold": True, "color": CITRUS}),
     ("(trabajos de SQL Server Agent) usando ", {"color": WHITE}),
     ("servidores vinculados", {"bold": True, "color": WHITE}),
     (": el “puente” que deja a un SQL Server consultar a otro.", {"color": WHITE})]],
     size=17, anchor=MSO_ANCHOR.MIDDLE)


# ===================================================================== diagramas de tablas
def chip(slide, x, y, w, h, nombre, desc, fill=WHITE, border=TEAL, name_size=13, desc_size=10.5):
    b = box(slide, x, y, w, h, fill=fill, line=border, lw=1.25, radius=0.15)
    shape_text(b, [[(nombre, {"bold": True, "size": name_size, "color": NAVY})],
                   [(desc, {"size": desc_size, "color": MUTED})]], align=PP_ALIGN.LEFT, margin=0.12)
    return (x, y, w, h)


def panel(slide, x, y, w, h, titulo, sub=None, fill=AQUA):
    box(slide, x, y, w, h, fill=fill, radius=0.04)
    text(slide, x + 0.2, y + 0.12, w - 0.4, 0.35, titulo, size=15, color=NAVY, bold=True)
    if sub:
        text(slide, x + 0.2, y + 0.43, w - 0.4, 0.3, sub, size=11, color=MUTED)


def mid(c, lado):
    x, y, w, h = c
    return {"r": (x + w, y + h / 2), "l": (x, y + h / 2), "t": (x + w / 2, y), "b": (x + w / 2, y + h)}[lado]


def rel(slide, a, la, b, lb):
    (x1, y1), (x2, y2) = mid(a, la), mid(b, lb)
    line(slide, x1, y1, x2, y2, color=TEAL, width=1.5)


# ===================================================================== 15. Diagrama sucursal
s = new_slide("Inciso 5 · Modelo de datos", "Diagrama de la base de una sucursal", notes=(
    "Así es por dentro la base de cada sucursal; las cuatro son iguales. A la izquierda, una copia del "
    "catálogo que llega desde corporativo: la tienda la lee pero no la cambia. En el centro, lo que la tienda "
    "hace: pedidos, ventas con sus renglones, cuentas por cobrar, abonos y devoluciones. A la derecha, el "
    "inventario de la tienda y la integración: cada venta deja un aviso en EventoPendiente, que es lo que "
    "corporativo recoge. Las líneas muestran las llaves foráneas."))
Y0 = 1.6
panel(s, 0.6, Y0, 3.0, 5.0, "Copia del catálogo", "Llega desde corporativo (D)")
cw, ch = 2.6, 0.78
pr = chip(s, 0.8, 2.45, cw, ch, "ProductoReplica", "productos que se venden")
pp = chip(s, 0.8, 3.45, cw, ch, "PrecioReplica", "precio vigente")
cl = chip(s, 0.8, 4.45, cw, ch, "ClienteReplica", "mismo código en toda la empresa")
ua = chip(s, 0.8, 5.45, cw, ch, "UsuarioAppReplica", "usuarios de la web")
rel(s, pp, "t", pr, "b")

panel(s, 3.85, Y0, 4.95, 5.0, "Ventas y crédito", "Lo que hace la tienda")
cw2 = 2.15
pe = chip(s, 4.05, 2.45, cw2, ch, "Pedido", "lo que pide el cliente")
lp = chip(s, 6.45, 2.45, cw2, ch, "LineaPedido", "renglones del pedido")
ve = chip(s, 4.05, 3.45, cw2, ch, "Venta", "factura · contado o crédito", fill=CITRUS_L, border=CITRUS)
lv = chip(s, 6.45, 3.45, cw2, ch, "LineaVenta", "precio que se cobró")
cc = chip(s, 4.05, 4.45, cw2, ch, "CuentaCobrar", "saldo de la venta a crédito")
de = chip(s, 6.45, 4.45, cw2, ch, "Devolucion", "apunta al renglón vendido")
ab = chip(s, 4.05, 5.45, cw2, ch, "Abono", "pago parcial")
rel(s, lp, "l", pe, "r")
rel(s, ve, "t", pe, "b")
rel(s, lv, "l", ve, "r")
rel(s, cc, "t", ve, "b")
rel(s, ab, "t", cc, "b")
rel(s, de, "t", lv, "b")

panel(s, 9.05, Y0, 3.68, 2.4, "Inventario de la tienda")
cw3 = 1.6
ex = chip(s, 9.2, 2.1, cw3, 0.72, "Existencia", "lo disponible", name_size=12.5, desc_size=10)
mo = chip(s, 10.98, 2.1, cw3, 0.72, "Movimiento", "cada entrada/salida", name_size=12.5, desc_size=10)
tl = chip(s, 9.2, 3.05, cw3, 0.72, "TrasladoLocal", "lo que llega", name_size=12.5, desc_size=10)
ll = chip(s, 10.98, 3.05, cw3, 0.72, "LineaTraslado…", "renglones", name_size=12.5, desc_size=10)
rel(s, ll, "l", tl, "r")

panel(s, 9.05, 4.2, 3.68, 2.4, "Integración y control")
ep = chip(s, 9.2, 4.7, 3.38, 0.72, "EventoPendiente", "avisos que suben a corporativo (C)", fill=CITRUS_L,
          border=CITRUS, name_size=12.5, desc_size=10)
ca = chip(s, 9.2, 5.65, cw3, 0.72, "CatalogoAplicado", "versión recibida", name_size=11.5, desc_size=10)
au = chip(s, 10.98, 5.65, cw3, 0.72, "aud.Operacion", "quién hizo qué", name_size=12.5, desc_size=10)
text(s, 0.6, 6.68, 12.1, 0.3, "Las líneas, existencias y movimientos usan ProductoReplica; pedidos y ventas usan ClienteReplica.",
     size=11, color=MUTED, italic=True)

# ===================================================================== 16. Diagrama corporativo
s = new_slide("Inciso 5 · Modelo de datos", "Diagrama de la base corporativa", notes=(
    "Esta es Nexo_Corporativa, el cuaderno maestro. A la izquierda el catálogo oficial: sedes, categorías, "
    "productos, precios, clientes y proveedores, más los usuarios de la web. Arriba al centro, el almacén: "
    "entradas de proveedor, traslados a las tiendas y su existencia. Abajo al centro, lo consolidado: las "
    "ventas, abonos y devoluciones que llegan de las cuatro sucursales y el saldo por sede. A la derecha, la "
    "integración: EventoAplicado guarda el número único de cada aviso; es la barrera que impide contar una "
    "venta dos veces."))
panel(s, 0.6, Y0, 4.0, 5.0, "Catálogo oficial y seguridad", "Lo administra corporativo")
w1 = 1.72
cat = chip(s, 0.78, 2.4, w1, 0.68, "Categoria", "familias", name_size=12.5, desc_size=10)
pro = chip(s, 0.78, 3.3, w1, 0.68, "Producto", "centro del modelo", fill=CITRUS_L, border=CITRUS, name_size=12.5, desc_size=10)
pre = chip(s, 0.78, 4.2, w1, 0.68, "Precio", "con vigencia", name_size=12.5, desc_size=10)
sed = chip(s, 2.7, 2.4, w1, 0.68, "Sede", "las 4 tiendas", fill=CITRUS_L, border=CITRUS, name_size=12.5, desc_size=10)
cli = chip(s, 2.7, 3.3, w1, 0.68, "Cliente", "código único", name_size=12.5, desc_size=10)
prv = chip(s, 2.7, 4.2, w1, 0.68, "Proveedor", "quién nos vende", name_size=12.5, desc_size=10)
uap = chip(s, 0.78, 5.35, w1, 0.68, "UsuarioApp", "usuarios de la web", name_size=12.5, desc_size=10)
usd = chip(s, 2.7, 5.35, w1, 0.68, "UsuarioSede", "qué sede ve cada quien", name_size=12.5, desc_size=10)
rel(s, pro, "t", cat, "b")
rel(s, pre, "t", pro, "b")

panel(s, 4.85, Y0, 4.0, 2.55, "Almacén central")
w2 = 1.75
en = chip(s, 5.0, 2.05, w2, 0.6, "EntradaProveedor", "lo que llegó", name_size=11.5, desc_size=10)
le = chip(s, 6.95, 2.05, w2, 0.6, "LineaEntrada", "renglones", name_size=11.5, desc_size=10)
tr = chip(s, 5.0, 2.78, w2, 0.6, "Traslado", "despacho a tienda", name_size=11.5, desc_size=10)
lt = chip(s, 6.95, 2.78, w2, 0.6, "LineaTraslado", "renglones", name_size=11.5, desc_size=10)
ea = chip(s, 5.0, 3.51, w2, 0.6, "ExistenciaAlmacen", "lo disponible", name_size=11.5, desc_size=10)
ma = chip(s, 6.95, 3.51, w2, 0.6, "MovimientoAlmacen", "entradas y salidas", name_size=11, desc_size=10)
rel(s, le, "l", en, "r")
rel(s, lt, "l", tr, "r")

panel(s, 4.85, 4.3, 4.0, 2.3, "Consolidado de las 4 sucursales")
vc = chip(s, 5.0, 4.75, w2, 0.55, "VentaConsolidada", "ventas recibidas", name_size=11, desc_size=10)
dc = chip(s, 6.95, 4.75, w2, 0.55, "DetalleConsolidado", "renglones", name_size=11, desc_size=10)
ac = chip(s, 5.0, 5.4, w2, 0.55, "AbonoConsolidado", "abonos", name_size=11, desc_size=10)
dv = chip(s, 6.95, 5.4, w2, 0.55, "DevolucionConsol…", "devoluciones", name_size=11, desc_size=10)
sp = chip(s, 5.0, 6.0, 3.7, 0.5, "SaldoPorSede", "existencias publicadas con su hora", name_size=11, desc_size=10)
rel(s, dc, "l", vc, "r")
rel(s, ac, "t", vc, "b")

panel(s, 9.1, Y0, 3.63, 5.0, "Integración y auditoría")
w3 = 3.25
items = [("EventoRecibido", "avisos que llegan de las tiendas", False),
         ("EventoAplicado", "número único: evita contar dos veces", True),
         ("BitacoraIntegracion", "cada corrida de D y C", False),
         ("LoteCatalogo", "versión del catálogo enviado", False),
         ("aud.Operacion", "quién hizo qué y cuándo", False)]
for i, (n, d, hl) in enumerate(items):
    chip(s, 9.28, 2.1 + i * 0.88, w3, 0.72, n, d, fill=CITRUS_L if hl else WHITE, border=CITRUS if hl else TEAL,
         name_size=12.5, desc_size=10)
text(s, 0.6, 6.68, 12.1, 0.3, "Producto y Sede son el centro: el almacén, lo consolidado y la seguridad los usan como llave foránea.",
     size=11, color=MUTED, italic=True)

# ===================================================================== 17. Sin duplicados
s = new_slide("Inciso 3.1 · Consolidación sin duplicados", "Cada venta lleva un número único", notes=(
    "¿Cómo evitamos contar una venta dos veces? Cuando Norte vende, guarda la venta y un aviso con un número "
    "único, todo en una sola transacción. Cada 15 minutos corporativo lee los avisos, aplica la venta y anota "
    "ese número en EventoAplicado. Después le confirma a Norte. Si se corta la conexión antes de confirmar, "
    "Norte vuelve a enviar el mismo aviso; corporativo ve que ese número ya está anotado y no lo suma otra vez. "
    "Es como el sello de 'pagado' en una factura."))
pasos = [("1", "Norte guarda", "La venta y su aviso, con un número único, en una sola transacción"),
         ("2", "Corporativo lee", "Cada 15 min recoge los avisos pendientes por el servidor vinculado"),
         ("3", "Aplica y anota", "Suma la venta y guarda el número en EventoAplicado"),
         ("4", "Confirma", "Le avisa a Norte que ya lo recibió")]
for i, (n, h, d) in enumerate(pasos):
    x = 0.6 + i * 3.1
    box(s, x, 1.7, 2.85, 2.75, fill=AQUA)
    circle(s, x + 0.3, 1.95, 0.75, TEAL, n, size=22)
    text(s, x + 1.2, 1.95, 1.6, 0.75, h, size=18, color=NAVY, bold=True, anchor=MSO_ANCHOR.MIDDLE)
    text(s, x + 0.3, 2.9, 2.3, 1.5, d, size=15)
    if i < 3:
        line(s, x + 2.87, 3.07, x + 3.08, 3.07, color=MUTED, width=2.0, arrow=True)
box(s, 0.6, 4.75, 7.4, 1.9, fill=NAVY)
text(s, 0.95, 4.9, 6.8, 1.65, [
    [("¿Y si se corta la conexión?", {"bold": True, "color": CITRUS, "size": 19})],
    [("Norte vuelve a enviar el mismo aviso. Corporativo ve que el número ya está anotado y ", {"color": WHITE}),
     ("no lo suma otra vez", {"bold": True, "color": WHITE}), (".", {"color": WHITE})]], size=16, spacing=6)
box(s, 8.3, 4.75, 4.43, 1.9, fill=CITRUS_L)
text(s, 8.6, 4.9, 3.9, 1.65, [
    [("Como un sello de “pagado”", {"bold": True, "color": NAVY, "size": 18})],
    [("Una factura sellada no se vuelve a cobrar. Sin depender de transacciones distribuidas (MSDTC).", {})]],
     size=14, spacing=6)

# ===================================================================== 18. Parte 3
section(3, "El laboratorio en Azure", "Cómo lo montamos en la nube para practicar, sin tecnicismos",
        "Pasamos a la parte práctica: dónde y cómo está funcionando todo esto.")

# ===================================================================== 19. Empresa vs laboratorio
s = new_slide("Inciso 3.4 · Empresa y laboratorio", "La propuesta real y nuestra maqueta", notes=(
    "Hay que separar dos cosas. Para la empresa real proponemos cinco servidores propios, uno por sede, unidos "
    "por una VPN, que es como un túnel privado por internet. Para clase no tenemos cinco servidores, así que "
    "hicimos una maqueta en Azure: una sola computadora en la nube con dos SQL Server de verdad. Es como una "
    "maqueta de un edificio: más pequeña, pero funciona igual."))
for j, (head, sub, filas, col, light) in enumerate([
        ("Empresa real", "Propuesta", [("Servidores", "5 propios, uno por sede"),
                                       ("Conexión", "VPN: un túnel privado por internet"),
                                       ("Si falla una tienda", "Solo esa tienda se detiene"),
                                       ("Aplicación", "En el servidor de la empresa")], NAVY, AQUA2),
        ("Laboratorio", "Implementado en Azure", [("Servidores", "1 máquina virtual con 2 SQL Server"),
                                                  ("Conexión", "Servidores vinculados dentro de la VM"),
                                                  ("Si falla una tienda", "Se simula cortando el enlace"),
                                                  ("Aplicación", "Web Java en la misma VM, con HTTPS")], TEAL, AQUA)]):
    x = 0.6 + j * 6.23
    box(s, x, 1.7, 5.9, 4.95, fill=light)
    text(s, x + 0.35, 1.9, 5.2, 0.55, head, size=26, color=NAVY, bold=True, font=HEAD)
    text(s, x + 0.35, 2.45, 5.2, 0.4, sub, size=15, color=col, bold=True)
    for k, (a, b_) in enumerate(filas):
        y = 3.05 + k * 0.88
        box(s, x + 0.3, y, 5.3, 0.75, fill=WHITE)
        text(s, x + 0.5, y, 1.95, 0.75, a, size=14, color=MUTED, bold=True, anchor=MSO_ANCHOR.MIDDLE)
        text(s, x + 2.45, y, 3.05, 0.75, b_, size=15, anchor=MSO_ANCHOR.MIDDLE)

# ===================================================================== 20. Laboratorio en Azure
s = new_slide("Inciso 4 · Laboratorio en Azure", "Una computadora en la nube con todo adentro", notes=(
    "Rentamos una computadora en Azure, la nube de Microsoft: VM-NEXO-LAB01, en Estados Unidos, con 2 "
    "procesadores y 8 GB de memoria. Adentro hay tres cosas: la página web de NexoGest y dos SQL Server. El "
    "primero guarda las cuatro sucursales y el segundo, llamado CORP, guarda la base corporativa. Entre los "
    "dos hay un puente, los servidores vinculados. Nuestras laptops no guardan datos: solo abren la página. "
    "La puerta de entrada tiene un guardia, el firewall, que solo deja pasar a direcciones autorizadas como la "
    "de la UAM. Se apaga sola a las 11 de la noche para no gastar créditos."))
# PCs
for i, (h, d) in enumerate([("PC integrante", "Navegador"), ("PC integrante", "Navegador"), ("PC del DBA", "Escritorio remoto")]):
    y = 2.0 + i * 1.35
    b = box(s, 0.6, y, 2.2, 1.0, fill=AQUA)
    shape_text(b, [[(h, {"bold": True, "size": 14, "color": NAVY})], [(d, {"size": 12, "color": MUTED})]])
    line(s, 2.85, y + 0.5, 3.55, 3.85, color=LINE, width=1.75, arrow=True)
fw = box(s, 3.6, 3.05, 1.35, 1.6, fill=CORAL_L, line=CORAL, lw=1.25)
shape_text(fw, [[("Firewall", {"bold": True, "size": 14, "color": CORAL})],
                [("solo IP autorizadas", {"size": 11, "color": INK})]])
line(s, 4.97, 3.85, 5.45, 3.85, color=LINE, width=1.75, arrow=True)
# Azure
box(s, 5.4, 1.6, 7.33, 5.05, fill=AQUA, radius=0.04)
text(s, 5.65, 1.72, 6.9, 0.35, "Microsoft Azure · East US", size=14, color=TEAL, bold=True)
box(s, 5.65, 2.15, 6.85, 4.3, fill=WHITE, line=TEAL, lw=1.25, radius=0.04)
text(s, 5.9, 2.25, 6.4, 0.35, "VM-NEXO-LAB01 · Windows Server 2022 · 2 CPU · 8 GB", size=13, color=NAVY, bold=True)
web = box(s, 5.9, 2.7, 6.35, 0.75, fill=CITRUS_L, line=CITRUS, lw=1.25)
shape_text(web, [[("Aplicación web NexoGest (Java)", {"bold": True, "size": 15, "color": NAVY}),
                  ("   ·   entrada segura HTTPS", {"size": 13, "color": MUTED})]])
s1 = box(s, 5.9, 3.95, 2.85, 2.3, fill=TEAL)
shape_text(s1, [[("SQL Server", {"bold": True, "size": 15, "color": WHITE})],
                [("Sucursales", {"bold": True, "size": 15, "color": WHITE})],
                [("Nexo_Central · Nexo_Norte", {"size": 12, "color": WHITE})],
                [("Nexo_Sur · Nexo_Este", {"size": 12, "color": WHITE})]])
s2 = box(s, 9.4, 3.95, 2.85, 2.3, fill=NAVY)
shape_text(s2, [[("SQL Server", {"bold": True, "size": 15, "color": WHITE})],
                [("CORP", {"bold": True, "size": 15, "color": WHITE})],
                [("Nexo_Corporativa", {"size": 12, "color": WHITE})],
                [("almacén y dirección", {"size": 12, "color": AQUA2})]])
line(s, 8.8, 5.25, 9.35, 5.25, color=CITRUS, width=3.0, both=True)
text(s, 8.65, 4.45, 0.85, 0.7, "puente", size=11, color=MUTED, bold=True, align=PP_ALIGN.CENTER,
     anchor=MSO_ANCHOR.BOTTOM)
line(s, 7.3, 3.47, 7.3, 3.93, color=MUTED, width=1.5, arrow=True)
line(s, 10.8, 3.47, 10.8, 3.93, color=MUTED, width=1.5, arrow=True)
text(s, 0.6, 6.05, 4.6, 0.6, "Se apaga sola a las 23:00 · crédito estudiantil de USD 200",
     size=12, color=MUTED, italic=True)

# ===================================================================== 21. Cómo entra un empleado
s = new_slide("Inciso 7 · Seguridad", "¿Cómo entra un empleado?", notes=(
    "El empleado abre la página, escribe su usuario y contraseña; la contraseña se guarda cifrada con bcrypt, "
    "ni nosotros la podemos leer. La web habla con SQL Server con una cuenta de servicio con permisos mínimos, "
    "pero cada operación se ejecuta como el empleado, así SQL Server revisa sus permisos y la auditoría anota "
    "su nombre. SQL Server no está abierto a internet: desde afuera solo se ve la página web. Y cada gerente ve "
    "solo su sede: el de Sur no ve las ventas de Norte."))
pasos = [("1", "Abre la página", "Desde su navegador, con HTTPS"),
         ("2", "Inicia sesión", "Usuario y contraseña (guardada cifrada)"),
         ("3", "La web actúa por él", "SQL Server revisa sus permisos"),
         ("4", "Queda registrado", "La auditoría anota quién, qué y cuándo")]
for i, (n, h, d) in enumerate(pasos):
    x = 0.6 + i * 3.1
    circle(s, x + 0.95, 1.75, 0.95, TEAL, n, size=26)
    if i < 3:
        line(s, x + 2.0, 2.22, x + 3.95, 2.22, color=LINE, width=2.0, arrow=True)
    text(s, x, 2.85, 2.85, 0.45, h, size=19, color=NAVY, bold=True, align=PP_ALIGN.CENTER)
    text(s, x + 0.1, 3.35, 2.65, 0.9, d, size=15, align=PP_ALIGN.CENTER)
seg = [("SQL Server no se ve desde internet", "Desde afuera solo se ve la página web."),
       ("Sin contraseñas en el código", "Ni en GitHub, ni en Word, ni en capturas."),
       ("Cada sede ve lo suyo", "El gerente de Sur no ve las ventas de Norte.")]
for i, (h, d) in enumerate(seg):
    x = 0.6 + i * 4.1
    box(s, x, 4.55, 3.85, 2.1, fill=AQUA if i != 1 else CITRUS_L)
    text(s, x + 0.3, 4.75, 3.3, 0.75, h, size=17, color=NAVY, bold=True)
    text(s, x + 0.3, 5.55, 3.3, 0.95, d, size=15)

# ===================================================================== 22. Qué demuestra
s = new_slide("Inciso 3.4 · Evidencias", "Funcionando de verdad", notes=(
    "Esto no es solo diseño. A la izquierda, el administrador de SQL Server mostrando las dos instancias "
    "dentro de la máquina virtual. A la derecha, la web abierta desde una laptop. Por honestidad: en el "
    "laboratorio las dos instancias comparten la misma máquina y no hay una VPN real; eso pertenece a la "
    "propuesta para la empresa."))
img1 = EVID / "ssms_dos_instancias.png"
img2 = EVID / "web_nueva_interfaz_azure.png"
box(s, 0.6, 1.65, 4.6, 3.1, fill=AQUA)
s.shapes.add_picture(str(img1), Inches(0.8), Inches(2.4), width=Inches(4.2))
text(s, 0.8, 1.8, 4.2, 0.45, "Dos SQL Server en la misma VM", size=15, color=NAVY, bold=True)
box(s, 5.5, 1.65, 7.23, 3.1, fill=AQUA)
pic = s.shapes.add_picture(str(img2), Inches(5.7), Inches(2.3), height=Inches(2.35))
pic.left = int(Inches(5.5) + (Inches(7.23) - pic.width) / 2)
text(s, 5.7, 1.8, 6.8, 0.4, "La web abierta desde una laptop", size=15, color=NAVY, bold=True)
for j, (head, lst, col, light) in enumerate([
        ("Lo que se demuestra", ["Dos SQL Server reales unidos por servidores vinculados",
                                 "Consolidación sin duplicados, también tras un corte"], TEAL, AQUA),
        ("Límites que declaramos", ["Las dos instancias comparten una sola máquina",
                                    "La VPN es parte de la propuesta, no del laboratorio"], CORAL, CORAL_L)]):
    x = 0.6 + j * 6.23
    box(s, x, 5.0, 5.9, 1.65, fill=light)
    text(s, x + 0.3, 5.12, 5.3, 0.4, head, size=16, color=col if col != TEAL else NAVY, bold=True)
    bullets(s, x + 0.3, 5.55, 5.4, 1.05, lst, size=14, gap=4)

# ===================================================================== 24. Cierre
s = new_slide(dark=True, notes=(
    "Para cerrar: entendimos el negocio y sus reglas, lo convertimos en cinco bases de datos que se comunican "
    "sin duplicar información y lo pusimos a funcionar en Azure de forma segura. Gracias; quedamos atentos a "
    "sus preguntas."))
text(s, 0.8, 1.0, 11.5, 1.2, "Gracias", size=66, color=WHITE, bold=True, font=HEAD)
text(s, 0.8, 2.25, 11.5, 0.6, "¿Preguntas?", size=28, color=AQUA2)
res = [("1", "Entendimos el negocio", "Mercancía en tránsito, crédito, devoluciones y quién hace qué"),
       ("2", "Lo repartimos en 5 bases", "Cada sede responde por lo suyo; nada se cuenta dos veces"),
       ("3", "Funciona en Azure", "Dos SQL Server reales, una web segura y datos de prueba")]
for i, (n, h, d) in enumerate(res):
    x = 0.8 + i * 4.05
    circle(s, x, 3.75, 0.8, TEAL if i < 2 else CITRUS, n, size=22, color=WHITE if i < 2 else NAVY)
    text(s, x, 4.75, 3.7, 0.5, h, size=20, color=WHITE, bold=True)
    text(s, x, 5.3, 3.6, 1.0, d, size=15, color=AQUA2)

# ===================================================================== Respaldo: preguntas del docente
section("?", "Preguntas frecuentes", "Diapositivas de respaldo: se muestran solo si el profesor pregunta",
        "Estas diapositivas no se presentan de corrido. Se usan si el profesor hace alguna de estas preguntas.")

# ---- R1. ¿Cómo sabe Sur lo que hay en Norte?
s = new_slide("Respaldo · Pregunta 1", "¿Cómo sabe Sur lo que hay en Norte?", notes=(
    "Las sucursales no se conectan entre sí: se enteran de las otras a través de corporativo. Cada 15 minutos "
    "corporativo lee cuánto hay en cada tienda y lo anota en SaldoPorSede con la hora. Cuando Sur quiere saber, "
    "le pregunta a corporativo, no a Norte. Es como un pizarrón en la oficina central: cada tienda manda su "
    "conteo y Sur mira el pizarrón. Si Norte se cae, el pizarrón sigue mostrando su último dato con la hora, "
    "que no es lo mismo que cero. Y mirar no es apartar: Sur no puede reservar ni descontar nada de Norte."))
# diagrama: Norte -> Corporativo (pizarrón) -> Sur
nb = box(s, 0.6, 2.3, 2.4, 1.3, fill=TEAL, shape=MSO_SHAPE.CAN)
shape_text(nb, [[("Nexo_Norte", {"bold": True, "size": 17, "color": WHITE})],
                [("tiene 9 escobas", {"size": 13, "color": WHITE})]])
sb = box(s, 10.33, 2.3, 2.4, 1.3, fill=TEAL, shape=MSO_SHAPE.CAN)
shape_text(sb, [[("Nexo_Sur", {"bold": True, "size": 17, "color": WHITE})],
                [("“¿hay en Norte?”", {"size": 13, "color": WHITE})]])
pz = box(s, 4.7, 1.75, 3.9, 2.4, fill=NAVY)
text(s, 4.95, 1.9, 3.4, 0.4, "Corporativo · SaldoPorSede", size=15, color=CITRUS, bold=True)
filas_pz = [("Central", "14", "10:15"), ("Norte", "9", "10:15"), ("Sur", "3", "10:15"), ("Este", "6", "10:00")]
for i, (sd, n, h) in enumerate(filas_pz):
    y = 2.4 + i * 0.4
    hl = sd == "Norte"
    text(s, 4.95, y, 1.5, 0.38, sd, size=14, color=CITRUS if hl else WHITE, bold=hl)
    text(s, 6.45, y, 0.9, 0.38, n, size=14, color=CITRUS if hl else WHITE, bold=hl, align=PP_ALIGN.RIGHT)
    text(s, 7.45, y, 0.95, 0.38, h, size=14, color=AQUA2, align=PP_ALIGN.RIGHT)
line(s, 3.1, 2.95, 4.6, 2.95, color=TEAL, width=2.5, arrow=True)
text(s, 3.1, 3.1, 1.5, 0.6, "C · cada 15 min", size=11, color=MUTED, align=PP_ALIGN.CENTER)
line(s, 10.23, 2.95, 8.7, 2.95, color=CITRUS, width=2.5, arrow=True)
text(s, 8.72, 3.1, 1.5, 0.6, "consulta (solo lectura)", size=11, color=MUTED, align=PP_ALIGN.CENTER)
text(s, 0.6, 4.25, 12.1, 0.4, "Nunca hay una flecha directa de Norte a Sur: el dato pasa siempre por corporativo.",
     size=14, color=MUTED, italic=True, align=PP_ALIGN.CENTER)
for i, (h, d, col) in enumerate([
        ("Menos conexiones", "4 enlaces, uno por tienda, en vez de 6 si se conectaran todas entre sí.", AQUA),
        ("Más seguro", "Ninguna tienda tiene acceso a la base de otra: Sur no puede tocar lo de Norte.", AQUA),
        ("Siempre con hora", "Si Norte se cae, se ve su último dato y la hora. Sin dato nuevo no significa cero.", CITRUS_L)]):
    x = 0.6 + i * 4.1
    box(s, x, 4.85, 3.85, 1.8, fill=col)
    text(s, x + 0.3, 5.0, 3.3, 0.45, h, size=17, color=NAVY, bold=True)
    text(s, x + 0.3, 5.5, 3.3, 1.1, d, size=15)

# ---- R2. ¿Por qué cada 15 minutos y no al cierre?
s = new_slide("Respaldo · Pregunta 2", "¿Por qué cada 15 minutos y no al cierre del día?", notes=(
    "Una venta enviada no se edita: se corrige con otra operación, como en contabilidad. Si el cliente "
    "devuelve escobas, se registra una devolución que apunta al renglón original; si hubo un error, se "
    "devuelve el renglón y se hace una venta nueva; una diferencia de inventario es un ajuste con motivo y "
    "autorización. Esa corrección viaja a corporativo igual que la venta, con su número único, así que no hay "
    "que arreglar nada a mano en dos lados. Esperar al cierre no evita correcciones, porque una devolución "
    "puede llegar mañana. En cambio, las otras tiendas verían datos de ayer y todo el riesgo quedaría en un "
    "solo envío. Los 15 minutos son solo la programación del Job: se puede cambiar sin tocar el diseño."))
box(s, 0.6, 1.65, 5.9, 3.35, fill=AQUA)
text(s, 0.9, 1.8, 5.3, 0.5, "Una venta enviada no se edita: se compensa", size=18, color=NAVY, bold=True)
casos = [("Cliente devuelve 2", "Devolución al renglón original"),
         ("Error de cantidad", "Devolución + venta nueva correcta"),
         ("Falta inventario", "Ajuste con motivo y autorización")]
for i, (a, b_) in enumerate(casos):
    y = 2.35 + i * 0.68
    box(s, 0.9, y, 5.3, 0.56, fill=WHITE)
    text(s, 1.1, y, 2.2, 0.56, a, size=14, color=MUTED, bold=True, anchor=MSO_ANCHOR.MIDDLE)
    text(s, 3.3, y, 2.8, 0.56, b_, size=14, anchor=MSO_ANCHOR.MIDDLE)
text(s, 0.9, 4.4, 5.3, 0.5, "La corrección viaja igual que la venta: nada se arregla a mano en dos lados.",
     size=13, color=NAVY, italic=True)
box(s, 6.83, 1.65, 5.9, 3.35, fill=CORAL_L)
text(s, 7.13, 1.8, 5.3, 0.5, "Si se enviara solo al cierre…", size=18, color=CORAL, bold=True)
bullets(s, 7.13, 2.45, 5.3, 2.5, [
    "Sur vería el saldo de Norte de ayer, no el de hace un rato.",
    "Si el enlace falla justo al cierre, falta el día completo.",
    "Las devoluciones de mañana se corrigen igual: esperar no ahorra trabajo."], size=15, gap=10)
box(s, 0.6, 5.25, 12.13, 1.4, fill=NAVY)
text(s, 0.95, 5.25, 11.5, 1.4, [
    [("15 minutos es una decisión del equipo, no del caso. ", {"bold": True, "color": CITRUS}),
     ("Es solo la programación del Job: se puede cambiar a cada hora o al cierre sin tocar el diseño, porque el "
      "número único funciona con cualquier frecuencia. El cierre sigue existiendo como corte del día.", {"color": WHITE})]],
     size=16, anchor=MSO_ANCHOR.MIDDLE)

# ---- R3. ¿Los clientes se guardan en la sucursal?
s = new_slide("Respaldo · Pregunta 3", "¿La tabla de clientes se guarda en la base de la tienda?", notes=(
    "Sí, pero como copia. La tabla oficial es cat.Cliente en Nexo_Corporativa. Cada sucursal guarda una copia, "
    "cat.ClienteReplica, con todos los clientes de la empresa, para que el mismo cliente pueda comprar en "
    "cualquier tienda con el mismo código. La copia se actualiza cada 15 minutos trayendo solo los cambios y "
    "está en la base local para poder vender aunque se caiga el enlace. Si llega un cliente nuevo, la tienda "
    "lo registra ahí mismo con un código de su sede, por ejemplo NOR-C-000001, y le vende de inmediato. "
    "Ese cliente viaja a corporativo como un aviso más, antes que sus ventas, y desde ahí llega a las demás "
    "tiendas con el mismo código. Lo que no es copia son las deudas: la cuenta por cobrar y los abonos se guardan en la "
    "tienda donde se compró y se consolidan después."))
ob = box(s, 0.6, 1.9, 3.2, 1.9, fill=NAVY, shape=MSO_SHAPE.CAN)
shape_text(ob, [[("Nexo_Corporativa", {"bold": True, "size": 15, "color": WHITE})],
                [("cat.Cliente", {"bold": True, "size": 17, "color": CITRUS})],
                [("tabla oficial", {"size": 12, "color": AQUA2})]])
line(s, 3.85, 2.6, 5.15, 2.6, color=TEAL, width=2.5, arrow=True)
text(s, 3.75, 1.98, 1.5, 0.6, "D · solo cambios, cada 15 min", size=11, color=MUTED, align=PP_ALIGN.CENTER)
line(s, 5.15, 3.05, 3.85, 3.05, color=CITRUS, width=2.5, arrow=True)
text(s, 3.75, 3.12, 1.5, 0.6, "C · clientes nuevos", size=11, color=MUTED, align=PP_ALIGN.CENTER)
for i, n in enumerate(["Central", "Norte", "Sur", "Este"]):
    x = 5.2 + i * 1.9
    c = box(s, x, 2.05, 1.75, 1.6, fill=TEAL, shape=MSO_SHAPE.CAN)
    shape_text(c, [[(f"Nexo_{n}", {"bold": True, "size": 13, "color": WHITE})],
                   [("ClienteReplica", {"size": 11, "color": WHITE})]], margin=0.03)
text(s, 5.2, 3.75, 7.5, 0.4, "Cada tienda tiene a todos los clientes de la empresa, no solo los suyos.",
     size=13, color=MUTED, italic=True)
for i, (h, d, col) in enumerate([
        ("¿Por qué una copia local?", "Para vender aunque se caiga el enlace: la venta revisa que el cliente exista y esté activo.", AQUA),
        ("¿Y un cliente nuevo?", "La tienda lo registra (NOR-C-000001) y le vende ya. Corporativo lo reparte a las demás.", AQUA),
        ("¿Y las deudas?", "No son copia: la cuenta por cobrar y los abonos viven en la tienda donde se compró.", CITRUS_L)]):
    x = 0.6 + i * 4.1
    box(s, x, 4.45, 3.85, 2.2, fill=col)
    text(s, x + 0.3, 4.6, 3.3, 0.5, h, size=17, color=NAVY, bold=True)
    text(s, x + 0.3, 5.15, 3.3, 1.4, d, size=15)

prs.save(SALIDA)
print("OK", SALIDA, "·", len(prs.slides), "diapositivas")
