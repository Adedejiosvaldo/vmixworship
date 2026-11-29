import SwiftUI
import AppKit

/// Font, size, bold, alignment and position for slide text, all in view.
struct TextFormatBar: View {
    @Binding var style: SlideTextStyle
    /// Shown as "Use Theme" while this text has its own formatting.
    var onReset: (() -> Void)?
    /// Two lines, for narrow places. Set by the screen, because measuring both layouts
    /// with ViewThatFits is slow.
    var isStacked = false

    var body: some View {
        Group {
            if isStacked {
                VStack(alignment: .leading, spacing: 10) {
                    letters
                    HStack(spacing: 12) { placement; reset }
                }
            } else {
                HStack(spacing: 12) { letters; placement; reset }
            }
        }
        .controlSize(.regular)
    }

    private var letters: some View {
        HStack(spacing: 8) {
            FontPickerButton(fontName: $style.fontName)

            HStack(spacing: 2) {
                Button { style.changeSize(by: -1) } label: { Text("A").font(.system(size: 11, weight: .semibold)) }
                    .disabled(style.sizeScale <= SlideTextStyle.sizeRange.lowerBound)
                    .help("Smaller text")
                    .accessibilityLabel("Smaller text")
                Menu {
                    ForEach([50, 75, 100, 125, 150, 175, 200, 250], id: \.self) { percent in
                        Button("\(percent)%") { style.sizeScale = Double(percent) / 100 }
                    }
                } label: {
                    MenuLegend(title: "\(Int((style.sizeScale * 100).rounded()))%").frame(width: 56)
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Text size. Long text still shrinks to fit the slide.")
                .accessibilityLabel("Text size, \(Int((style.sizeScale * 100).rounded())) percent")
                Button { style.changeSize(by: 1) } label: { Text("A").font(.system(size: 16, weight: .semibold)) }
                    .disabled(style.sizeScale >= SlideTextStyle.sizeRange.upperBound)
                    .help("Larger text")
                    .accessibilityLabel("Larger text")
            }
            .buttonStyle(.themed)

            Button { style.isBold.toggle() } label: { Image(systemName: "bold") }
                .buttonStyle(.themed(style.isBold ? .selected : .normal))
                .help(style.isBold ? "Bold is on" : "Bold is off")
                .accessibilityLabel("Bold")
                .accessibilityValue(style.isBold ? "On" : "Off")
        }
        .fixedSize()
    }

    private var placement: some View {
        HStack(spacing: 8) {
            Picker("Alignment", selection: $style.horizontal) {
                ForEach(SlideTextAlignment.allCases, id: \.self) { option in
                    Image(systemName: option.symbol).accessibilityLabel(option.title).tag(option)
                }
            }
            .help("Align text left, centre or right")
            Picker("Position", selection: $style.vertical) {
                ForEach(SlideTextPosition.allCases, id: \.self) { option in
                    Image(systemName: option.symbol).accessibilityLabel(option.title).tag(option)
                }
            }
            .help("Place text at the top, middle or bottom of the slide")
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }

    @ViewBuilder private var reset: some View {
        if let onReset {
            Button("Use Theme", action: onReset)
                .buttonStyle(.themed)
                .fixedSize()
                .help("Remove this formatting and follow Settings → Slide Themes")
        }
    }
}

/// Opens a searchable list of every font on this Mac, each shown in its own letters.
private struct FontPickerButton: View {
    @Binding var fontName: String?
    @State private var isOpen = false
    @State private var search = ""

    /// Clear, easy-to-read fonts that come with every Mac.
    private static let suggested = ["Avenir Next", "Helvetica Neue", "Futura", "Gill Sans", "Georgia", "Palatino", "Baskerville"]
    /// Fonts of pictures and symbols, which can't show words. Listed by name, because checking
    /// each font means loading it, and that takes several seconds on a Mac with many fonts.
    private static let pictureFonts: Set<String> = [
        "Webdings", "Wingdings", "Wingdings 2", "Wingdings 3", "Zapf Dingbats", "Symbol",
        "Bodoni Ornaments", "Apple Braille", "Apple Color Emoji", "Apple Symbols", "STIXIntegralsD",
        "STIXIntegralsSm", "STIXIntegralsUp", "STIXIntegralsUpD", "STIXIntegralsUpSm",
        "STIXSizeFiveSym", "STIXSizeFourSym", "STIXSizeOneSym", "STIXSizeThreeSym", "STIXSizeTwoSym"
    ]
    private static let families = NSFontManager.shared.availableFontFamilies.filter { !pictureFonts.contains($0) }

    private var title: String {
        guard let fontName else { return "System Rounded" }
        return Self.families.contains(fontName) ? fontName : "\(fontName) (not on this Mac)"
    }

    private func matches(_ families: [String]) -> [String] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return query.isEmpty ? families : families.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: 6) {
                Text(title).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .frame(width: 150)
        }
        .buttonStyle(.themed)
        .help("Choose the font: \(title)")
        .accessibilityLabel("Font, \(title)")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) { list }
    }

    private var list: some View {
        let suggested = matches(Self.suggested.filter(Self.families.contains))
        let all = matches(Self.families)
        return VStack(spacing: 0) {
            TextField("Find a font", text: $search)
                .textFieldStyle(.roundedBorder)
                .padding(10)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if search.isEmpty {
                        row(nil, "System Rounded", font: .system(size: 16, design: .rounded))
                    }
                    if !suggested.isEmpty { heading("Easy to read") }
                    ForEach(suggested, id: \.self) { row($0, $0, font: .custom($0, size: 16)).id("suggested-\($0)") }
                    if !all.isEmpty { heading("All fonts") }
                    ForEach(all, id: \.self) { row($0, $0, font: .custom($0, size: 16)) }
                    if all.isEmpty {
                        Text("No font matches “\(search)”.")
                            .font(AetherType.ui(13))
                            .foregroundColor(BroadcastColors.textSecondary)
                            .padding(12)
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .frame(width: 300, height: 380)
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(AetherType.ui(12, .semibold))
            .foregroundColor(BroadcastColors.textSecondary)
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 4)
    }

    private func row(_ value: String?, _ name: String, font: Font) -> some View {
        Button {
            fontName = value
            isOpen = false
        } label: {
            HStack {
                Text(name).font(font).lineLimit(1)
                Spacer(minLength: 8)
                if fontName == value { Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)) }
            }
            .foregroundColor(BroadcastColors.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(fontName == value ? BroadcastColors.brassSoft : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(fontName == value ? .isSelected : [])
    }
}
