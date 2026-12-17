#!/usr/bin/env python3
"""Render docs/REPORT.md to a reproducible, searchable PDF using ReportLab.

Usage: python docs/render_report.py
All input and output are inside this repository; no external URLs or services.
"""
from __future__ import annotations
from pathlib import Path
import html
import re

from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (
    BaseDocTemplate, Frame, PageTemplate, Paragraph, Spacer, Table, TableStyle,
    Preformatted, KeepTogether, HRFlowable,
)

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "REPORT.md"
DEST = ROOT / "REPORT.pdf"
BASE = "/usr/share/fonts/truetype/dejavu"
if Path(BASE, "DejaVuSans.ttf").exists():
    pdfmetrics.registerFont(TTFont("DVSans", f"{BASE}/DejaVuSans.ttf"))
    pdfmetrics.registerFont(TTFont("DVSansBold", f"{BASE}/DejaVuSans-Bold.ttf"))
    pdfmetrics.registerFontFamily("DVSans", normal="DVSans", bold="DVSansBold")
    FONT = "DVSans"
else:
    FONT = "Helvetica"

def inline_markup(value: str) -> str:
    result = html.escape(value.strip())
    # Render inline code before applying bold, so the tags remain under our control.
    result = re.sub(r"`([^`]+)`", lambda m: '<font color="#115d78">' + m.group(1) + "</font>", result)
    result = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", result)
    result = re.sub(r"\[([^\]]+)\]\(([^\)]+)\)", r"\1", result)
    return result.replace("→", "&#8594;").replace("≤", "&#8804;").replace("≥", "&#8805;")

styles = getSampleStyleSheet()
styles.add(ParagraphStyle(name="ReportTitle", parent=styles["Title"], fontName=FONT,
                          fontSize=19, leading=25, textColor=colors.HexColor("#17354d"), spaceAfter=14))
styles.add(ParagraphStyle(name="ReportHeading", parent=styles["Heading2"], fontName=FONT,
                          fontSize=12.7, leading=17, textColor=colors.HexColor("#17354d"),
                          spaceBefore=13, spaceAfter=6, keepWithNext=True))
styles.add(ParagraphStyle(name="ReportSubheading", parent=styles["Heading3"], fontName=FONT,
                          fontSize=10.4, leading=14, textColor=colors.HexColor("#234d66"),
                          spaceBefore=9, spaceAfter=3, keepWithNext=True))
styles.add(ParagraphStyle(name="ReportBody", fontName=FONT, fontSize=8.55, leading=13.1,
                          spaceAfter=6, textColor=colors.HexColor("#253545"), alignment=TA_LEFT))
styles.add(ParagraphStyle(name="ReportSmall", parent=styles["ReportBody"], fontSize=7.05,
                          leading=10.4, spaceAfter=0))
styles.add(ParagraphStyle(name="ReportBullet", parent=styles["ReportBody"], leftIndent=14,
                          firstLineIndent=-9, spaceAfter=3))
styles.add(ParagraphStyle(name="ReportQuote", parent=styles["ReportBody"], leftIndent=12,
                          textColor=colors.HexColor("#536478"), spaceBefore=4, spaceAfter=8))
styles.add(ParagraphStyle(name="ReportCode", fontName=FONT, fontSize=7.0, leading=10.5,
                          textColor=colors.HexColor("#284560")))

def footer(canvas, doc):
    canvas.saveState()
    width, height = A4
    canvas.setStrokeColor(colors.HexColor("#d7e0e7"))
    canvas.line(18*mm, 17*mm, width-18*mm, 17*mm)
    canvas.setFont(FONT, 7.1)
    canvas.setFillColor(colors.HexColor("#718090"))
    canvas.drawString(18*mm, 12*mm, "LADIN TICKETS  |  CMPE351  |  FINAL TECHNICAL REPORT")
    canvas.drawRightString(width-18*mm, 12*mm, f"Page {doc.page}")
    canvas.restoreState()

