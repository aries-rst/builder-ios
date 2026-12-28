import SwiftUI

func hideKb() { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
func projName() -> String { Store.list().first { ($0["id"] as? String) == Store.pid }.map { Store.title($0) } ?? "" }

/// Поле ввода, значение которого нужно сразу по нажатию кнопки рядом
struct LField: View {
    let label: String; @Binding var text: String; var number = true
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Txt(label, 12, C.muted)
            KField(text: $text, keyboard: number ? .decimalPad : .default).padding(10).background(C.field).cornerRadius(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(C.border, lineWidth: 1))
        }.padding(.vertical, 3).frame(maxWidth: .infinity, alignment: .leading)
    }
}
/// Дата через календарь (даты проекта — UTC-полночь)
struct DateIn: View {
    let label: String; @Binding var date: Date
    var body: some View {
        HStack(spacing: 8) {
            Txt(label, 14, C.muted).frame(maxWidth: .infinity, alignment: .leading)
            DatePicker("", selection: $date, displayedComponents: .date).labelsHidden().datePickerStyle(.compact).tint(C.accent)
                .environment(\.calendar, utcCal).environment(\.timeZone, TimeZone(identifier: "UTC")!)
                .environment(\.locale, Locale(identifier: St.lang == "en" ? "en_GB" : (St.lang == "uzc" ? "uz-Cyrl" : St.lang)))
        }.padding(.vertical, 4)
    }
}

struct FactScreen: View {
    @ObservedObject var u = UIS.shared
    @State private var tab = "buy"
    @State private var open: String? = nil
    init() {
        #if DEBUG
        if Shots.open { _open = State(initialValue: factCalc(estimate()).rows.first { $0.rest > 0 }?.id) }
        #endif
    }
    var body: some View {
        let E = estimate(); let R = factCalc(E)
        let toBuy = R.rows.filter { $0.rest > 0 }, bought = R.rows.filter { $0.bought > 0 || $0.spent > 0 }, over = R.rows.filter { $0.over }
        let shown = tab == "buy" ? toBuy : tab == "got" ? bought : tab == "over" ? over : R.rows
        Page {
            TopBar(T("fcTitle"), { go("home") })
            FactTotals(E: E, R: R)
            if R.rows.isEmpty { Sec { Txt(T("eEmpty"), 15); OBtn("📐 " + T("noBGo")) { go("plot") } } }
            else {
                Sec(T("eMat")) {
                    Chips {
                        FChip(T("fcToBuy") + " · \(toBuy.count)", tab == "buy") { tab = "buy" }
                        FChip(T("fcBought") + " · \(bought.count)", tab == "got") { tab = "got" }
                        if !over.isEmpty { FChip(T("fcOver") + " · \(over.count)", tab == "over") { tab = "over" } }
                        FChip(T("fcAll") + " · \(R.rows.count)", tab == "all") { tab = "all" }
                    }
                    if shown.isEmpty { Hint(T("fcNone")) }
                    ForEach(shown) { r in FactRow(r: r, open: open == r.id) { hideKb(); open = open == r.id ? nil : r.id } }
                    if !toBuy.isEmpty { OBtn("🛒 " + T("fcShare"), full: true) { shareItems([L(shoppingText(projName(), R))]) } }
                }
            }
            SpendForm()
            Sec(T("fcJournal")) {
                let J = factJournal()
                if J.isEmpty { Hint(T("fcEmpty"), top: 0) }
                ForEach(Array(J.enumerated()), id: \.element.keyId) { _, e in
                    Divider1()
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 0) {
                            Txt(factLabel(e, R), 14)
                            Txt(sub(e, R), 12, C.muted)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Txt(money(e.n("sum")), 13, bold: true, align: .trailing)
                        IconBtn("✕", C.warn) { factDelete(e.s("id")); upd() }
                    }.padding(.vertical, 4)
                }
            }
            Btn("⬇️ " + T("fcXlsx"), false) { hideKb(); Premium.gate("csv") { let e = estimate(); shareFile("plan-fact.xlsx", factXlsx(e, factCalc(e), L), review: true) } }
        }
    }
}
private func sub(_ e: Obj, _ R: FactSum) -> String {
    let d = parseDate(e.s("date")).map { schedFmt($0, "d MMM yyyy") } ?? ""
    if e.s("t") != "mat" { return d + " · " + factType(e) }
    let unit = R.rows.first(where: { $0.id == e.s("key") })?.unit ?? e.s("unit")
    return d + " · " + qfmt(e.n("qty")) + " " + unit
}
private extension Obj { var keyId: String { s("id") } }

/// Чип, который меняет только вид экрана (проект не сохраняется)
struct FChip: View {
    let text: String; let on: Bool; let action: () -> Void
    init(_ text: String, _ on: Bool, _ action: @escaping () -> Void) { self.text = text; self.on = on; self.action = action }
    var body: some View {
        Txt(text, 14, on ? C.onAccent : C.text, bold: on, align: .center).padding(.horizontal, 14).padding(.vertical, 8).background(on ? C.accent : C.field).cornerRadius(20)
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(on ? C.accent : C.border, lineWidth: 1)).onTapGesture(perform: action)
    }
}

