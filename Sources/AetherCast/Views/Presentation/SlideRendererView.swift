import SwiftUI

public struct SlideRendererView: View {
    @ObservedObject public var fusion: FusionEngine
    public var isLowerThirdOnly: Bool = false
    
    public init(fusion: FusionEngine, isLowerThirdOnly: Bool = false) {
        self.fusion = fusion
        self.isLowerThirdOnly = isLowerThirdOnly
    }
    
    public var body: some View {
        GeometryReader { geo in
            ZStack {
                // If blackout is triggered, show pure black
                if fusion.isBlackout {
                    Color.black
                } else {
                    // Background layer (Motion loop or gradient)
                    if let slide = fusion.activeSlide {
                        let pattern = SyntheticPatternType(rawValue: slide.backgroundMotionIndex) ?? .celestialNebula
                        MotionBackgroundView(pattern: pattern, animated: true)
                    } else {
                        Color(red: 0.05, green: 0.06, blue: 0.1)
                    }
                    
                    // Darkening vignette for supreme text legibility
                    RadialGradient(
                        colors: [Color.clear, Color.black.opacity(0.65)],
                        center: .center,
                        startRadius: 80,
                        endRadius: max(geo.size.width, geo.size.height) * 0.7
                    )
                    
                    // Foreground Slide Content
                    if !fusion.isTextCleared, let slide = fusion.activeSlide {
                        VStack(spacing: 12) {
                            // Header badge
                            if let header = slide.headerText, !header.isEmpty {
                                Text(header.uppercased())
                                    .font(.system(size: min(14, geo.size.height * 0.05), weight: .black, design: .rounded))
                                    .tracking(2.5)
                                    .foregroundColor(BroadcastColors.scriptureGold)
                                    .shadow(color: .black.opacity(0.8), radius: 3)
                            }
                            
                            Spacer()
                            
                            // Main Body Lyrics / Scripture Text
                            Text(slide.bodyText)
                                .font(.system(size: min(28, geo.size.height * 0.11), weight: .bold, design: .rounded))
                                .multilineTextAlignment(.center)
                                .lineSpacing(6)
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.9), radius: 6, x: 0, y: 2)
                                .padding(.horizontal, 32)
                            
                            Spacer()
                            
                            // Footer badge (CCLI / Translation / Subtitle)
                            if let footer = slide.footerText, !footer.isEmpty {
                                Text(footer)
                                    .font(.system(size: min(10, geo.size.height * 0.04), weight: .medium))
                                    .foregroundColor(Color.white.opacity(0.6))
                                    .shadow(color: .black.opacity(0.8), radius: 2)
                            }
                        }
                        .padding(.vertical, 24)
                    }
                }
            }
        }
    }
}
