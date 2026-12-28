import SwiftUI

@main
struct BuilderApp: App {
    init() {
        Store.initApp()
        #if DEBUG
        if Shots.screen != nil { Shots.setup(); return }
        #endif
        Premium.initApp()
    }
    var body: some Scene { WindowGroup { Root().onAppear {
        #if DEBUG
        if Shots.screen != nil { return }
        #endif
        AdManager.initialize()
    } } }
}

#if DEBUG
/// Снимки экранов в симуляторе (CI). В сборку для App Store не входит.
enum Shots {
    static let env = ProcessInfo.processInfo.environment
    static let screen = env["BUILDER_SHOT"]
    static let open = env["BUILDER_OPEN"] == "1"
    static func setup() {
        St.lang = env["BUILDER_LANG"] ?? "en"; Store.loadLang(); St.cur = "USD"
        if screen == "start" { precondition(Store.isBlank()); UI.screen = "start"; return }
        if Store.isBlank() { let n = Store.list().count; Store.newFromTpl(TPL()[13]); precondition(Store.list().count == n, "template must replace the blank project") }
        St.project["fact"] = nil
        let R0 = factCalc(estimate()); var d = plusDays(localToday(), -20)
        for (i, r) in R0.rows.prefix(9).enumerated() where i % 3 != 2 { factBuy(r, i % 2 == 0 ? r.plan : rnd(r.plan / 2, 0) + 1, rnd(r.planSum * (i == 3 ? 1.3 : i % 2 == 0 ? 0.97 : 0.55), 2), d); d = plusDays(d, 2) }
        factSpend("work", St.lang == "ru" ? "Бригада, фундамент" : "Crew, foundation", 1200, d); factSpend("deliv", "", 180, plusDays(d, 1))
        let E = estimate(), R = factCalc(E)
        precondition(abs(factLog().reduce(0) { $0 + $1.n("sum") } - R.spent) < 0.01); precondition(t("fcTitle") != "fcTitle")
        // смена валюты туда и обратно не меняет траты заметно
        let sp = R.spent; St.cur = "EUR"; syncCur(St.project); St.cur = "USD"; syncCur(St.project); precondition(abs(factCalc(estimate()).spent - sp) < 0.5)
        St.lang = "uzc"; precondition(t("qsTplH").contains("{n}")); St.lang = env["BUILDER_LANG"] ?? "en"
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try! estimateXlsx(E, L).write(to: dir.appendingPathComponent("estimate.xlsx")); try! factXlsx(E, R, L).write(to: dir.appendingPathComponent("plan-fact.xlsx"))
        try! shoppingText(projName(), R).write(to: dir.appendingPathComponent("shopping.txt"), atomically: true, encoding: .utf8)
        Store.save(); UI.screen = screen!
    }
}
#endif
