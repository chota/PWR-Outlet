import SwiftUI
import OutletCore

struct SettingsScreen: View {
    @ObservedObject var model: FieldTestModel
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case username
        case password
        case goal(String)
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
                Section("MBR Goals") {
                    Text(model.mbrGoals.footerLine)
                    Text("These goals apply to every store.")
                    ForEach(0..<7, id: \.self) { index in
                        VStack(alignment: .leading) {
                            Text(MBRGoalsTable.weekdayNames[index])
                                .font(.headline)
                            goalField("Sales", id: "sales-\(index)", value: model.mbrGoals.days[index].sales) { model.mbrGoals.days[index].sales = $0 }
                            goalField("Load min", id: "load-\(index)", value: model.mbrGoals.days[index].loadMinutes) { model.mbrGoals.days[index].loadMinutes = $0 }
                            goalField("eADT min", id: "eadt-\(index)", value: model.mbrGoals.days[index].eadtMinutes) { model.mbrGoals.days[index].eadtMinutes = $0 }
                            goalField("Extremes %", id: "ext-\(index)", value: model.mbrGoals.days[index].extremesPct) { model.mbrGoals.days[index].extremesPct = $0 }
                        }
                    }
                    goalField("Food variance %", id: "food", value: model.mbrGoals.foodVariancePct) { model.mbrGoals.foodVariancePct = $0 }
                    goalField("SPLH", id: "splh", value: model.mbrGoals.splh) { model.mbrGoals.splh = $0 }
                    goalField("Week sales", id: "week-sales", value: model.mbrGoals.weekSales) { model.mbrGoals.weekSales = $0 }
                    Button("Save MBR Goals") {
                        model.saveMBRGoals(model.mbrGoals)
                    }
                    .accessibilityIdentifier("save-mbr-goals")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .dismissesKeyboardOnOutsideTap($focusedField)
            .navigationTitle("Settings")
        }
        .keyboardDoneToolbar($focusedField, fallbackWhenNumberPadFocused: numberPadFocused)
    }

    private var numberPadFocused: Bool {
        if case .goal = focusedField { return true }
        return false
    }

    private func goalField(_ title: String, id: String, value: Double?, set: @escaping (Double?) -> Void) -> some View {
        HStack {
            Text(title)
            TextField(title, text: Binding(
                get: { value.map { String($0) } ?? "" },
                set: { text in
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    set(trimmed.isEmpty ? nil : Double(trimmed))
                }
            ))
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .focused($focusedField, equals: .goal(id))
            .accessibilityIdentifier("mbr-goal-\(id)")
        }
    }
}
