import SwiftUI

public struct TallyBadge: View {
    public var state: TallyState
    public var channelIndex: Int?

    public init(state: TallyState, channelIndex: Int? = nil) {
        self.state = state
        self.channelIndex = channelIndex
    }

    public var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(state.color)
                .frame(width: 6, height: 6)

            if let idx = channelIndex {
                Text("\(idx) · \(state.label)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(state != .off ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
            } else {
                Text(state.label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(state != .off ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
        )
    }
}
