import SwiftUI

public struct VUMeterBar: View {
    public var level: Float // 0.0 to 1.0
    public var isClipping: Bool
    public var isVertical: Bool
    public var width: CGFloat
    public var height: CGFloat
    
    public init(
        level: Float,
        isClipping: Bool = false,
        isVertical: Bool = true,
        width: CGFloat = 6,
        height: CGFloat = 60
    ) {
        self.level = max(0.0, min(1.0, level))
        self.isClipping = isClipping
        self.isVertical = isVertical
        self.width = width
        self.height = height
    }
    
    public var body: some View {
        if isVertical {
            verticalMeter
        } else {
            horizontalMeter
        }
    }
    
    private var verticalMeter: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                // Background track
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.black.opacity(0.6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(Color.white.opacity(0.1), lineWidth: 0.5)
                    )
                
                // Active level bar
                RoundedRectangle(cornerRadius: 2)
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: BroadcastColors.vuGreen, location: 0.0),
                                .init(color: BroadcastColors.vuGreen, location: 0.65),
                                .init(color: BroadcastColors.vuYellow, location: 0.85),
                                .init(color: BroadcastColors.vuRed, location: 0.95),
                                .init(color: BroadcastColors.vuRed, location: 1.0)
                            ],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(height: max(2, geo.size.height * CGFloat(level)))
                
                // Clip indicator dot at top
                if isClipping {
                    Circle()
                        .fill(BroadcastColors.vuRed)
                        .frame(width: 4, height: 4)
                        .offset(y: -geo.size.height + 4)
                        .shadow(color: BroadcastColors.vuRed, radius: 3)
                }
            }
        }
        .frame(width: width, height: height)
    }
    
    private var horizontalMeter: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.black.opacity(0.6))
                
                RoundedRectangle(cornerRadius: 2)
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: BroadcastColors.vuGreen, location: 0.0),
                                .init(color: BroadcastColors.vuGreen, location: 0.65),
                                .init(color: BroadcastColors.vuYellow, location: 0.85),
                                .init(color: BroadcastColors.vuRed, location: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(2, geo.size.width * CGFloat(level)))
            }
        }
        .frame(width: width, height: height)
    }
}

public struct StereoVUMeter: View {
    public var leftLevel: Float
    public var rightLevel: Float
    public var isClipping: Bool = false
    public var height: CGFloat = 60
    
    public init(leftLevel: Float, rightLevel: Float, isClipping: Bool = false, height: CGFloat = 60) {
        self.leftLevel = leftLevel
        self.rightLevel = rightLevel
        self.isClipping = isClipping
        self.height = height
    }
    
    public var body: some View {
        HStack(spacing: 3) {
            VUMeterBar(level: leftLevel, isClipping: isClipping, isVertical: true, width: 5, height: height)
            VUMeterBar(level: rightLevel, isClipping: isClipping, isVertical: true, width: 5, height: height)
        }
    }
}
