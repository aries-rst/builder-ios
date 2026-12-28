import Foundation

// ---------- план и факт ----------
// project.fact = { log: [{id,t:mat|work|deliv|misc,key,label,unit,qty,sum,date}], done: {key:true} }

/// Записи журнала (чтение не создаёт пустых полей в проекте)
func factLog() -> [Obj] { St.project.oo("fact")?.aa("log")?.objs ?? [] }
private func FACT() -> Obj { keep(St.project, "fact", obj(("log", arr()), ("done", obj()))) }

struct FRow: Identifiable {
    let id: String; let label: String; let unit: String
    let plan: Double; let price: Double; let bought: Double; let spent: Double
    let done: Bool; let inPlan: Bool
    var planSum: Double { plan * price }
    /// Сколько ещё купить (хвост меньше 0,5 % — это округление)
    var rest: Double { if done || !inPlan { return 0 }; let r = plan - bought; return r > plan * 0.005 ? r : 0 }
    var restSum: Double { rest * price }
    /// Перерасход по строке: заплачено больше плана либо куплено не из сметы
    var over: Bool { spent > 0 && (!inPlan || (price > 0 && spent + restSum > planSum * 1.005)) }
}
struct FactSum {
    var rows: [FRow]; var spentMat = 0.0, restMat = 0.0, work = 0.0, deliv = 0.0, misc = 0.0
    var spent: Double { spentMat + work + deliv + misc }
    var forecast = 0.0, budget = 0.0
}
/// Сравнение сметы с журналом трат. Ключ строки не зависит от языка: pk + номер среди строк с тем же pk (разные единицы).
func factCalc(_ E: Est) -> FactSum {
    let log = factLog(); let doneO = St.project.oo("fact")?.oo("done")
    var qty = [String: Double](), sum = [String: Double](), order = [String](), info = [String: Obj]()
    var R = FactSum(rows: [])
    for e in log {
        let v = e.n("sum")
        switch e.s("t") {
        case "mat": let k = e.s("key"); if info[k] == nil { order.append(k) }; info[k] = e; qty[k] = (qty[k] ?? 0) + e.n("qty"); sum[k] = (sum[k] ?? 0) + v; R.spentMat += v
        case "work": R.work += v
        case "deliv": R.deliv += v
        default: R.misc += v
        }
    }
    var cnt = [String: Int](), seen = Set<String>()
    for a in E.agg {
        let i = cnt[a.pk] ?? 0; cnt[a.pk] = i + 1; let k = i == 0 ? a.pk : a.pk + "#" + String(i); seen.insert(k)
        let row = FRow(id: k, label: a.label, unit: a.unit, plan: a.qty, price: E.price(a.pk), bought: qty[k] ?? 0, spent: sum[k] ?? 0, done: doneO?.b(k) ?? false, inPlan: true)
        R.rows.append(row); R.restMat += row.restSum
    }
    for k in order where !seen.contains(k) { let e = info[k]!; R.rows.append(FRow(id: k, label: e.s("label"), unit: e.s("unit"), plan: 0, price: 0, bought: qty[k] ?? 0, spent: sum[k] ?? 0, done: true, inPlan: false)) }
    R.budget = E.total
    R.forecast = R.spentMat + R.restMat + max(E.work, R.work) + max(E.logi, R.deliv) + R.misc
    return R
}
private func factPut(_ e: Obj) { e["id"] = newUid(factLog().count + 1); FACT().a("log").add(e) }
func factBuy(_ r: FRow, _ qty: Double, _ sum: Double, _ date: Date) {
    factPut(obj(("t", "mat"), ("key", r.id), ("label", r.label), ("unit", r.unit), ("qty", qty), ("sum", sum), ("date", dateStr(date))))
}
func factSpend(_ type: String, _ label: String, _ sum: Double, _ date: Date) {
    factPut(obj(("t", type), ("label", label), ("sum", sum), ("date", dateStr(date))))
}
func factDelete(_ id: String) { FACT().a("log").removeAll { ($0 as? Obj)?.s("id") == id } }
func factSetDone(_ key: String, _ v: Bool) { FACT().o("done")[key] = v ? true : nil }
func factType(_ e: Obj) -> String { switch e.s("t") { case "mat": return t("eMat"); case "work": return workWord(); case "deliv": return t("eLogiS"); default: return t("fcMisc") } }
/// Подпись записи: материал — на текущем языке, если он есть в смете
func factLabel(_ e: Obj, _ R: FactSum) -> String {
    if e.s("t") == "mat", let r = R.rows.first(where: { $0.id == e.s("key") }) { return r.label }
    return e.s("label").isEmpty ? factType(e) : e.s("label")
}
/// Новые записи сверху
func factJournal() -> [Obj] { factLog().enumerated().sorted { a, b in let x = a.element.s("date"), y = b.element.s("date"); return x == y ? a.offset > b.offset : x > y }.map { $0.element } }

