"""Funções de montagem dos manuais em Word (python-docx).

Formatação simples dentro dos textos:
  **negrito**   e   `código`   (fonte monoespaçada)
"""
import os
import re
import tempfile

from docx import Document
from docx.enum.section import WD_SECTION
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor
from PIL import Image

AZUL = RGBColor(0x1D, 0x4F, 0x91)
CINZA = RGBColor(0x55, 0x63, 0x6F)
FONTE = "Calibri"
MONO = "Consolas"

CORES_NOTA = {
    "dica": ("E8F1FB", "1D4F91", "Dica"),
    "atencao": ("FFF6DF", "8A5A00", "Atenção"),
    "importante": ("FBECEB", "B4332B", "Importante"),
}


class Manual:
    def __init__(self, titulo_curto):
        self.doc = Document()
        self.titulo_curto = titulo_curto
        self.n_figura = 0
        self.n_tabela = 0
        self._estilos()
        sec = self.doc.sections[0]
        sec.page_height, sec.page_width = Cm(29.7), Cm(21.0)
        sec.top_margin = sec.bottom_margin = Cm(2.3)
        sec.left_margin = sec.right_margin = Cm(2.3)

    # ------------------------------------------------------------ estilos
    def _estilos(self):
        st = self.doc.styles
        normal = st["Normal"]
        normal.font.name = FONTE
        normal.font.size = Pt(11)
        normal.element.rPr.rFonts.set(qn("w:eastAsia"), FONTE)
        pf = normal.paragraph_format
        pf.space_after = Pt(6)
        pf.line_spacing = 1.15
        for nome, tam, antes, depois in (("Heading 1", 17, 18, 8), ("Heading 2", 13.5, 14, 6), ("Heading 3", 12, 10, 4)):
            h = st[nome]
            h.font.name = FONTE
            rfonts = h.element.rPr.find(qn("w:rFonts"))
            if rfonts is None:
                rfonts = OxmlElement("w:rFonts")
                h.element.rPr.append(rfonts)
            for a in ("w:ascii", "w:hAnsi", "w:cs", "w:eastAsia"):
                rfonts.set(qn(a), FONTE)
            for a in ("w:asciiTheme", "w:hAnsiTheme", "w:cstheme", "w:eastAsiaTheme"):
                if rfonts.get(qn(a)) is not None:
                    del rfonts.attrib[qn(a)]
            h.font.size = Pt(tam)
            h.font.bold = True
            h.font.color.rgb = AZUL
            h.paragraph_format.space_before = Pt(antes)
            h.paragraph_format.space_after = Pt(depois)
            h.paragraph_format.keep_with_next = True

    # ------------------------------------------------------------ texto
    def _runs(self, par, texto, tamanho=None, cor=None):
        for parte in re.split(r"(\*\*[^*]+\*\*|`[^`]+`)", texto):
            if not parte:
                continue
            if parte.startswith("**"):
                r = par.add_run(parte[2:-2])
                r.bold = True
            elif parte.startswith("`"):
                r = par.add_run(parte[1:-1])
                r.font.name = MONO
                r._element.rPr.rFonts.set(qn("w:hAnsi"), MONO)
            else:
                r = par.add_run(parte)
            base = tamanho or 11
            # a fonte monoespaçada é mais larga: um pouco menor para acompanhar o texto
            r.font.size = Pt(round(base * 0.88 * 2) / 2) if parte.startswith("`") else (Pt(tamanho) if tamanho else None)
            if cor:
                r.font.color.rgb = cor
        return par

    def h1(self, t, nova_pagina=True):
        if nova_pagina:
            self.quebra()
        self.doc.add_heading(t, level=1)

    def h2(self, t):
        self.doc.add_heading(t, level=2)

    def h3(self, t):
        self.doc.add_heading(t, level=3)

    def p(self, texto, **kw):
        par = self.doc.add_paragraph()
        self._runs(par, texto, **kw)
        return par

    def lista(self, itens):
        for item in itens:
            par = self.doc.add_paragraph(style="List Bullet")
            self._runs(par, item)
            par.paragraph_format.space_after = Pt(3)

    def passos(self, itens, inicio=1):
        """Lista numerada manual, começando em `inicio`."""
        for i, item in enumerate(itens, inicio):
            par = self.doc.add_paragraph()
            par.paragraph_format.left_indent = Cm(0.9)
            par.paragraph_format.first_line_indent = Cm(-0.6)
            par.paragraph_format.space_after = Pt(4)
            r = par.add_run(f"{i}.\t")
            r.bold = True
            r.font.color.rgb = AZUL
            par.paragraph_format.tab_stops.add_tab_stop(Cm(0.9))
            self._runs(par, item)

    def codigo(self, texto):
        par = self.doc.add_paragraph()
        _sombrear(par, "EEF1F4")
        par.paragraph_format.left_indent = Cm(0.3)
        par.paragraph_format.space_before = Pt(2)
        par.paragraph_format.space_after = Pt(8)
        par.paragraph_format.line_spacing = 1.0
        linhas = texto.strip("\n").split("\n")
        for i, linha in enumerate(linhas):
            r = par.add_run(linha)
            r.font.name = MONO
            r._element.rPr.rFonts.set(qn("w:hAnsi"), MONO)
            r.font.size = Pt(9)
            if i < len(linhas) - 1:
                r.add_break()
        return par

    def nota(self, tipo, texto):
        fundo, cor, rotulo = CORES_NOTA[tipo]
        tab = self.doc.add_table(rows=1, cols=1)
        tab.alignment = WD_TABLE_ALIGNMENT.CENTER
        cel = tab.rows[0].cells[0]
        _sombrear_celula(cel, fundo)
        _bordas_celula(cel, cor)
        par = cel.paragraphs[0]
        par.paragraph_format.space_after = Pt(2)
        r = par.add_run(rotulo + ": ")
        r.bold = True
        r.font.color.rgb = RGBColor.from_string(cor)
        self._runs(par, texto)
        self.doc.add_paragraph().paragraph_format.space_after = Pt(2)

    def tabela(self, cabecalho, linhas, larguras_cm, legenda=None, tam=9.5):
        if legenda:
            self.n_tabela += 1
            leg = self.p(f"**Tabela {self.n_tabela}** – {legenda}", tamanho=9.5, cor=CINZA)
            leg.paragraph_format.keep_with_next = True
            leg.paragraph_format.space_after = Pt(3)
        tab = self.doc.add_table(rows=1, cols=len(cabecalho))
        tab.style = "Table Grid"
        tab.alignment = WD_TABLE_ALIGNMENT.CENTER
        _margens_tabela(tab, cima=45, lado=90)
        for i, c in enumerate(cabecalho):
            cel = tab.rows[0].cells[i]
            _sombrear_celula(cel, "1D4F91")
            cel.paragraphs[0].paragraph_format.space_after = Pt(0)
            self._runs(cel.paragraphs[0], f"**{c}**", tamanho=tam, cor=RGBColor(0xFF, 0xFF, 0xFF))
        _repetir_cabecalho(tab.rows[0])
        for linha in linhas:
            cells = tab.add_row().cells
            for i, valor in enumerate(linha):
                cells[i].paragraphs[0].paragraph_format.space_after = Pt(0)
                cells[i].paragraphs[0].paragraph_format.line_spacing = 1.0
                self._runs(cells[i].paragraphs[0], str(valor), tamanho=tam)
        for linha in tab.rows:
            for i, w in enumerate(larguras_cm):
                linha.cells[i].width = Cm(w)
        self.doc.add_paragraph().paragraph_format.space_after = Pt(2)
        return tab

    def figura(self, caminho, largura_cm, legenda):
        caminho = _aparar(caminho)
        par = self.doc.add_paragraph()
        par.alignment = WD_ALIGN_PARAGRAPH.CENTER
        par.paragraph_format.keep_with_next = True
        par.add_run().add_picture(caminho, width=Cm(largura_cm))
        self.n_figura += 1
        leg = self.p(f"**Figura {self.n_figura}** – {legenda}", tamanho=9.5, cor=CINZA)
        leg.alignment = WD_ALIGN_PARAGRAPH.CENTER
        leg.paragraph_format.space_after = Pt(10)

    def quebra(self):
        self.doc.add_paragraph().add_run().add_break(WD_BREAK.PAGE)

    # ------------------------------------------------------------ capa, sumário, rodapé
    def capa(self, titulo, subtitulo, publico):
        for _ in range(5):
            self.doc.add_paragraph()
        t = self.p(f"**{titulo}**", tamanho=28, cor=AZUL)
        t.alignment = WD_ALIGN_PARAGRAPH.CENTER
        s = self.p(subtitulo, tamanho=14, cor=CINZA)
        s.alignment = WD_ALIGN_PARAGRAPH.CENTER
        s.paragraph_format.space_after = Pt(30)
        pub = self.p(publico, tamanho=11)
        pub.alignment = WD_ALIGN_PARAGRAPH.CENTER
        for _ in range(9):
            self.doc.add_paragraph()
        for linha in ("Trabalho Final de Gerência de Redes (OGMR)",
                      "Universidade do Estado de Santa Catarina (Udesc), Joinville",
                      "Prof. Adriano Fiorese",
                      "Equipe IV: Arthur e André",
                      "Novembro de 2026"):
            par = self.p(linha, tamanho=11, cor=CINZA)
            par.alignment = WD_ALIGN_PARAGRAPH.CENTER
            par.paragraph_format.space_after = Pt(2)

    def sumario(self):
        self.quebra()
        h = self.p("**Sumário**", tamanho=17, cor=AZUL)
        h.paragraph_format.space_after = Pt(10)
        par = self.doc.add_paragraph()
        _campo(par, 'TOC \\o "1-2" \\h \\z \\u', "Clique com o botão direito e escolha Atualizar campo.")

    def rodape(self):
        sec = self.doc.sections[0]
        sec.different_first_page_header_footer = True
        cab = sec.header.paragraphs[0]
        cab.alignment = WD_ALIGN_PARAGRAPH.RIGHT
        self._runs(cab, f"Controle de Acesso à Internet via SNMP · {self.titulo_curto}", tamanho=8.5, cor=CINZA)
        rod = sec.footer.paragraphs[0]
        rod.alignment = WD_ALIGN_PARAGRAPH.CENTER
        r = rod.add_run("Página ")
        r.font.size = Pt(9)
        _campo(rod, "PAGE", "1", tamanho=9)

    def salvar(self, caminho):
        self.rodape()
        self.doc.save(caminho)


