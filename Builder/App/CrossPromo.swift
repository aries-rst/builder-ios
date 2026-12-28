import SwiftUI

struct PromoApp { let pkg: String; let emoji: String; let names: [String]; func name() -> String { tr3(Arr(names.map { $0 as Any })) } }
enum CrossPromo {
    static let SITE = "https://arestilabs.com"
    static let PRIVACY = "https://arestilabs.com/privacy"
    static let all: [PromoApp] = [
        PromoApp(pkg: SITE, emoji: "🌐", names: ["arestilabs.com", "arestilabs.com", "arestilabs.com"])
    ]
    static func open(_ link: String) { if let u = URL(string: link) { UIApplication.shared.open(u) } }
}
struct CrossPromoRow: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Txt(T("morePromo"), 13, C.muted, bold: true).padding(.leading, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(CrossPromo.all, id: \.pkg) { a in
                    Txt("\(a.emoji) \(a.name())", 13).padding(.horizontal, 12).padding(.vertical, 8).background(C.card).cornerRadius(16).onTapGesture { CrossPromo.open(a.pkg) } } }.padding(.horizontal, 12)
            }
        }.padding(.top, 8)
    }
}
