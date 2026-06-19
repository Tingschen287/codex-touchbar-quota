import AppKit

enum QuotaTouchBarLayout {
    static let width: CGFloat = 520
    static let height: CGFloat = 30
    static let verticalPadding: CGFloat = 2
    static let horizontalPadding: CGFloat = 8
    static let rowSpacing: CGFloat = 2
    static let rowHeight: CGFloat = 12
    static let segmentHeight: CGFloat = 7
}

final class QuotaTouchBarView: NSView {
    private let stack = NSStackView()
    private var snapshot: QuotaSnapshot?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        build()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        build()
    }

    func update(snapshot: QuotaSnapshot?) {
        self.snapshot = snapshot
        render()
    }

    private func build() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.14, alpha: 1).cgColor
        layer?.cornerRadius = 5

        stack.orientation = .vertical
        stack.spacing = QuotaTouchBarLayout.rowSpacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: QuotaTouchBarLayout.horizontalPadding),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -QuotaTouchBarLayout.horizontalPadding),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: QuotaTouchBarLayout.verticalPadding),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -QuotaTouchBarLayout.verticalPadding),
            widthAnchor.constraint(equalToConstant: QuotaTouchBarLayout.width),
            heightAnchor.constraint(equalToConstant: QuotaTouchBarLayout.height)
        ])

        render()
    }

    private func render() {
        stack.arrangedSubviews.forEach { view in
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        guard let snapshot else {
            let label = NSTextField(labelWithString: "Codex 额度不可用")
            label.textColor = .secondaryLabelColor
            label.font = NSFont.systemFont(ofSize: 10, weight: .medium)
            stack.addArrangedSubview(label)
            return
        }

        stack.addArrangedSubview(row(snapshot.fiveHour))
        stack.addArrangedSubview(row(snapshot.weekly))
    }

    private func row(_ quota: QuotaWindow) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.heightAnchor.constraint(equalToConstant: QuotaTouchBarLayout.rowHeight).isActive = true

        let title = NSTextField(labelWithString: quota.label)
        title.textColor = .white
        title.font = NSFont.systemFont(ofSize: 9, weight: .semibold)
        title.widthAnchor.constraint(equalToConstant: 48).isActive = true

        let segments = segmentedBar(quota)
        let detail = NSTextField(labelWithString: "\(quota.remainingPercent)% · \(quota.resetLabel)")
        detail.textColor = NSColor(calibratedWhite: 0.82, alpha: 1)
        detail.font = NSFont.systemFont(ofSize: 9, weight: .regular)
        detail.alignment = .right
        detail.widthAnchor.constraint(equalToConstant: 84).isActive = true

        row.addArrangedSubview(title)
        row.addArrangedSubview(segments)
        row.addArrangedSubview(detail)
        return row
    }

    private func segmentedBar(_ quota: QuotaWindow) -> NSView {
        let bar = NSStackView()
        bar.orientation = .horizontal
        bar.spacing = 2
        bar.distribution = .fillEqually
        bar.heightAnchor.constraint(equalToConstant: QuotaTouchBarLayout.segmentHeight).isActive = true
        let filled = quota.filledSegments(total: 10)
        for index in 0..<10 {
            let segment = NSView()
            segment.wantsLayer = true
            segment.layer?.cornerRadius = 2
            segment.layer?.backgroundColor = index < filled
                ? quota.colorState.color.cgColor
                : NSColor(calibratedRed: 0.22, green: 0.25, blue: 0.32, alpha: 1).cgColor
            bar.addArrangedSubview(segment)
        }
        return bar
    }
}
