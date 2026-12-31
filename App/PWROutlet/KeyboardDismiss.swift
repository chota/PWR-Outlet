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

/// One keyboard toolbar on the NavigationStack that holds the fields.
/// When a number pad is focused, the visible fallback Done bar is the only
/// Done button so the UI test never sees two.
struct KeyboardDoneToolbar<Focus: Hashable>: ViewModifier {
    var focused: FocusState<Focus?>.Binding
    var fallbackWhenNumberPadFocused: Bool

    func body(content: Content) -> some View {
        content
            .toolbar {
                if !fallbackWhenNumberPadFocused {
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
            .safeAreaInset(edge: .bottom) {
                if fallbackWhenNumberPadFocused {
                    HStack {
                        Spacer()
                        Button("Done") {
                            focused.wrappedValue = nil
                            KeyboardDismiss.resign()
                        }
                        .accessibilityIdentifier("Done")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.bar)
                }
            }
    }
}

extension View {
    func keyboardDoneToolbar<Focus: Hashable>(
        _ focused: FocusState<Focus?>.Binding,
        fallbackWhenNumberPadFocused: Bool = false
    ) -> some View {
        modifier(
            KeyboardDoneToolbar(
                focused: focused,
                fallbackWhenNumberPadFocused: fallbackWhenNumberPadFocused
            )
        )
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
