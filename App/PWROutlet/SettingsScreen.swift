import SwiftUI
import OutletCore

struct SettingsScreen: View {
    @ObservedObject var model: FieldTestModel
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case username
        case password
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("PWR login") {
                    TextField("Username", text: $model.usernameText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .username)
                        .accessibilityIdentifier("pwr-username")
                    SecureField("Password", text: $model.passwordText)
                        .focused($focusedField, equals: .password)
                        .accessibilityIdentifier("pwr-password")
                    Button("Sign in") {
                        focusedField = nil
                        model.signInPWR()
                    }
                    .disabled(model.signingIn)
                    .accessibilityIdentifier("settings-pwr-sign-in")
                    if model.signingIn {
                        ProgressView()
                            .accessibilityIdentifier("settings-pwr-sign-in-progress")
                    }
                    Text(model.pwrStatus)
                        .accessibilityIdentifier("settings-pwr-sign-in-status")
                    if model.canTryAgain {
                        Button("Try again") {
                            model.tryAgainPWR()
                        }
                    }
                    Button("Forget PWR login") {
                        model.forgetPWRLogin()
                    }
                    Button("Sign out") {
                        model.signOutPWR()
                    }
                }
                Section("Wait between PWR actions") {
                    Picker("Wait", selection: $model.waitSetting) {
                        ForEach(PWRWaitSetting.allCases, id: \.self) { setting in
                            Text(setting.title).tag(setting)
                        }
                    }
                    .onChange(of: model.waitSetting) { _, setting in
                        model.applyWaitSetting(setting)
                    }
                }
                Section("Location") {
                    Toggle("Suggest store from location", isOn: Binding(
                        get: { model.suggestStoreFromLocation },
                        set: { model.setSuggestStoreFromLocation($0) }
                    ))
                    .accessibilityIdentifier("suggest-store-from-location")
                }
                Section("Stores this login can see") {
                    if model.accessibleStores.isEmpty {
                        Text("No store list yet.")
                    } else {
                        ForEach(model.accessibleStores, id: \.self) { store in
                            Text(store)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .dismissesKeyboardOnOutsideTap($focusedField)
            .navigationTitle("Settings")
            .keyboardDoneToolbar($focusedField)
        }
    }
}
