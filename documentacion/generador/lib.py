import copy
import docx
from docx.shared import Pt, Inches, RGBColor
from docx.oxml.ns import qn
from docx.oxml import OxmlElement
from docx.enum.text import WD_BREAK

TOTAL = 9990  # ancho útil en DXA (carta, márgenes 1123)


class Builder:
    def __init__(self, doc):
        self.doc = doc
        self.out = []          # elementos generados en orden

    def _take(self, el):
        el.getparent().remove(el)
        self.out.append(el)
        return el

    # ---- párrafos ----
    def h1(self, t): return self._take(self.doc.add_paragraph(t, style="Heading 1")._p)
    def h2(self, t): return self._take(self.doc.add_paragraph(t, style="Heading 2")._p)

    def p(self, t, italic=False, size=None, bold=False):
        par = self.doc.add_paragraph()
        r = par.add_run(t); r.italic = italic; r.bold = bold
        if size: r.font.size = Pt(size)
        return self._take(par._p)

    def lp(self, label, t):
        par = self.doc.add_paragraph()
        r = par.add_run(label + "  "); r.bold = True
        par.add_run(t)
        return self._take(par._p)

    def bul(self, t, label=None):
        par = self.doc.add_paragraph(style="List Bullet")
        if label:
            r = par.add_run(label + " "); r.bold = True
        par.add_run(t)
        return self._take(par._p)

    def cap(self, t): return self.p(t, italic=True, size=9)

    def br(self):
        par = self.doc.add_paragraph(); par.add_run().add_break(WD_BREAK.PAGE)
        return self._take(par._p)

    def img(self, path, width_in=6.9):
        par = self.doc.add_paragraph(); par.add_run().add_picture(path, width=Inches(width_in))
        return self._take(par._p)

    def link(self, label, url):
        par = self.doc.add_paragraph()
        rid = self.doc.part.relate_to(url, "http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink", is_external=True)
        h = OxmlElement("w:hyperlink"); h.set(qn("r:id"), rid)
        r = OxmlElement("w:r"); rpr = OxmlElement("w:rPr")
        c = OxmlElement("w:color"); c.set(qn("w:val"), "1F5EA8"); rpr.append(c)
        u = OxmlElement("w:u"); u.set(qn("w:val"), "single"); rpr.append(u)
        r.append(rpr); tt = OxmlElement("w:t"); tt.text = label; r.append(tt); h.append(r)
        par._p.append(h)
        return self._take(par._p)

    # ---- tablas ----
    def tbl(self, header, rows, widths=None, size=10):
        n = len(header)
        if widths is None:
            widths = [TOTAL // n] * n
        else:
            s = sum(widths); widths = [int(w * TOTAL / s) for w in widths]
        t = self.doc.add_table(rows=1 + len(rows), cols=n)
        t.style = self.doc.styles["Table Grid"]
        tblPr = t._tbl.tblPr
        for old in tblPr.findall(qn("w:tblW")): tblPr.remove(old)
        tw = OxmlElement("w:tblW"); tw.set(qn("w:w"), str(sum(widths))); tw.set(qn("w:type"), "dxa"); tblPr.append(tw)
        grid = t._tbl.tblGrid
        for gc, w in zip(grid.findall(qn("w:gridCol")), widths): gc.set(qn("w:w"), str(w))
        for ri, row in enumerate([header] + rows):
            for ci, val in enumerate(row):
                cell = t.rows[ri].cells[ci]
                tcPr = cell._tc.get_or_add_tcPr()
                tcw = OxmlElement("w:tcW"); tcw.set(qn("w:w"), str(widths[ci])); tcw.set(qn("w:type"), "dxa")
                for old in tcPr.findall(qn("w:tcW")): tcPr.remove(old)
                tcPr.append(tcw)
                if ri == 0:
                    shd = OxmlElement("w:shd"); shd.set(qn("w:val"), "clear"); shd.set(qn("w:color"), "auto"); shd.set(qn("w:fill"), "DCE9EF"); tcPr.append(shd)
                par = cell.paragraphs[0]
                par.paragraph_format.space_after = Pt(3)
                bold_lead = None
                txt = str(val)
                if txt.startswith("**") and "**" in txt[2:]:
                    k = txt.index("**", 2); bold_lead = txt[2:k]; txt = txt[k + 2:]
                if bold_lead:
                    r = par.add_run(bold_lead); r.bold = True; r.font.size = Pt(size)
                r = par.add_run(txt); r.font.size = Pt(size); r.bold = (ri == 0)
        # encabezado repetido
        trPr = t.rows[0]._tr.get_or_add_trPr(); th = OxmlElement("w:tblHeader"); trPr.append(th)
        return self._take(t._tbl)


def set_text(par, text, bold_label=None):
    """Reemplaza el texto de un párrafo conservando el formato del primer run."""
    runs = par.runs
    rpr = copy.deepcopy(runs[-1]._r.rPr) if runs and runs[-1]._r.rPr is not None else None
    lab_rpr = copy.deepcopy(runs[0]._r.rPr) if runs and runs[0]._r.rPr is not None else None
    for r in runs: r._r.getparent().remove(r._r)
    if bold_label:
        r = par.add_run(bold_label + "  ")
        if lab_rpr is not None: r._r.insert(0, lab_rpr)
        r.bold = True
    r = par.add_run(text)
    if rpr is not None: r._r.insert(0, rpr)
    if bold_label: r.bold = False
