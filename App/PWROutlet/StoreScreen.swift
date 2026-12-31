import SwiftUI

struct StoreScreen: View {
    @ObservedObject var model: FieldTestModel
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case username
        case password
    }

    var body: some View {
        NavigationStack {
            Form {
                if !model.pwrSignedIn {
                    Section("PWR sign-in") {
                        TextField("Username", text: $model.usernameText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focusedField, equals: .username)
                            .accessibilityIdentifier("store-pwr-username")
                        SecureField("Password", text: $model.passwordText)
                            .focused($focusedField, equals: .password)
                            .accessibilityIdentifier("store-pwr-password")
                        Button("Sign in") {
                            focusedField = nil
                            KeyboardDismiss.resign()
                            model.signInPWR()
                        }
                        .disabled(model.signingIn)
                        .accessibilityIdentifier("pwr-sign-in")
                        if model.signingIn {
                            ProgressView()
                                .accessibilityIdentifier("pwr-sign-in-progress")
                        }
                        Text(model.pwrStatus)
                            .accessibilityIdentifier("pwr-sign-in-status")
                    }
                } else {
                    Section("Store") {
                        if model.accessibleStores.isEmpty {
                            Text("No store list yet.")
                        } else {
                            Picker("Store", selection: Binding(
                                get: { model.pickedStore ?? "" },
                                set: { model.pickStore($0) }
                            )) {
                                Text("Choose").tag("")
                                ForEach(model.accessibleStores, id: \.self) { store in
                                    Text(store).tag(store)
                                }
                            }
                            .accessibilityIdentifier("store-picker")
                        }
                        Text(model.storeStatus)
                        if !model.storeDetail.isEmpty {
                            Text(model.storeDetail)
                        }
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
                    .disabled(!model.canReadSales)
                    Button("Sign out") {
                        model.signOutPWR()
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Store")
            .keyboardDoneToolbar($focusedField)
        }
    }
}
