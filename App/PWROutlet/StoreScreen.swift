import SwiftUI

struct StoreScreen: View {
    @ObservedObject var model: FieldTestModel

    var body: some View {
        NavigationStack {
            Form {
                Section("Store") {
                    Text(model.storeStatus)
                        .font(.headline)
                    if !model.storeDetail.isEmpty {
                        Text(model.storeDetail)
                    }
                    Button("Find store") {
                        model.findStore()
                    }
                }
                Section("Override") {
                    TextField("Store number", text: $model.overrideText)
                        .keyboardType(.numberPad)
                    Button("Use this store") {
                        model.applyOverride()
                    }
                    Button("Clear override") {
                        model.clearOverride()
                    }
                }
            }
            .navigationTitle("Store")
        }
    }
}