func shoppingText(_ name: String, _ R: FactSum) -> String {
    "🛒 \(name)\n\n" + R.rows.filter { $0.rest > 0 }.map { "☐ \($0.label): \(qfmt($0.rest)) \($0.unit)" }.joined(separator: "\n") + "\n"
}
/// План и факт в Excel: лист сравнения с формулами и журнал трат
func factXlsx(_ E: Est, _ R: FactSum, _ loc: (String) -> String) -> Data {
    let cur = ", " + St.cur
    var rows: [[XC]] = [[t("cmName"), t("prUnit"), t("fcPlan"), t("ePrice") + cur, t("fcPlan") + cur, t("fcFact"), t("fcFact") + cur, t("fcDiff") + cur].map { .t(loc($0), 1) }]
    for x in R.rows { let r = rows.count + 1
        rows.append([.t(loc(x.label), 0), .t(loc(x.unit), 0), .n(x.plan, 2, nil), .n(x.price, 3, nil), .n(x.planSum, 3, "C\(r)*D\(r)"), .n(x.bought, 2, nil), .n(x.spent, 3, nil), .n(x.spent - x.planSum, 3, "G\(r)-E\(r)")]) }
    for (k, p, f) in [(workWord(), E.work, R.work), (t("eLogiS"), E.logi, R.deliv), (resWord(), E.res, 0.0), (t("fcMisc"), 0.0, R.misc)] { let r = rows.count + 1
        rows.append([.t(loc(k), 0), .none, .none, .none, .n(p, 3, nil), .none, .n(f, 3, nil), .n(f - p, 3, "G\(r)-E\(r)")]) }
    let last = rows.count
    rows.append([.t(loc(t("eGrand")), 1), .none, .none, .none, .n(E.total, 4, "SUM(E2:E\(last))"), .none, .n(R.spent, 4, "SUM(G2:G\(last))"), .n(R.spent - E.total, 4, "G\(last + 1)-E\(last + 1)")])
    rows.append([.t(loc(t("fcForecast")), 1), .none, .none, .none, .none, .none, .n(R.forecast, 4, nil), .none])
    var j: [[XC]] = [[t("fcDate"), "№", t("cmName"), t("prQty"), t("prUnit"), t("fcSum") + cur].map { .t(loc($0), 1) }]
    for (i, e) in factJournal().reversed().enumerated() { let m = e.s("t") == "mat"
        let name = m || e.s("label").isEmpty ? factLabel(e, R) : factType(e) + ": " + e.s("label")
        let unit = R.rows.first(where: { $0.id == e.s("key") })?.unit ?? e.s("unit")
        let q: XC = m ? .n(e.n("qty"), 2, nil) : .none, un: XC = m ? .t(loc(unit), 0) : .none
        j.append([.t(e.s("date"), 0), .n(Double(i + 1), 0, nil), .t(loc(name), 0), q, un, .n(e.n("sum"), 3, nil)]) }
    if j.count > 1 { let n = j.count; j.append([.none, .none, .t(loc(t("fcSpent")), 1), .none, .none, .n(R.spent, 4, "SUM(F2:F\(n))")]) }
    return xlsxBook([XSheet(name: t("fcTitle"), widths: [46, 9, 12, 14, 18, 12, 18, 18], rows: rows), XSheet(name: t("fcJournal"), widths: [13, 6, 50, 11, 9, 18], rows: j)])
}
