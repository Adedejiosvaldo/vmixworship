import SwiftUI
import Foundation

public enum SyntheticPatternType: Int, CaseIterable, Identifiable, Sendable {
    case celestialNebula = 0
    case deepOceanWaves = 1
    case goldenGlory = 2
    case royalPurpleAura = 3
    case smpteColorBars = 4
    case digitalCountdown = 5
    
    public var id: Int { rawValue }
    
    public var title: String {
        switch self {
        case .celestialNebula: return "Celestial Nebula (Worship)"
        case .deepOceanWaves: return "Deep Ocean Waves (Calm)"
        case .goldenGlory: return "Golden Glory (Praise)"
        case .royalPurpleAura: return "Royal Purple Aura (Intimate)"
        case .smpteColorBars: return "SMPTE Broadcast Color Bars"
        case .digitalCountdown: return "Dynamic Service Countdown"
        }
    }
}

public struct MotionBackgroundView: View {
    public var pattern: SyntheticPatternType
    public var animated: Bool = true
    
    @State private var phase: CGFloat = 0.0
    
    public init(pattern: SyntheticPatternType, animated: Bool = true) {
        self.pattern = pattern
        self.animated = animated
    }
    
    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animated)) { timeline in
            let date = timeline.date.timeIntervalSinceReferenceDate
            
            Group {
                switch pattern {
                case .celestialNebula:
                    celestialView(t: date)
                case .deepOceanWaves:
                    oceanWavesView(t: date)
                case .goldenGlory:
                    goldenGloryView(t: date)
                case .royalPurpleAura:
                    royalPurpleView(t: date)
                case .smpteColorBars:
                    SMPTEColorBarsView()
                case .digitalCountdown:
                    dynamicCountdownView(t: date)
                }
            }
        }
        .clipped()
    }
    
    private func celestialView(t: Double) -> some View {
        let offsetX1 = sin(t * 0.4) * 0.3
        let offsetY1 = cos(t * 0.3) * 0.3
        let offsetX2 = cos(t * 0.5) * 0.3
        let offsetY2 = sin(t * 0.4) * 0.3
        
        return ZStack {
            Color(red: 0.04, green: 0.05, blue: 0.12)
            
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.15, green: 0.35, blue: 0.85).opacity(0.8),
                    Color.clear
                ]),
                center: UnitPoint(x: 0.5 + offsetX1, y: 0.5 + offsetY1),
                startRadius: 20,
                endRadius: 400
            )
            
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.65, green: 0.20, blue: 0.80).opacity(0.6),
                    Color.clear
                ]),
                center: UnitPoint(x: 0.5 - offsetX2, y: 0.5 - offsetY2),
                startRadius: 10,
                endRadius: 350
            )
            
            // Subtle ambient particle star shimmer
            Circle()
                .fill(Color.white.opacity(0.3 + 0.2 * sin(t * 1.5)))
                .frame(width: 4, height: 4)
                .offset(x: -80, y: -40)
            
            Circle()
                .fill(Color.white.opacity(0.25 + 0.2 * cos(t * 1.8)))
                .frame(width: 3, height: 3)
                .offset(x: 120, y: 30)
        }
    }
    
    private func oceanWavesView(t: Double) -> some View {
        let shift = sin(t * 0.35) * 0.25
        return ZStack {
            Color(red: 0.02, green: 0.08, blue: 0.14)
            
            LinearGradient(
                colors: [
                    Color(red: 0.0, green: 0.4, blue: 0.6).opacity(0.7),
                    Color(red: 0.05, green: 0.15, blue: 0.35).opacity(0.9),
                    Color(red: 0.01, green: 0.05, blue: 0.12)
                ],
                startPoint: UnitPoint(x: 0.5 + shift, y: 0),
                endPoint: UnitPoint(x: 0.5 - shift, y: 1.0)
            )
        }
    }
    
    private func goldenGloryView(t: Double) -> some View {
        let p = sin(t * 0.5) * 0.2
        return ZStack {
            Color(red: 0.10, green: 0.06, blue: 0.02)
            
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.95, green: 0.70, blue: 0.20).opacity(0.7),
                    Color(red: 0.60, green: 0.30, blue: 0.05).opacity(0.5),
                    Color.clear
                ]),
                center: UnitPoint(x: 0.5 + p, y: 0.4 - p),
                startRadius: 30,
                endRadius: 420
            )
        }
    }
    
    private func royalPurpleView(t: Double) -> some View {
        let p = cos(t * 0.4) * 0.25
        return ZStack {
            Color(red: 0.08, green: 0.03, blue: 0.12)
            
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.55, green: 0.15, blue: 0.75).opacity(0.7),
                    Color(red: 0.20, green: 0.05, blue: 0.35).opacity(0.5),
                    Color.clear
                ]),
                center: UnitPoint(x: 0.5 - p, y: 0.5 + p),
                startRadius: 20,
                endRadius: 380
            )
        }
    }
    
    private func dynamicCountdownView(t: Double) -> some View {
        let totalCycle = 300 // 5 minute cycle
        let currentSec = totalCycle - (Int(t) % totalCycle)
        let min = currentSec / 60
        let sec = currentSec % 60
        let progress = Double(totalCycle - currentSec) / Double(totalCycle)
        
        return ZStack {
            Color(red: 0.05, green: 0.07, blue: 0.11)
            
            // Background glowing rings
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 10)
                .frame(width: 140, height: 140)
            
            Circle()
                .trim(from: 0, to: CGFloat(progress))
                .stroke(
                    AngularGradient(
                        colors: [BroadcastColors.cueCyan, BroadcastColors.worshipPurple, BroadcastColors.cueCyan],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: 140, height: 140)
                .shadow(color: BroadcastColors.cueCyan.opacity(0.5), radius: 10)
            
            VStack(spacing: 3) {
                Text(String(format: "%02d:%02d", min, sec))
                    .font(.system(size: 32, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                
                Text("SERVICE BEGINS")
                    .font(.system(size: 8, weight: .black))
                    .tracking(2)
                    .foregroundColor(BroadcastColors.textSecondary)
            }
        }
    }
}

public struct SMPTEColorBarsView: View {
    public var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                // Top 67%: 7 main bars
                HStack(spacing: 0) {
                    Group {
                        Color(white: 0.75) // Grey 75%
                        Color(red: 0.75, green: 0.75, blue: 0.0) // Yellow
                        Color(red: 0.0, green: 0.75, blue: 0.75) // Cyan
                        Color(red: 0.0, green: 0.75, blue: 0.0) // Green
                        Color(red: 0.75, green: 0.0, blue: 0.75) // Magenta
                        Color(red: 0.75, green: 0.0, blue: 0.0) // Red
                        Color(red: 0.0, green: 0.0, blue: 0.75) // Blue
                    }
                }
                .frame(height: geo.size.height * 0.67)
                
                // Middle 8%: Cast bars
                HStack(spacing: 0) {
                    Group {
                        Color(red: 0.0, green: 0.0, blue: 0.75)
                        Color.black
                        Color(red: 0.75, green: 0.0, blue: 0.75)
                        Color.black
                        Color(red: 0.0, green: 0.75, blue: 0.75)
                        Color.black
                        Color(white: 0.75)
                    }
                }
                .frame(height: geo.size.height * 0.08)
                
                // Bottom 25%: I, White, Q, Pluge bars
                HStack(spacing: 0) {
                    Color(red: 0.0, green: 0.15, blue: 0.3)
                        .frame(width: geo.size.width * (1.0/6.0))
                    Color.white
                        .frame(width: geo.size.width * (1.0/6.0))
                    Color(red: 0.25, green: 0.0, blue: 0.35)
                        .frame(width: geo.size.width * (1.0/6.0))
                    Color.black
                        .frame(width: geo.size.width * (1.0/6.0))
                    
                    // Pluge
                    HStack(spacing: 0) {
                        Color(white: 0.03)
                        Color.black
                        Color(white: 0.07)
                    }
                    .frame(width: geo.size.width * (1.0/6.0))
                    
                    Color.black
                        .frame(width: geo.size.width * (1.0/6.0))
                }
                .frame(height: geo.size.height * 0.25)
            }
        }
    }
}