doc = BaseDocTemplate(str(DEST), pagesize=A4, title="CMPE351 Ladin Tickets Final Technical Report",
                      author="CMPE351 Project 03",
                      leftMargin=19*mm, rightMargin=19*mm, topMargin=20*mm, bottomMargin=21*mm)
width, height = A4
frame = Frame(doc.leftMargin, doc.bottomMargin, doc.width, doc.height, showBoundary=0)
doc.addPageTemplates(PageTemplate(id="report", frames=[frame], onPage=footer))
story: list = []
text = SOURCE.read_text(encoding="utf-8").splitlines()
i = 0
while i < len(text):
    raw = text[i]
    stripped = raw.strip()
    if not stripped:
        i += 1
        continue
    if stripped.startswith("```"):
        i += 1
        code = []
        while i < len(text) and not text[i].strip().startswith("```"):
            code.append(text[i].rstrip())
            i += 1
        story.append(Preformatted("\n".join(code), styles["ReportCode"], maxLineLength=100))
        story.append(Spacer(1, 6))
    elif stripped.startswith("|") and i+1 < len(text) and re.match(r"^\|?[ :\-|]+\|?$", text[i+1].strip()):
        rows = []
        while i < len(text) and text[i].strip().startswith("|"):
            if not re.match(r"^\|?[ :\-|]+\|?$", text[i].strip()):
                values = [c.strip() for c in text[i].strip().strip("|").split("|")]
                rows.append([Paragraph(inline_markup(c), styles["ReportSmall"]) for c in values])
            i += 1
        if rows:
            columns = len(rows[0])
            usable = doc.width
            if columns == 2:
                widths = [usable*0.33, usable*0.67]
            elif columns == 3:
                widths = [usable*0.28, usable*0.36, usable*0.36]
            else:
                widths = [usable/columns]*columns
            table = Table(rows, colWidths=widths, hAlign="LEFT", repeatRows=1)
            table.setStyle(TableStyle([
                ("BACKGROUND", (0,0), (-1,0), colors.HexColor("#e8eef3")),
                ("TEXTCOLOR", (0,0), (-1,0), colors.HexColor("#17354d")),
                ("GRID", (0,0), (-1,-1), 0.25, colors.HexColor("#cbd6df")),
                ("VALIGN", (0,0), (-1,-1), "TOP"),
                ("TOPPADDING", (0,0), (-1,-1), 5),
                ("BOTTOMPADDING", (0,0), (-1,-1), 5),
                ("LEFTPADDING", (0,0), (-1,-1), 6),
                ("RIGHTPADDING", (0,0), (-1,-1), 6),
            ]))
            story.append(table)
            story.append(Spacer(1, 8))
        continue
    elif stripped.startswith("# "):
        story.append(Paragraph(inline_markup(stripped[2:]), styles["ReportTitle"]))
    elif stripped.startswith("## "):
        story.append(Paragraph(inline_markup(stripped[3:]), styles["ReportHeading"]))
    elif stripped.startswith("### "):
        story.append(Paragraph(inline_markup(stripped[4:]), styles["ReportSubheading"]))
    elif stripped.startswith("> "):
        story.append(Paragraph(inline_markup(stripped[2:]), styles["ReportQuote"]))
    elif stripped.startswith("- ") or re.match(r"^\d+\.\s", stripped):
        item = re.sub(r"^(?:- |\d+\.\s)", "", stripped)
        story.append(Paragraph("•  " + inline_markup(item), styles["ReportBullet"]))
    else:
        paragraph = [stripped]
        while i+1 < len(text) and text[i+1].strip() and not (
            text[i+1].lstrip().startswith(("#", "|", ">", "- ", "```"))
            or re.match(r"^\d+\.\s", text[i+1].lstrip())
        ):
            i += 1
            paragraph.append(text[i].strip())
        story.append(Paragraph(inline_markup(" ".join(paragraph)), styles["ReportBody"]))
    i += 1

doc.build(story)
print(f"Wrote {DEST}: {DEST.stat().st_size:,} bytes")
