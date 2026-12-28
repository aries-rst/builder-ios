import Foundation

/// Ячейка: текст или число (с формулой). Стили: 0 обычный, 1 жирный, 2 количество, 3 деньги, 4 деньги жирным.
enum XC { case t(String, Int); case n(Double, Int, String?); case none }
struct XSheet { let name: String; let widths: [Int]; let rows: [[XC]] }

/// Книга Excel (.xlsx) без сторонних библиотек
func xlsxBook(_ sheets: [XSheet]) -> Data {
    func esc(_ s: String) -> String {
        var o = ""; for c in s.unicodeScalars { switch c { case "&": o += "&amp;"; case "<": o += "&lt;"; case ">": o += "&gt;"; case "\"": o += "&quot;"; default: if c.value < 32 { o += " " } else { o.unicodeScalars.append(c) } } }; return o }
    func col(_ i: Int) -> String { String(UnicodeScalar(UInt8(65 + i))) }
    let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main", rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships", pk = "http://schemas.openxmlformats.org/package/2006"
    let mt = "application/vnd.openxmlformats-officedocument.spreadsheetml"
    let rtl = RTL_LANGS.contains(St.lang) ? " rightToLeft=\"1\"" : ""
    let bad = CharacterSet(charactersIn: "[]:*?/\\'\"")
    var used = Set<String>()
    let names: [String] = sheets.enumerated().map { i, s in
        var n = String(s.name.components(separatedBy: bad).joined(separator: " ").trimmingCharacters(in: .whitespaces).prefix(31))
        if n.isEmpty || used.contains(n.lowercased()) { n = "Sheet\(i + 1)" }; used.insert(n.lowercased()); return n }
    var files: [(String, String)] = []
    var types = "<Types xmlns=\"\(pk)/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/>"
    types += "<Override PartName=\"/xl/workbook.xml\" ContentType=\"\(mt).sheet.main+xml\"/><Override PartName=\"/xl/styles.xml\" ContentType=\"\(mt).styles+xml\"/>"
    var wb = "", rels = ""
    for i in sheets.indices {
        types += "<Override PartName=\"/xl/worksheets/sheet\(i + 1).xml\" ContentType=\"\(mt).worksheet+xml\"/>"
        wb += "<sheet name=\"\(esc(names[i]))\" sheetId=\"\(i + 1)\" r:id=\"rId\(i + 1)\"/>"
        rels += "<Relationship Id=\"rId\(i + 1)\" Type=\"\(rel)/worksheet\" Target=\"worksheets/sheet\(i + 1).xml\"/>"
    }
    files.append(("[Content_Types].xml", types + "</Types>"))
    files.append(("_rels/.rels", "<Relationships xmlns=\"\(pk)/relationships\"><Relationship Id=\"rId1\" Type=\"\(rel)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>"))
    files.append(("xl/workbook.xml", "<workbook xmlns=\"\(ns)\" xmlns:r=\"\(rel)\"><sheets>\(wb)</sheets><calcPr calcId=\"191029\" fullCalcOnLoad=\"1\"/></workbook>"))
    files.append(("xl/_rels/workbook.xml.rels", "<Relationships xmlns=\"\(pk)/relationships\">\(rels)<Relationship Id=\"rId\(sheets.count + 1)\" Type=\"\(rel)/styles\" Target=\"styles.xml\"/></Relationships>"))
    let xf: String = [(0, 0), (0, 1), (164, 0), (4, 0), (4, 1)].map { (n: Int, f: Int) -> String in "<xf numFmtId=\"\(n)\" fontId=\"\(f)\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyNumberFormat=\"1\" applyFont=\"1\"/>" }.joined()
    var st = "<styleSheet xmlns=\"\(ns)\"><numFmts count=\"1\"><numFmt numFmtId=\"164\" formatCode=\"#,##0.###\"/></numFmts><fonts count=\"2\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font><font><b/><sz val=\"11\"/><name val=\"Calibri\"/></font></fonts>"
    st += "<fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill></fills><borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>"
    st += "<cellXfs count=\"5\">\(xf)</cellXfs></styleSheet>"
    files.append(("xl/styles.xml", st))
    for (i, sh) in sheets.enumerated() {
        var b = ""
        for (r0, row) in sh.rows.enumerated() {
            let r = r0 + 1; b += "<row r=\"\(r)\">"
            for (c, cell) in row.enumerated() {
                let ref = col(c) + String(r)
                switch cell {
                case .none: break
                case .t(let v, let s): b += "<c r=\"\(ref)\" s=\"\(s)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(esc(v))</t></is></c>"
                case .n(let v, let s, let f): b += "<c r=\"\(ref)\" s=\"\(s)\">" + (f.map { "<f>\($0)</f>" } ?? "") + "<v>\(fmt(v, 4))</v></c>"
                }
            }
            b += "</row>"
        }
        let cols = sh.widths.enumerated().map { "<col min=\"\($0.offset + 1)\" max=\"\($0.offset + 1)\" width=\"\($0.element)\" customWidth=\"1\"/>" }.joined()
        files.append(("xl/worksheets/sheet\(i + 1).xml", "<worksheet xmlns=\"\(ns)\"><sheetViews><sheetView\(rtl) workbookViewId=\"0\"><pane ySplit=\"1\" topLeftCell=\"A2\" activePane=\"bottomLeft\" state=\"frozen\"/></sheetView></sheetViews><cols>\(cols)</cols><sheetData>\(b)</sheetData></worksheet>"))
    }
    return zipStore(files.map { ($0.0, Data(("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n" + $0.1).utf8)) })
}

