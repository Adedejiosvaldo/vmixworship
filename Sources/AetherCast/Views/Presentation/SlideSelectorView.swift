import SwiftUI

public struct SlideSelectorView: View {
    @ObservedObject public var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    private var selectedItem: ScheduleItem? {
        if let id = appState.fusion.selectedScheduleItemId {
            return appState.fusion.schedule.first { $0.id == id }
        }
        return appState.fusion.activeItem ?? appState.fusion.schedule.first
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header with navigation arrows
            HStack {
                if let item = selectedItem {
                    HStack(spacing: 5) {
                        Image(systemName: item.type.iconName)
                            .foregroundColor(BroadcastColors.textSecondary)
                        Text(item.title.uppercased())
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                }
                
                Spacer()
                
                // Slide navigation controls
                HStack(spacing: 6) {
                    Button(action: {
                        appState.fusion.previousSlide()
                    }) {
                        HStack(spacing: 3) {
                            Image(systemName: "chevron.left")
                            Text("PREV")
                        }
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BroadcastColors.cardBg)
                        .foregroundColor(BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    
                    Button(action: {
                        appState.fusion.nextSlide()
                    }) {
                        HStack(spacing: 3) {
                            Text("NEXT")
                            Image(systemName: "chevron.right")
                        }
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BroadcastColors.cardHover)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(BroadcastColors.borderBright, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.rightArrow, modifiers: [])
                }
            }
            .padding(.horizontal, 4)
            
            // Grid of slide cards
            if let item = selectedItem {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                            SlideCardThumbnail(
                                slide: slide,
                                index: index,
                                isActive: appState.fusion.activeItem?.id == item.id && appState.fusion.activeSlide?.id == slide.id,
                                onSelect: {
                                    appState.projectSlideLowerThird(item: item, slideIndex: index)
                                },
                                onFullScreen: {
                                    appState.projectSlideFullScreen(item: item, slideIndex: index)
                                }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
            } else {
                Text("Select an item from the Order of Service")
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 90)
            }
        }
        .padding(10)
        .studioCard()
    }
}

public struct SlideCardThumbnail: View {
    public var slide: PresentationSlide
    public var index: Int
    public var isActive: Bool
    public var onSelect: () -> Void
    public var onFullScreen: () -> Void
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // Header pill
            HStack {
                Text(slide.title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(isActive ? .white : BroadcastColors.textSecondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.6))
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                
                Spacer()
                
                if isActive {
                    Text("ACTIVE")
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(BroadcastColors.programRed)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
            }
            
            // Body lyrics snippet
            Text(slide.bodyText)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(isActive ? .white : BroadcastColors.textSecondary)
                .lineLimit(3)
                .lineSpacing(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            Spacer()
            
            // Action buttons
            HStack(spacing: 4) {
                Button(action: onSelect) {
                    Text("LOWER THIRD")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 18)
                        .background(isActive ? BroadcastColors.overlayAmber.opacity(0.85) : BroadcastColors.cardBg)
                        .foregroundColor(isActive ? .black : BroadcastColors.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
                
                Button(action: onFullScreen) {
                    Text("FULL")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .frame(width: 40, height: 18)
                        .background(BroadcastColors.cardBg)
                        .foregroundColor(BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .frame(width: 156, height: 105)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isActive ? BroadcastColors.cardHover : BroadcastColors.surfaceBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(
                    isActive ? BroadcastColors.borderBright : BroadcastColors.borderSubtle,
                    lineWidth: isActive ? 1.5 : 1
                )
        )
    }
}
