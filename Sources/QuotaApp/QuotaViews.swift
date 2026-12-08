import SwiftUI
import QuotaCore

enum QuotaStyle {
    static func color(_ id: String) -> Color {
        if id == "agy" { return .purple }
        if id.hasPrefix("api:") { return .blue }
        if id == "codex" { return .green }
        return .orange
    }
    static func icon(_ id: String) -> String {
        if id.hasPrefix("api:") { return "curlybraces" }
        return id == "agy" ? "a.circle" : id == "codex" ? "terminal" : "asterisk"
    }
    static func percent(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) + "%" }
}

struct RemainingBar: View {
    let value: Double
    let color: Color
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.12))
                Capsule().fill(color).frame(width: geometry.size.width * max(0, min(1, value / 100)))
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

struct QuotaWindowRow: View {
    let window: QuotaWindow
    let color: Color
    var compact = false
    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(window.label).foregroundStyle(.secondary)
                if compact, let reset = window.resetsAt {
                    Text(reset.formatted(.dateTime.month().day().hour().minute())).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Text("残り " + QuotaStyle.percent(window.remainingPercent)).fontWeight(.semibold).monospacedDigit()
            }
            RemainingBar(value: window.remainingPercent, color: color)
            if !compact {
                HStack {
                    if let used = window.used, let limit = window.limit {
                        Text("\(Int(used)) / \(Int(limit)) 回使用")
                    }
                    Spacer(minLength: 0)
                    if let reset = window.resetsAt {
                        if reset > Date() {
                            Text("リセット \(reset.formatted(.dateTime.month().day().hour().minute()))")
                        } else { Text("リセット時刻経過・更新待ち") }
                    }
                }.font(.caption).foregroundStyle(.secondary)
            }
        }
        .font(compact ? .caption : .subheadline)
        .accessibilityElement(children: .combine)
    }
}