# ---------------------------------------------------------------- XML auxiliar
def _sombrear(par, cor):
    ppr = par._p.get_or_add_pPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), cor)
    ppr.append(shd)


def _sombrear_celula(cel, cor):
    tcpr = cel._tc.get_or_add_tcPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), cor)
    tcpr.append(shd)


def _bordas_celula(cel, cor):
    tcpr = cel._tc.get_or_add_tcPr()
    borders = OxmlElement("w:tcBorders")
    for lado in ("top", "left", "bottom", "right"):
        b = OxmlElement(f"w:{lado}")
        b.set(qn("w:val"), "single")
        b.set(qn("w:sz"), "18" if lado == "left" else "4")
        b.set(qn("w:color"), cor)
        borders.append(b)
    tcpr.append(borders)


def _margens_tabela(tab, cima, lado):
    tblpr = tab._tbl.tblPr
    mar = OxmlElement("w:tblCellMar")
    for nome, valor in (("top", cima), ("left", lado), ("bottom", cima), ("right", lado)):
        el = OxmlElement(f"w:{nome}")
        el.set(qn("w:w"), str(valor))
        el.set(qn("w:type"), "dxa")
        mar.append(el)
    tblpr.append(mar)


def _repetir_cabecalho(linha):
    trpr = linha._tr.get_or_add_trPr()
    th = OxmlElement("w:tblHeader")
    th.set(qn("w:val"), "true")
    trpr.append(th)


