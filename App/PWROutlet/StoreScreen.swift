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
                Section("PWR") {
                    Text(model.pwrUserLabel)
                    Text(model.effectiveStoreNumber.map { "Store \($0)" } ?? "No store yet")
                    Text(model.lastReadLabel)
                    Text(model.pwrStatus)
                        .font(.headline)
                    if !model.salesLines.isEmpty {
                        ForEach(model.salesLines, id: \.self) { line in
                            Text(line)
                        }
                    }
                    Button("Read Sales") {
                        model.readPWR()
                    }
                    .disabled(model.readingPWR)
                    Button("Sign out") {
                        model.signOutPWR()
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
            .navigationTitle("Store")
            .keyboardDoneToolbar($focusedField)
        }
    }
}
