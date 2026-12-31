import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum KeyboardDismiss {
    static func resign() {
        #if canImport(UIKit)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif
    }
}

/// Keyboard Done lives on the NavigationStack so SwiftUI installs it as the
/// keyboard accessory. A toolbar on Form alone does not appear above the pad.
struct KeyboardDoneToolbar<Focus: Hashable>: ViewModifier {
    var focused: FocusState<Focus?>.Binding

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        focused.wrappedValue = nil
                        KeyboardDismiss.resign()
                    }
                    .accessibilityIdentifier("keyboard-done")
                }
            }
    }
}

extension View {
    func keyboardDoneToolbar<Focus: Hashable>(_ focused: FocusState<Focus?>.Binding) -> some View {
        modifier(KeyboardDoneToolbar(focused: focused))
    }

    func dismissesKeyboardOnOutsideTap<Focus: Hashable>(_ focused: FocusState<Focus?>.Binding) -> some View {
        simultaneousGesture(
            TapGesture().onEnded {
                focused.wrappedValue = nil
                KeyboardDismiss.resign()
            }
        )
    }
}