def _campo(par, instrucao, texto_provisorio, tamanho=None):
    def run_com(el):
        r = OxmlElement("w:r")
        if tamanho:
            rpr = OxmlElement("w:rPr")
            sz = OxmlElement("w:sz")
            sz.set(qn("w:val"), str(int(tamanho * 2)))
            rpr.append(sz)
            r.append(rpr)
        r.append(el)
        par._p.append(r)
    inicio = OxmlElement("w:fldChar")
    inicio.set(qn("w:fldCharType"), "begin")
    run_com(inicio)
    instr = OxmlElement("w:instrText")
    instr.set(qn("xml:space"), "preserve")
    instr.text = f" {instrucao} "
    run_com(instr)
    sep = OxmlElement("w:fldChar")
    sep.set(qn("w:fldCharType"), "separate")
    run_com(sep)
    t = OxmlElement("w:t")
    t.text = texto_provisorio
    run_com(t)
    fim = OxmlElement("w:fldChar")
    fim.set(qn("w:fldCharType"), "end")
    run_com(fim)


def _aparar(caminho):
    """Corta as bordas brancas da imagem (capturas de tela) e devolve o arquivo cortado."""
    img = Image.open(caminho).convert("RGB")
    fundo = Image.new("RGB", img.size, (255, 255, 255))
    from PIL import ImageChops
    caixa = ImageChops.difference(img, fundo).getbbox()
    if caixa is None:
        return caminho
    m = 12
    caixa = (max(caixa[0] - m, 0), max(caixa[1] - m, 0), min(caixa[2] + m, img.width), min(caixa[3] + m, img.height))
    saida = os.path.join(tempfile.gettempdir(), "aparado-" + os.path.basename(caminho))
    img.crop(caixa).save(saida)
    return saida
