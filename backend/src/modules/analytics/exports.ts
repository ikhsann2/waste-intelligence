import ExcelJS from 'exceljs';
import PDFDocument from 'pdfkit';

export interface Column { key: string; title: string; width: number; money?: boolean; total?: boolean }
type Row = Record<string, string | number | null | undefined>;
const GREEN = '145A3A', LIGHT = 'F1FBF3';
/** Teks yang diawali tanda rumus dinetralkan supaya tidak dijalankan Excel. */
const safe = (v: Row[string]) => (typeof v === 'string' && /^[=+\-@\t\r]/.test(v) ? `'${v}` : v ?? '');

export async function toExcel(title: string, subtitle: string, sheets: { name: string; columns: Column[]; rows: Row[] }[]): Promise<Buffer> {
  const wb = new ExcelJS.Workbook();
  wb.creator = 'Waste Intelligence';
  for (const s of sheets) {
    const ws = wb.addWorksheet(s.name, { views: [{ state: 'frozen', ySplit: 4 }], pageSetup: { orientation: 'landscape', fitToPage: true, fitToHeight: 0 } });
    ws.columns = s.columns.map((c) => ({ key: c.key, width: c.width }));
    ws.getCell('A1').value = title; ws.getCell('A1').font = { bold: true, size: 15, color: { argb: `FF${GREEN}` } };
    ws.getCell('A2').value = subtitle; ws.getCell('A2').font = { color: { argb: 'FF6B7F73' } };
    const head = ws.getRow(4);
    s.columns.forEach((c, i) => { const x = head.getCell(i + 1); x.value = c.title; x.font = { bold: true, color: { argb: 'FFFFFFFF' } }; x.fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: `FF${GREEN}` } }; x.alignment = { vertical: 'middle', wrapText: true }; });
    s.rows.forEach((r, n) => { const row = ws.addRow(s.columns.map((c) => safe(r[c.key]))); if (n % 2) row.eachCell((x) => (x.fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: `FF${LIGHT}` } })); });
    const last = 4 + s.rows.length;
    if (s.rows.length && s.columns.some((c) => c.total)) { const t = ws.addRow(s.columns.map((c, i) => (c.total ? { formula: `SUM(${ws.getColumn(i + 1).letter}5:${ws.getColumn(i + 1).letter}${last})`, result: s.rows.reduce((a, r) => a + Number(r[c.key] ?? 0), 0) } : i === 0 ? 'Jumlah' : ''))); t.font = { bold: true }; }
    s.columns.forEach((c, i) => { if (c.money) ws.getColumn(i + 1).numFmt = '"Rp"#,##0'; });
    ws.autoFilter = { from: { row: 4, column: 1 }, to: { row: 4, column: s.columns.length } };
  }
  return Buffer.from(await wb.xlsx.writeBuffer());
}

export function toPdf(title: string, subtitle: string, stats: [string, string][], tables: { name: string; columns: Column[]; rows: Row[] }[]): Promise<Buffer> {
  return new Promise((done, fail) => {
    const d = new PDFDocument({ size: 'A4', layout: 'landscape', margin: 40, bufferPages: true, info: { Title: title, Author: 'Waste Intelligence' } }), out: Buffer[] = [], W = d.page.width - 80;
    d.on('data', (b: Buffer) => out.push(b)); d.on('end', () => done(Buffer.concat(out))); d.on('error', fail);
    d.font('Helvetica-Bold').fontSize(18).fillColor(`#${GREEN}`).text(title); d.font('Helvetica').fontSize(10).fillColor('#6B7F73').text(subtitle); d.moveDown();
    const y0 = d.y, w = W / Math.max(1, stats.length);
    stats.forEach(([k, v], i) => { d.fillColor('#6B7F73').fontSize(9).text(k, 40 + i * w, y0, { width: w - 8 }); d.font('Helvetica-Bold').fillColor('#18352A').fontSize(15).text(v, 40 + i * w, y0 + 13, { width: w - 8 }); d.font('Helvetica'); });
    d.y = y0 + 44;
    for (const t of tables) {
      if (d.y > d.page.height - 110) d.addPage();
      d.font('Helvetica-Bold').fontSize(12).fillColor('#18352A').text(t.name, 40, d.y + 8); d.moveDown(0.4);
      const sum = t.columns.reduce((a, c) => a + c.width, 0), ws = t.columns.map((c) => (c.width / sum) * W);
      const line = (cells: string[], head: boolean) => {
        d.font(head ? 'Helvetica-Bold' : 'Helvetica').fontSize(8.5);
        const h = Math.max(...cells.map((c, i) => d.heightOfString(c, { width: ws[i] - 8 }))) + 7;
        if (d.y + h > d.page.height - 50) { d.addPage(); if (!head) line(t.columns.map((c) => c.title), true); d.font('Helvetica').fontSize(8.5); }
        const y = d.y; if (head) d.rect(40, y, W, h).fill(`#${GREEN}`);
        let x = 40; cells.forEach((c, i) => { d.fillColor(head ? '#FFFFFF' : '#18352A').text(c, x + 4, y + 4, { width: ws[i] - 8 }); x += ws[i]; });
        if (!head) d.moveTo(40, y + h).lineTo(40 + W, y + h).lineWidth(0.4).strokeColor('#DDEBE1').stroke();
        d.x = 40; d.y = y + h;
      };
      line(t.columns.map((c) => c.title), true);
      if (!t.rows.length) d.font('Helvetica').fontSize(9).fillColor('#6B7F73').text('Belum ada data pada rentang ini.', 44, d.y + 6);
      for (const r of t.rows) line(t.columns.map((c) => { const v = r[c.key]; return v === null || v === undefined ? '-' : c.money ? `Rp${Number(v).toLocaleString('id-ID')}` : typeof v === 'number' ? v.toLocaleString('id-ID') : v; }), false);
    }
    const n = d.bufferedPageRange().count;
    for (let i = 0; i < n; i++) { d.switchToPage(i); d.page.margins.bottom = 0; d.fontSize(8).fillColor('#6B7F73').text(`Halaman ${i + 1} dari ${n}`, 40, d.page.height - 28, { width: W, align: 'right', lineBreak: false }); }
    d.end();
  });
}
