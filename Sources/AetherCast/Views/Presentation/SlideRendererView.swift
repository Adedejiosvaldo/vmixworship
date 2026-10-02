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
                if fusion.isBlackout {
                    Color.black
                } else {
                    // Background layer (Motion loop or gradient)
                    if let slide = fusion.activeSlide {
                        let pattern = SyntheticPatternType(rawValue: slide.backgroundMotionIndex) ?? .celestialNebula
                        MotionBackgroundView(pattern: pattern, animated: true)
                    } else {
                        Color(red: 0.05, green: 0.06, blue: 0.08)
                    }
                    
                    // Darkening vignette for text legibility
                    RadialGradient(
                        colors: [Color.clear, Color.black.opacity(0.65)],
                        center: .center,
                        startRadius: 80,
                        endRadius: max(geo.size.width, geo.size.height) * 0.75
                    )
                    
                    // Foreground Slide Content or Logo
                    if fusion.isLogoActive {
                        VStack(spacing: 8) {
                            Spacer()
                            Image(systemName: "cross.fill")
                                .font(.system(size: geo.size.height * 0.22))
                                .foregroundColor(.white.opacity(0.90))
                                .shadow(color: .black.opacity(0.8), radius: 8)
                            Text("GRACE SANCTUARY")
                                .font(.system(size: max(10, geo.size.height * 0.05), weight: .bold, design: .serif))
                                .tracking(3)
                                .foregroundColor(.white)
                            Spacer()
                        }
                    } else if !fusion.isTextCleared, let slide = fusion.activeSlide {
                        let bodyFontSize: CGFloat = max(11, min(62, geo.size.height * 0.095))
                        let headerFontSize: CGFloat = max(9, min(22, geo.size.height * 0.045))
                        let footerFontSize: CGFloat = max(8, min(16, geo.size.height * 0.035))
                        
                        VStack(spacing: 8) {
                            // Header badge (e.g. "VERSE 1", "CHORUS", Scripture reference)
                            if let header = slide.headerText, !header.isEmpty {
                                Text(header.uppercased())
                                    .font(.system(size: headerFontSize, weight: .bold, design: .rounded))
                                    .tracking(2.5)
                                    .foregroundColor(BroadcastColors.cueCyan)
                                    .shadow(color: .black.opacity(0.9), radius: 3, x: 0, y: 1)
                                    .padding(.top, max(6, geo.size.height * 0.04))
                            }
                            
                            Spacer()
                            
                            // High-Impact Sanctuary Lyrics / Scripture Body Text
                            Text(slide.bodyText)
                                .font(.system(size: bodyFontSize, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.center)
                                .lineSpacing(bodyFontSize * 0.30)
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.95), radius: 8, x: 0, y: 3)
                                .shadow(color: .black.opacity(0.85), radius: 2, x: 0, y: 1)
                                .padding(.horizontal, min(72, geo.size.width * 0.08))
                            
                            Spacer()
                            
                            // Footer badge (CCLI / Translation / Song Author)
                            if let footer = slide.footerText, !footer.isEmpty {
                                Text(footer)
                                    .font(.system(size: footerFontSize, weight: .medium))
                                    .foregroundColor(Color.white.opacity(0.70))
                                    .shadow(color: .black.opacity(0.9), radius: 3, x: 0, y: 1)
                                    .padding(.bottom, max(6, geo.size.height * 0.03))
                            }
                        }
                        .padding(.vertical, 10)
                    }
                }
            }
        }
    }
}