// ---------- ZIP без сжатия ----------
private let crcTable: [UInt32] = (0..<256).map { i in var c = UInt32(i); for _ in 0..<8 { c = c & 1 == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }; return c }
private func crc32(_ d: Data) -> UInt32 { var c: UInt32 = 0xFFFFFFFF; for b in d { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }; return c ^ 0xFFFFFFFF }
func zipStore(_ files: [(String, Data)]) -> Data {
    var out = Data(), dir = Data()
    func u16(_ d: inout Data, _ v: Int) { d.append(UInt8(v & 255)); d.append(UInt8((v >> 8) & 255)) }
    func u32(_ d: inout Data, _ v: UInt32) { for i in 0..<4 { d.append(UInt8((v >> UInt32(8 * i)) & 255)) } }
    for (name, data) in files {
        let nm = Data(name.utf8), crc = crc32(data), off = UInt32(out.count), sz = UInt32(data.count)
        func common(_ d: inout Data) { u16(&d, 20); u16(&d, 0x800); u16(&d, 0); u16(&d, 0); u16(&d, 0x21); u32(&d, crc); u32(&d, sz); u32(&d, sz); u16(&d, nm.count); u16(&d, 0) }
        u32(&out, 0x04034b50); common(&out); out.append(nm); out.append(data)
        u32(&dir, 0x02014b50); u16(&dir, 20); common(&dir); u16(&dir, 0); u16(&dir, 0); u16(&dir, 0); u32(&dir, 0); u32(&dir, off); dir.append(nm)
    }
    let start = UInt32(out.count); out.append(dir)
    u32(&out, 0x06054b50); u16(&out, 0); u16(&out, 0); u16(&out, files.count); u16(&out, files.count); u32(&out, UInt32(dir.count)); u32(&out, start); u16(&out, 0)
    return out
}

func workWord() -> String { t("eWork").components(separatedBy: ",")[0] }
func resWord() -> String { t("eReserve").components(separatedBy: ",")[0] }

/// Смета как книга Excel (как на Android). loc — перевод единиц в подписях. Суммы — формулами, чтобы цены можно было менять в Excel.
func estimateXlsx(_ E: Est, _ loc: (String) -> String) -> Data {
    var rows: [[XC]] = [[t("prProject"), t("modules"), t("cmName"), t("prQty"), t("prUnit"), t("ePrice") + ", " + St.cur, "Σ, " + St.cur].map { .t(loc($0), 1) }]
    for l in E.L { let r = rows.count + 1; let pr = E.price(l.pk)
        rows.append([.t(loc(l.g ?? ""), 0), .t(loc(l.sec ?? ""), 0), .t(loc(l.label), 0), .n(l.qty, 2, nil), .t(loc(l.unit), 0), .n(pr, 3, nil), .n(l.qty * pr, 3, "D\(r)*F\(r)")]) }
    let last = rows.count; rows.append([]); let first = rows.count + 1
    for (i, kv) in [(t("eMat"), E.mat), (t("eLogiS"), E.logi), (workWord(), E.work), (resWord(), E.res)].enumerated() {
        rows.append([.none, .none, .t(loc(kv.0), 1), .none, .none, .none, .n(kv.1, 4, i == 0 && last > 1 ? "SUM(G2:G\(last))" : nil)]) }
    rows.append([.none, .none, .t(loc(t("eGrand")), 1), .none, .none, .none, .n(E.total, 4, "SUM(G\(first):G\(rows.count))")])
    return xlsxBook([XSheet(name: t("mEstimate"), widths: [24, 24, 46, 11, 9, 16, 18], rows: rows)])
}
