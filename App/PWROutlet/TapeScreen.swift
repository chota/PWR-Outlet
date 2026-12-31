import SwiftUI
import OutletCore

struct TapeScreen: View {
    @ObservedObject var model: FieldTestModel
    @State private var selected: TapeEntry?
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if model.tapeEntries.isEmpty {
                            Text("Nothing on the tape yet. Print stats, a test print, or a lab pattern. Tape only works with no printer.")
                                .foregroundStyle(.secondary)
                                .padding()
                        }
                        ForEach(model.tapeEntries) { entry in
                            Button {
                                selected = entry
                            } label: {
                                TapeStripEntry(entry: entry)
                            }
                            .buttonStyle(.plain)
                            .id(entry.id)
                            .accessibilityIdentifier("tape-entry-\(entry.id)")
                        }
                    }
                    .padding(.vertical, 8)
                }
                .background(Color(white: 0.93))
                .onChange(of: model.tapeEntries.count) { _, _ in
                    if let last = model.tapeEntries.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
            .navigationTitle("Tape")
            .accessibilityIdentifier("toolkit.tape")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear tape") { confirmClear = true }
                        .accessibilityIdentifier("tape-clear")
                        .disabled(model.tapeEntries.isEmpty)
                }
            }
            .confirmationDialog("Clear the tape?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear tape", role: .destructive) { model.clearTape() }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(item: $selected) { entry in
                TapeDetailView(entry: entry, model: model)
            }
        }
    }
}

private struct TapeStripEntry: View {
    let entry: TapeEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(entry.clockLabel)  \(entry.printerLabel)  \(entry.widthDots) dots  \(entry.statusLabel)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
            if let image = TapeImage.cgImage(entry) {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .background(Color.white)
                    .padding(.horizontal, 12)
            }
            Rectangle()
                .fill(Color(white: 0.75))
                .frame(height: 1)
                .padding(.top, 8)
        }
        .padding(.bottom, 8)
        .background(Color(white: 0.97))
    }
}

private struct TapeDetailView: View {
    let entry: TapeEntry
    @ObservedObject var model: FieldTestModel
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var shareURL: URL?
    @State private var attachAfterDismiss = false

    var body: some View {
        NavigationStack {
            ScrollView([.horizontal, .vertical]) {
                if let image = TapeImage.cgImage(entry) {
                    Image(decorative: image, scale: 1)
                        .interpolation(.none)
                        .frame(
                            width: CGFloat(entry.widthDots) * scale,
                            height: CGFloat(entry.height) * scale
                        )
                        .background(Color.white)
                }
            }
            .background(Color(white: 0.93))
            .gesture(
                MagnificationGesture()
                    .onChanged { value in
                        scale = min(8, max(0.25, value))
                    }
            )
            .navigationTitle(entry.statusLabel)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Share PNG") {
                        shareURL = TapeImage.pngURL(entry)
                    }
                    .accessibilityIdentifier("tape-share-png")
                }
                ToolbarItem(placement: .bottomBar) {
                    Button("Attach to report") {
                        attachAfterDismiss = true
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: Binding(
                get: { shareURL != nil },
                set: { if !$0 { shareURL = nil } }
            )) {
                if let shareURL {
                    ShareSheet(url: shareURL)
                }
            }
            .onDisappear {
                if attachAfterDismiss {
                    attachAfterDismiss = false
                    model.attachTapeToReport(entry)
                }
            }
        }
    }
}
