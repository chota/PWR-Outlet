import SwiftUI

struct PWRScreen: View {
    @ObservedObject var model: FieldTestModel

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.pwrStatus)
                    .font(.headline)
                    .padding(.horizontal)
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
                    .frame(maxHeight: 180)
                }
                PWRWebView(webView: model.web.webView)
                HStack {
                    Button("Read Sales") {
                        model.readPWR()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.readingPWR)
                    Spacer()
                    Button("Sign out") {
                        model.signOutPWR()
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
            }
            .navigationTitle("PWR")
        }
    }
}
