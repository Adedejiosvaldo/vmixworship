import SwiftUI

public struct SlideSelectorView: View {
    @ObservedObject public var fusion: FusionEngine
    
    public init(fusion: FusionEngine) {
        self.fusion = fusion
    }
    
    private var selectedItem: ScheduleItem? {
        if let id = fusion.selectedScheduleItemId {
            return fusion.schedule.first { $0.id == id }
        }
        return fusion.activeItem ?? fusion.schedule.first
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header with navigation arrows
            HStack {
                if let item = selectedItem {
                    HStack(spacing: 6) {
                        Image(systemName: item.type.iconName)
                            .foregroundColor(BroadcastColors.worshipPurple)
                        Text(item.title.uppercased())
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                    }
                }
                
                Spacer()
                
                // Slide navigation controls
                HStack(spacing: 8) {
                    Button(action: {
                        fusion.previousSlide()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                            Text("PREV")
                        }
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BroadcastColors.cardBg)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    
                    Button(action: {
                        fusion.nextSlide()
                    }) {
                        HStack(spacing: 4) {
                            Text("NEXT")
                            Image(systemName: "chevron.right")
                        }
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BroadcastColors.worshipPurple)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.rightArrow, modifiers: [])
                }
            }
            .padding(.horizontal, 4)
            
            // Grid of slide cards
            if let item = selectedItem {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                            SlideCardThumbnail(
                                slide: slide,
                                index: index,
                                isActive: fusion.activeItem?.id == item.id && fusion.activeSlide?.id == slide.id,
                                onSelect: {
                                    fusion.selectSlide(item: item, slideIndex: index)
                                }
                            )
                        }
                    }
                    .padding(.vertical, 4)
                }
            } else {
                Text("Select an item from the Order of Service to view slides")
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .padding(12)
        .studioCard()
    }
}

public struct SlideCardThumbnail: View {
    public var slide: PresentationSlide
    public var index: Int
    public var isActive: Bool
    public var onSelect: () -> Void
    
    public var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 6) {
                // Header pill
                HStack {
                    Text(slide.title.uppercased())
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundColor(isActive ? .black : BroadcastColors.scriptureGold)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(isActive ? BroadcastColors.scriptureGold : Color.black.opacity(0.6))
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    
                    Spacer()
                    
                    if isActive {
                        Text("LIVE")
                            .font(.system(size: 8, weight: .black, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(BroadcastColors.programRed)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                }
                
                // Body lyrics snippet
                Text(slide.bodyText)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundColor(isActive ? .white : BroadcastColors.textSecondary)
                    .lineLimit(4)
                    .lineSpacing(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Spacer()
                
                // Click to project action hint
                HStack {
                    Spacer()
                    Text(isActive ? "ACTIVE ON AIR" : "CLICK TO PROJECT")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(isActive ? BroadcastColors.cueCyan : BroadcastColors.textMuted)
                }
            }
            .padding(10)
            .frame(width: 170, height: 118)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isActive ? BroadcastColors.cardHover : BroadcastColors.surfaceBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(
                        isActive ? BroadcastColors.worshipPurple : BroadcastColors.borderSubtle,
                        lineWidth: isActive ? 2.5 : 1
                    )
            )
            .shadow(color: isActive ? BroadcastColors.worshipPurple.opacity(0.4) : .clear, radius: 6)
        }
        .buttonStyle(.plain)
    }
}
