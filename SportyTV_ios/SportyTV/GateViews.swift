import SwiftUI

struct GateView: View {
    let icon: String
    let title: String
    let text: String
    var linkText: String? = nil
    var linkUrl: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundColor(Color(red: 0.72, green: 0.94, blue: 0.25))
            Text(title).font(.title2).bold()
            if !text.isEmpty {
                Text(text)
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            if let linkText = linkText, let linkUrl = linkUrl, let url = URL(string: linkUrl) {
                Link(destination: url) {
                    Text(linkText)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color(red: 0.72, green: 0.94, blue: 0.25))
                        .foregroundColor(.black)
                        .cornerRadius(10)
                }
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.05, green: 0.08, blue: 0.07).ignoresSafeArea())
    }
}

struct UpdateGateView: View {
    @EnvironmentObject var store: AppStore

    private var urlText: String? {
        let u = store.config?.updateUrl ?? ""
        return u.isEmpty ? nil : u
    }

    var body: some View {
        GateView(
            icon: "arrow.down.circle.fill",
            title: "لازم تحديث",
            text: "صدر إصدار جديد من التطبيق. حدّثه وتابع.",
            linkText: "تحديث الآن",
            linkUrl: urlText
        )
    }
}