struct FactTotals: View {
    let E: Est; let R: FactSum
    var body: some View {
        let left = R.budget - R.spent; let d = R.forecast - R.budget; let part = R.budget > 0 ? R.spent / R.budget : 0
        Sec {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) { Txt(T("fcSpent"), 13, C.muted); Txt(money(R.spent), 22, C.accent, bold: true) }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 2) { Txt(T("mEstimate"), 13, C.muted); Txt(money(R.budget), 16, bold: true, align: .trailing) }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6).fill(C.field)
                    RoundedRectangle(cornerRadius: 6).fill(part > 1 ? C.warn : C.ok).frame(width: g.size.width * CGFloat(min(1, max(0, part))))
                }
            }.frame(height: 12).padding(.vertical, 8)
            Stat(left >= 0 ? T("fcLeft") : T("fcOver"), money(abs(left)))
            Divider1()
            Stat(T("fcForecast"), money(R.forecast), accent: true, big: true)
            if R.spent > 0 && R.budget > 0 {
                Txt((d > 0 ? "⚠️ " + T("fcOver") : "✓ " + T("fcUnder")) + ": " + money(abs(d)), 14, d > 0 ? C.warn : C.ok, bold: true)
            }
            Hint(T("fcForecastH"))
        }
    }
}

struct FactRow: View {
    let r: FRow; let open: Bool; let toggle: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider1()
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Txt((r.inPlan && r.rest == 0 ? "✓ " : "") + r.label, 14, r.over ? C.warn : C.text)
                    if r.inPlan { Txt("\(T("fcPlan")): \(qfmt(r.plan)) \(r.unit)" + (r.price > 0 ? " · " + money(r.planSum) : ""), 12, C.muted) }
                    else { Txt(T("fcNotIn"), 12, C.warn) }
                    if r.bought > 0 { Txt("\(T("fcFact")): \(qfmt(r.bought)) \(r.unit) · \(money(r.spent))", 12, r.over ? C.warn : C.ok) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if r.rest > 0 { Txt("\(qfmt(r.rest)) \(r.unit)", 13, bold: true, align: .trailing) }
                Txt(open ? "▴" : "▾", 14, C.muted)
            }.padding(.vertical, 8).contentShape(Rectangle()).onTapGesture(perform: toggle)
            if open { BuyForm(r: r) }
        }
    }
}
struct BuyForm: View {
    let r: FRow
    @State private var qty = ""; @State private var sum = ""; @State private var own = false; @State private var date = localToday()
    private func auto() -> String { if let q = parseNum(qty), q > 0, r.price > 0 { return fmt(q * r.price) }; return "" }
    private func fill() { qty = r.rest > 0 ? fmt(r.rest) : ""; own = false; sum = auto() }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                LField(label: T("prQty") + ", " + r.unit, text: Binding(get: { qty }, set: { qty = $0; if !own { sum = auto() } }))
                LField(label: T("fcSum") + ", " + St.cur, text: Binding(get: { sum }, set: { sum = $0; own = true }))
            }
            DateIn(label: T("fcDate"), date: $date)
            OBtn("✓ " + T("fcBuy"), full: true) {
                guard let q = parseNum(qty), q > 0, let s = parseNum(sum), s >= 0 else { toast(T("fcBad")); return }
                hideKb(); factBuy(r, q, s, date); upd()
            }
            if r.inPlan { Chips { Check(T("fcDone"), r.done) { factSetDone(r.id, $0) } } }
        }.padding(10).background(C.bg.opacity(0.5)).cornerRadius(12).padding(.bottom, 8)
            .onAppear(perform: fill).onChange(of: r.bought) { _ in fill() }.onChange(of: r.done) { _ in fill() }
    }
}
/// Работы, доставка и прочее
struct SpendForm: View {
    @State private var type = "work"; @State private var what = ""; @State private var sum = ""; @State private var date = localToday()
    var body: some View {
        Sec(T("fcOther")) {
            Chips {
                FChip(L(workWord()), type == "work") { type = "work" }
                FChip(T("eLogiS"), type == "deliv") { type = "deliv" }
                FChip(T("fcMisc"), type == "misc") { type = "misc" }
            }
            HStack(spacing: 8) { LField(label: T("fcWhat"), text: $what, number: false); LField(label: T("fcSum") + ", " + St.cur, text: $sum).frame(width: 130) }
            DateIn(label: T("fcDate"), date: $date)
            OBtn("＋ " + T("fcAdd"), full: true) {
                guard let s = parseNum(sum), s > 0 else { toast(T("fcBad")); return }
                hideKb(); factSpend(type, String(what.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)), s, date); what = ""; sum = ""; upd()
            }
        }
    }
}
