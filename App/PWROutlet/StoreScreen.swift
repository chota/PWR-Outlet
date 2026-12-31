import SwiftUI

struct StoreScreen: View {
    @ObservedObject var model: FieldTestModel
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case storeNumber
    }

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
                        focusedField = nil
                        model.findStore()
                    }
                }
                Section("Override") {
                    TextField("Store number", text: $model.overrideText)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .storeNumber)
                        .accessibilityIdentifier("store-number")
                    Button("Use this store") {
                        focusedField = nil
                        model.applyOverride()
                    }
                    Button("Clear override") {
                        focusedField = nil
                        model.clearOverride()
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .dismissesKeyboardOnOutsideTap($focusedField)
            .keyboardDoneToolbar($focusedField)
            .navigationTitle("Store")
        }
    }
}
