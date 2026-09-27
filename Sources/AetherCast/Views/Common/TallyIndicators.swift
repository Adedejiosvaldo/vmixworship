import SwiftUI

public struct TallyBadge: View {
    public var state: TallyState
    public var channelIndex: Int?
    
    public init(state: TallyState, channelIndex: Int? = nil) {
        self.state = state
        self.channelIndex = channelIndex
    }
    
    public var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(state.color)
                .frame(width: 7, height: 7)
                .shadow(color: state != .off ? state.color.opacity(0.8) : .clear, radius: 4)
            
            if let idx = channelIndex {
                Text("\(idx): \(state.label)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(state != .off ? .white : BroadcastColors.textMuted)
            } else {
                Text(state.label)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(state != .off ? .white : BroadcastColors.textMuted)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(state != .off ? state.color.opacity(0.2) : Color.black.opacity(0.5))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(state != .off ? state.color.opacity(0.6) : BroadcastColors.borderSubtle, lineWidth: 1)
        )
    }
}
