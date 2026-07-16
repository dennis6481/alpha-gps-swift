//
//  LogsScreen.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import SwiftUI

struct LogsScreen: View {
    let lines: [String]
    let onClear: () -> Void

    var body: some View {
        Group {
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
                .padding(24)
            } else {
                LogScrollView(lines: lines)
                    .padding(16)
            }
        }
        .navigationTitle("Logs")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Clear", action: onClear)
                    .disabled(lines.isEmpty)
            }
        }
    }
}

private struct LogScrollView: View {
    let lines: [String]

    private var logText: String {
        lines.joined(separator: "\n\n")
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Text(logText)
                    .textSelection(.enabled)
                    .font(.system(.footnote, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)

                Color.clear
                    .frame(height: 1)
                    .id("log-bottom")
            }
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
            .onAppear {
                proxy.scrollTo("log-bottom", anchor: .bottom)
            }
            .onChange(of: lines.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("log-bottom", anchor: .bottom)
                }
            }
        }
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
