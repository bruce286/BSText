import SwiftUI
import UIKit
import BSText

/// SwiftUI wrapper around `BSText.BSTextView` supporting `@Binding` two-way sync,
/// value-diffed updates, placeholder, parser, and change callbacks.
@available(iOS 13.0, *)
public struct BSTextViewWrapper: UIViewRepresentable {

    private enum Mode {
        case readOnlyAttributed(NSAttributedString)
        case readOnlyPlain(String)
        case boundPlain(Binding<String>)
        case boundAttributed(Binding<NSAttributedString>)
    }

    private let mode: Mode
    private var font: UIFont?
    private var textColor: UIColor?
    private var textAlignment: NSTextAlignment = .natural
    private var placeholderText: String?
    private var placeholderTextColor: UIColor?
    private var isEditable: Bool = true
    private var isScrollEnabled: Bool = true
    private var parser: BSTextParsing?
    private var onTextChange: ((String) -> Void)?

    public init(
        attributedText: NSAttributedString? = nil,
        text: String? = nil,
        font: UIFont? = nil,
        textColor: UIColor? = nil,
        textAlignment: NSTextAlignment = .natural
    ) {
        if let attributedText = attributedText {
            self.mode = .readOnlyAttributed(attributedText)
        } else {
            self.mode = .readOnlyPlain(text ?? "")
        }
        self.font = font
        self.textColor = textColor
        self.textAlignment = textAlignment
    }

    public init(text: Binding<String>) {
        self.mode = .boundPlain(text)
    }

    public init(attributedText: Binding<NSAttributedString>) {
        self.mode = .boundAttributed(attributedText)
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeUIView(context: Context) -> BSText.BSTextView {
        let textView = BSText.BSTextView()
        textView.delegate = context.coordinator
        configure(textView, coordinator: context.coordinator, force: true)
        return textView
    }

    public func updateUIView(_ uiView: BSText.BSTextView, context: Context) {
        context.coordinator.parent = self
        configure(uiView, coordinator: context.coordinator, force: false)
    }

    private func configure(_ textView: BSText.BSTextView, coordinator: Coordinator, force: Bool) {
        if force || textView.isEditable != isEditable {
            textView.isEditable = isEditable
        }
        if force || textView.isScrollEnabled != isScrollEnabled {
            textView.isScrollEnabled = isScrollEnabled
        }
        if let font = font, force || textView.font != font {
            textView.font = font
        }
        if let textColor = textColor, force || textView.textColor != textColor {
            textView.textColor = textColor
        }
        if force || textView.textAlignment != textAlignment {
            textView.textAlignment = textAlignment
        }
        if force || textView.placeholderText != placeholderText {
            textView.placeholderText = placeholderText
        }
        if let placeholderTextColor = placeholderTextColor, force || textView.placeholderTextColor != placeholderTextColor {
            textView.placeholderTextColor = placeholderTextColor
        }
        if let parser = parser {
            if !(textView.textParser is BSTextParserBridge) || (textView.textParser as? BSTextParserBridge)?.parser !== parser {
                textView.textParser = BSTextParserBridge(parser)
            }
        } else if textView.textParser is BSTextParserBridge {
            textView.textParser = nil
        }

        guard !coordinator.isUpdatingFromUIKit else { return }

        switch mode {
        case .readOnlyAttributed(let attr):
            if force || !(textView.attributedText?.isEqual(to: attr) ?? false) {
                textView.attributedText = attr
            }
        case .readOnlyPlain(let str):
            if force || textView.text != str {
                textView.text = str
            }
        case .boundPlain(let binding):
            if force || textView.text != binding.wrappedValue {
                if force {
                    textView.text = binding.wrappedValue
                } else {
                    let selected = textView.selectedRange
                    let newValue = binding.wrappedValue
                    textView.performIncrementalEdit(selectedRange: selected) { mutable in
                        mutable.replaceCharacters(in: NSRange(location: 0, length: mutable.length), with: newValue)
                    }
                }
            }
        case .boundAttributed(let binding):
            let desired = binding.wrappedValue
            if force || !(textView.attributedText?.isEqual(to: desired) ?? false) {
                if force {
                    textView.attributedText = desired
                } else {
                    let selected = textView.selectedRange
                    textView.performIncrementalEdit(selectedRange: selected) { mutable in
                        mutable.setAttributedString(desired)
                    }
                }
            }
        }
    }

    @MainActor
    public final class Coordinator: NSObject, TextViewDelegate {
        var parent: BSTextViewWrapper
        var isUpdatingFromUIKit = false

        init(parent: BSTextViewWrapper) {
            self.parent = parent
        }

        public func textViewDidChange(_ textView: BSText.BSTextView) {
            isUpdatingFromUIKit = true
            defer { isUpdatingFromUIKit = false }

            switch parent.mode {
            case .boundPlain(let binding):
                let newValue = textView.text
                if binding.wrappedValue != newValue {
                    binding.wrappedValue = newValue
                }
            case .boundAttributed(let binding):
                let newValue = textView.attributedText ?? NSAttributedString()
                if !binding.wrappedValue.isEqual(to: newValue) {
                    binding.wrappedValue = newValue
                }
            default:
                break
            }
            parent.onTextChange?(textView.text)
        }
    }
}

// MARK: - SwiftUI Chainable Modifiers

@available(iOS 13.0, *)
public extension BSTextViewWrapper {
    func font(_ font: UIFont) -> BSTextViewWrapper {
        var copy = self
        copy.font = font
        return copy
    }

    func textColor(_ color: UIColor) -> BSTextViewWrapper {
        var copy = self
        copy.textColor = color
        return copy
    }

    func textAlignment(_ alignment: NSTextAlignment) -> BSTextViewWrapper {
        var copy = self
        copy.textAlignment = alignment
        return copy
    }

    func placeholder(_ text: String?, color: UIColor? = nil) -> BSTextViewWrapper {
        var copy = self
        copy.placeholderText = text
        copy.placeholderTextColor = color
        return copy
    }

    func isEditable(_ editable: Bool) -> BSTextViewWrapper {
        var copy = self
        copy.isEditable = editable
        return copy
    }

    func isScrollEnabled(_ enabled: Bool) -> BSTextViewWrapper {
        var copy = self
        copy.isScrollEnabled = enabled
        return copy
    }

    func parser(_ parser: BSTextParsing?) -> BSTextViewWrapper {
        var copy = self
        copy.parser = parser
        return copy
    }

    func onTextChange(_ action: @escaping (String) -> Void) -> BSTextViewWrapper {
        var copy = self
        copy.onTextChange = action
        return copy
    }
}
