import SwiftUI
import OutletCore

struct PWRScreen: View {
    @ObservedObject var model: FieldTestModel

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.pwrStatus)
                    .font(.headline)
                    .padding(.horizontal)
                Text(model.pwrPath.isEmpty ? model.web.currentPathForToolbar() : model.pwrPath)
                    .font(.caption)
                    .padding(.horizontal)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        Button("Back") { model.web.goBack() }
                        Button("Reload") {
                            Task {
                                _ = try? await PWRActionQueue.shared.perform {
                                    await MainActor.run { model.web.reloadPage() }
                                    return "ok"
                                }
                            }
                        }
                        Button(model.desktopLayout ? "Mobile layout" : "Desktop layout") {
                            model.desktopLayout.toggle()
                            model.web.desktopLayout = model.desktopLayout
                            model.web.applyLayout()
                        }
                        Button("Zoom +") {
                            model.pageZoom = min(2.0, model.pageZoom + 0.1)
                            model.web.pageZoom = model.pageZoom
                            model.web.webView.pageZoom = model.pageZoom
                        }
                        Button("Zoom -") {
                            model.pageZoom = max(0.5, model.pageZoom - 0.1)
                            model.web.pageZoom = model.pageZoom
                            model.web.webView.pageZoom = model.pageZoom
                        }
                        Button("Show what the reader sees") { model.showReaderSees() }
                    }
                    .padding(.horizontal)
                }
                if !model.readerSeesLines.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(model.readerSeesLines, id: \.self) { line in
                                Text(line).font(.caption)
                            }
                        }
                        .padding(.horizontal)
                    }
                    .frame(maxHeight: 140)
                }
                if !model.salesLines.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(model.salesLines, id: \.self) { line in
                                Text(line)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                    }
                    .frame(maxHeight: 140)
                }
                PWRWebView(webView: model.web.webView)
                HStack {
                    Button("Read Sales") { model.readPWR() }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.readingPWR)
                    Spacer()
                    Button("Sign out") { model.signOutPWR() }
                        .buttonStyle(.bordered)
                }
                .padding(.horizontal)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        Button("Session") { model.refreshPWRKit() }
                        Button("Clear PWR session") { model.clearPWRSession() }
                        Button("Copy URL") { model.copyPWRURL() }
                        Button("Snapshot page") { model.snapshotPage() }
                    }
                    .padding(.horizontal)
                }
                Text("Sign-in: \(model.signInState)")
                    .font(.caption)
                    .padding(.horizontal)
                ForEach(model.cookieLines, id: \.self) { line in
                    Text(line).font(.caption2).padding(.horizontal)
                }
                if !model.kitMessage.isEmpty {
                    Text(model.kitMessage).font(.caption).padding(.horizontal)
                }
            }
            .navigationTitle("PWR")
            .accessibilityIdentifier("toolkit.pwr")
            .onAppear { model.refreshPWRKit() }
        }
    }
}
