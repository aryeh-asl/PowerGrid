// Helpers for a Hebrew (RTL) thesis-style Word document built with docx-js.
const fs = require('fs');
const D = require('docx');
const { Paragraph, TextRun, Table, TableRow, TableCell, WidthType, ShadingType, AlignmentType,
        HeadingLevel, BorderStyle, ImageRun, PageBreak, VerticalAlign } = D;

const HEB = 'David';            // Hebrew (complex script) font
const LAT = 'Times New Roman';  // Latin text
const MONO = 'Consolas';
const font = (latin) => ({ ascii: latin, hAnsi: latin, cs: HEB, eastAsia: latin });
const BODY = 24;                // 12 pt

// inline markup: `code`, **bold**, *italic*
function runs(text, o = {}) {
  const out = [];
  const re = /(`[^`]+`|\*\*[^*]+\*\*|\*[^*]+\*)/g;
  let last = 0, m;
  const sz = o.size || BODY;
  const push = (t, extra = {}) => {
    if (!t) return;
    const isCode = extra.code;
    delete extra.code;
    out.push(new TextRun({
      text: t,
      font: isCode ? font(MONO) : font(LAT),
      size: isCode ? sz - 3 : sz, sizeComplexScript: sz,
      rightToLeft: !isCode && /[֐-׿]/.test(t) ? true : undefined,
      bold: o.bold || extra.bold, boldComplexScript: o.bold || extra.bold,
      italics: o.italics || extra.italics, italicsComplexScript: o.italics || extra.italics,
      color: o.color,
    }));
  };
  while ((m = re.exec(text)) !== null) {
    push(text.slice(last, m.index));
    const t = m[0];
    if (t.startsWith('`')) push(t.slice(1, -1), { code: true });
    else if (t.startsWith('**')) push(t.slice(2, -2), { bold: true });
    else push(t.slice(1, -1), { italics: true });
    last = m.index + t.length;
  }
  push(text.slice(last));
  return out;
}

const P = (text, o = {}) => new Paragraph({
  bidirectional: true,
  alignment: o.align || AlignmentType.BOTH,
  spacing: { after: o.after ?? 120, line: o.line || 360 },
  indent: o.indent,
  keepNext: o.keepNext,
  children: runs(text, o),
});

const H = (level, text) => new Paragraph({
  heading: [HeadingLevel.HEADING_1, HeadingLevel.HEADING_2, HeadingLevel.HEADING_3][level - 1],
  bidirectional: true,
  children: runs(text, { size: [32, 28, 25][level - 1], bold: true }),
});

const B = (text, lvl = 0) => new Paragraph({
  bidirectional: true, alignment: AlignmentType.BOTH,
  numbering: { reference: 'bul', level: lvl },
  spacing: { after: 60, line: 340 },
  children: runs(text),
});

const N = (text, ref = 'num') => new Paragraph({
  bidirectional: true, alignment: AlignmentType.BOTH,
  numbering: { reference: ref, level: 0 },
  spacing: { after: 60, line: 340 },
  children: runs(text),
});

// equation: LTR, centred, _{sub} ^{sup}, number at the right edge
function EQ(text, num) {
  const ch = [];
  const re = /(_\{[^}]*\}|\^\{[^}]*\})/g;
  let last = 0, m;
  const r = (t, ex = {}) => t && ch.push(new TextRun({ text: t, font: font('Cambria Math'), size: 23, ...ex }));
  while ((m = re.exec(text)) !== null) {
    r(text.slice(last, m.index));
    const t = m[0];
    r(t.slice(2, -1), t[0] === '_' ? { subScript: true } : { superScript: true });
    last = m.index + t.length;
  }
  r(text.slice(last));
  if (num) {
    ch.push(new TextRun({ children: [new D.PositionalTab({ alignment: D.PositionalTabAlignment.RIGHT,
      relativeTo: D.PositionalTabRelativeTo.MARGIN, leader: D.PositionalTabLeader.NONE })] }));
    ch.push(new TextRun({ text: `(${num})`, font: font(LAT), size: 22 }));
  }
  return new Paragraph({ alignment: AlignmentType.CENTER, spacing: { before: 60, after: 120 }, children: ch });
}

const CAP = (text) => new Paragraph({
  bidirectional: true, alignment: AlignmentType.CENTER, spacing: { before: 60, after: 240 },
  children: runs(text, { size: 20, bold: true }),
});
const CAPTOP = (text) => new Paragraph({
  bidirectional: true, alignment: AlignmentType.CENTER, spacing: { before: 180, after: 80 },
  keepNext: true, children: runs(text, { size: 20, bold: true }),
});

const TW = 9026;   // A4 text width with 1" margins (DXA)
const border = { style: BorderStyle.SINGLE, size: 4, color: '808080' };
const borders = { top: border, bottom: border, left: border, right: border };

// table; widths in relative units, first column printed at the right (RTL)
function TBL(head, rows, widths, o = {}) {
  const tot = widths.reduce((a, b) => a + b, 0);
  const w = widths.map((x) => Math.floor(x / tot * TW));
  w[0] += TW - w.reduce((a, b) => a + b, 0);
  const sz = o.size || 18;
  const cell = (t, i, hdr) => new TableCell({
    borders, width: { size: w[i], type: WidthType.DXA },
    margins: { top: 40, bottom: 40, left: 70, right: 70 },
    verticalAlign: VerticalAlign.CENTER,
    shading: hdr ? { fill: 'D9E2F3', type: ShadingType.CLEAR, color: 'auto' } : undefined,
    children: String(t).split('\n').map((line) => new Paragraph({
      bidirectional: /[\u0590-\u05FF]/.test(line),
      alignment: (o.center && o.center.includes(i)) || hdr ? AlignmentType.CENTER : AlignmentType.START,
      spacing: { after: 0, line: 260 },
      children: runs(line, { size: sz, bold: hdr }),
    })),
  });
  return new Table({
    width: { size: TW, type: WidthType.DXA }, columnWidths: w, visuallyRightToLeft: true,
    rows: [new TableRow({ tableHeader: true, cantSplit: true, children: head.map((h, i) => cell(h, i, true)) }),
           ...rows.map((r) => new TableRow({ cantSplit: true, children: r.map((t, i) => cell(t, i, false)) }))],
  });
}

function FIG(file, wpx, hpx, caption) {
  return [new Paragraph({ alignment: AlignmentType.CENTER, keepNext: true, spacing: { before: 120 },
    children: [new ImageRun({ type: 'png', data: fs.readFileSync(file), transformation: { width: wpx, height: hpx },
      altText: { title: caption, description: caption, name: caption } })] }), CAP(caption)];
}

const PB = () => new Paragraph({ children: [new PageBreak()] });

module.exports = { D, P, H, B, N, EQ, CAP, CAPTOP, TBL, FIG, PB, runs, font, HEB, LAT, BODY };
