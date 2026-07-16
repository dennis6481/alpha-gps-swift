import SwiftUI

struct LogsScreen: View {
    let lines: [String]
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Button("Clear Logs", action: onClear)
                .buttonStyle(.bordered)

            if lines.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No Logs Yet")
                        .font(.headline)
                    Text("Runtime logs from the native iOS Bluetooth stack will appear here.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(lines.joined(separator: "\n\n"))
                        .textSelection(.enabled)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                }
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .padding(16)
        .navigationTitle("Logs")
    }
}

#Preview("Sample log") {
    NavigationStack {
        LogsScreen(
            lines: [
                "INFO  Bluetooth scan started",
                "INFO  Connected to Sony ILCE-7M4",
                "DEBUG Location packet sent"
            ],
            onClear: {}
        )
    }
}

#Preview("Empty log") {
    NavigationStack {
        LogsScreen(lines: [], onClear: {})
    }
}
