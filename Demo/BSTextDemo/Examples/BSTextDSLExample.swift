//
//  BSTextDSLExample.swift
//  BSTextDemo
//
//  Demonstrates the modern `.bs` namespace, `@BSTextBuilder` DSL, unified attachments,
//  expandable truncation, and social entity parsing.
//

import UIKit
import BSText

class BSTextDSLExample: UIViewController {

    private let label = BSLabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            label.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24)
        ])

        let content = BSAttributedText {
            BSTextAttachment.badge("NEW", fill: .systemBlue, cornerRadius: 4, textColor: .white)
            "  "
            BSTextAttachment.symbol("sparkles", font: .systemFont(ofSize: 16), color: .systemOrange)
            " "
            "BSText Modern DSL".bs
                .font(.boldSystemFont(ofSize: 18))
                .color(.label)
            "\n\n"
            "Write rich text declaratively with a single buffer, value-type borders & shadows, "
            "and tap-ready highlights. Try mentioning ".bs
                .color(.secondaryLabel)
            "@alice".bs
                .color(.systemBlue)
                .onTap(backgroundColor: UIColor.systemBlue.withAlphaComponent(0.12)) { ctx in
                    print("Tapped mention: \(ctx.substring)")
                }
            " or exploring "
            "#BSText".bs
                .color(.systemIndigo)
                .backgroundBorder(.fill(UIColor.systemIndigo.withAlphaComponent(0.1), cornerRadius: 4))
            ". Long posts can also collapse and expand automatically with a single config call."
        }
        .font(.systemFont(ofSize: 15))
        .lineSpacing(6)
        .build()

        label.bs.setExpandable(
            .expandable(lines: 3, more: "展开", less: "收起", color: .systemBlue),
            text: content
        ) { [weak self] isExpanded in
            print("Expanded: \(isExpanded)")
            self?.view.setNeedsLayout()
        }

        let entityParser = BSTextEntityParser(options: .social) { match, _ in
            print("Entity tapped [\(match.kind.rawValue)]: \(match.value)")
        }
        label.bs.applyParser(entityParser)
    }
}
