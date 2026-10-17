import SwiftUI
import Foundation
import AVFoundation

public enum SyntheticPatternType: Int, CaseIterable, Identifiable, Sendable {
    case celestialNebula = 0
    case deepOceanWaves = 1
    case goldenGlory = 2
    case royalPurpleAura = 3
    case smpteColorBars = 4
    case digitalCountdown = 5
    case broadcastCameraSweep = 6
    case heavenlyLight = 7
    case goldenBokeh = 8
    case aurora = 9
    case starryNight = 10
    case morningMist = 11
    case sunriseCross = 12
    case quietSlate = 13
    case embers = 14
    
    public var id: Int { rawValue }
    
    /// Patterns offered as slide backgrounds (the rest are test/input generators).
    public static let backgrounds: [SyntheticPatternType] = [
        .celestialNebula, .deepOceanWaves, .goldenGlory, .royalPurpleAura,
        .heavenlyLight, .goldenBokeh, .aurora, .starryNight,
        .morningMist, .sunriseCross, .quietSlate, .embers
    ]
    
    public var title: String {
        switch self {
        case .celestialNebula: return "Celestial Nebula (Worship)"
        case .deepOceanWaves: return "Deep Ocean Waves (Calm)"
        case .goldenGlory: return "Golden Glory (Praise)"
        case .royalPurpleAura: return "Royal Purple Aura (Intimate)"
        case .smpteColorBars: return "SMPTE Broadcast Color Bars"
        case .digitalCountdown: return "Dynamic Service Countdown"
        case .broadcastCameraSweep: return "Live Broadcast Studio Feed"
        case .heavenlyLight: return "Heavenly Light (Worship)"
        case .goldenBokeh: return "Golden Bokeh (Celebration)"
        case .aurora: return "Aurora (Reflective)"
        case .starryNight: return "Starry Night (Christmas)"
        case .morningMist: return "Morning Mist (Prayer)"
        case .sunriseCross: return "Sunrise Cross (Easter)"
        case .quietSlate: return "Quiet Slate (Scripture)"
        case .embers: return "Embers (Pentecost)"
        }
    }
}

public struct MotionBackgroundView: View {
    public var pattern: SyntheticPatternType
    public var animated: Bool = true
    
    public init(pattern: SyntheticPatternType, animated: Bool = true) {
        self.pattern = pattern
        self.animated = animated
    }
    
    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !animated)) { timeline in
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
                case .broadcastCameraSweep:
                    cameraSweepView(t: date)
                case .heavenlyLight, .goldenBokeh, .aurora, .starryNight,
                     .morningMist, .sunriseCross, .quietSlate, .embers:
                    WorshipBackgroundCanvas(pattern: pattern, t: date)
                }
            }
        }
        .clipped()
    }
    
    // Live Moving Camera Feed (When physical webcam is standby/simulated)
    private func cameraSweepView(t: Double) -> some View {
        let panX = sin(t * 0.3) * 0.15
        let panY = cos(t * 0.25) * 0.1
        let frameNumber = Int(t * 60) % 60
        let totalSeconds = Int(t)
        let s = totalSeconds % 60
        let m = (totalSeconds / 60) % 60
        let h = (totalSeconds / 3600) % 24
        let timecode = String(format: "%02d:%02d:%02d:%02d", h, m, s, frameNumber)
        
        return ZStack {
            Color(red: 0.07, green: 0.08, blue: 0.10)
            
            // Moving cinematic lighting gradient
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.18, green: 0.22, blue: 0.28),
                    Color(red: 0.05, green: 0.06, blue: 0.08)
                ]),
                center: UnitPoint(x: 0.5 + panX, y: 0.4 + panY),
                startRadius: 40,
                endRadius: 500
            )
            
            // Studio Focus Bracket & Crosshair
            VStack {
                HStack {
                    Text("REC [●] 1080p60")
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                        .foregroundColor(BroadcastColors.programRed)
                    Spacer()
                    Text("ISO 400 • F/2.8")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.6))
                }
                .padding(10)
                
                Spacer()
                
                // Center Crosshair
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        .frame(width: 44, height: 44)
                    Rectangle()
                        .fill(Color.white.opacity(0.3))
                        .frame(width: 14, height: 1)
                    Rectangle()
                        .fill(Color.white.opacity(0.3))
                        .frame(width: 1, height: 14)
                }
                
                Spacer()
                
                HStack {
                    Text("TC \(timecode)")
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.8))
                    Spacer()
                    Text("CH 1/2 OK")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.previewGreen)
                }
                .padding(10)
            }
        }
    }
    
    private func celestialView(t: Double) -> some View {
        let offsetX1 = sin(t * 0.3) * 0.25
        let offsetY1 = cos(t * 0.2) * 0.25
        let offsetX2 = cos(t * 0.35) * 0.2
        let offsetY2 = sin(t * 0.3) * 0.2
        
        return ZStack {
            Color(red: 0.05, green: 0.06, blue: 0.10)
            
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.12, green: 0.25, blue: 0.60).opacity(0.7),
                    Color.clear
                ]),
                center: UnitPoint(x: 0.5 + offsetX1, y: 0.5 + offsetY1),
                startRadius: 20,
                endRadius: 400
            )
            
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.45, green: 0.15, blue: 0.55).opacity(0.5),
                    Color.clear
                ]),
                center: UnitPoint(x: 0.5 - offsetX2, y: 0.5 - offsetY2),
                startRadius: 10,
                endRadius: 350
            )
        }
    }
    
    private func oceanWavesView(t: Double) -> some View {
        let shift = sin(t * 0.25) * 0.2
        return ZStack {
            Color(red: 0.03, green: 0.07, blue: 0.12)
            
            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.25, blue: 0.40).opacity(0.6),
                    Color(red: 0.04, green: 0.12, blue: 0.25).opacity(0.8),
                    Color(red: 0.02, green: 0.05, blue: 0.10)
                ],
                startPoint: UnitPoint(x: 0.5 + shift, y: 0),
                endPoint: UnitPoint(x: 0.5 - shift, y: 1.0)
            )
        }
    }
    
    private func goldenGloryView(t: Double) -> some View {
        let p = sin(t * 0.3) * 0.15
        return ZStack {
            Color(red: 0.08, green: 0.06, blue: 0.03)
            
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.75, green: 0.55, blue: 0.15).opacity(0.6),
                    Color(red: 0.40, green: 0.20, blue: 0.05).opacity(0.4),
                    Color.clear
                ]),
                center: UnitPoint(x: 0.5 + p, y: 0.4 - p),
                startRadius: 30,
                endRadius: 400
            )
        }
    }
    
    private func royalPurpleView(t: Double) -> some View {
        let p = cos(t * 0.25) * 0.15
        return ZStack {
            Color(red: 0.06, green: 0.03, blue: 0.09)
            
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.45, green: 0.15, blue: 0.60).opacity(0.6),
                    Color(red: 0.15, green: 0.05, blue: 0.25).opacity(0.4),
                    Color.clear
                ]),
                center: UnitPoint(x: 0.5 - p, y: 0.5 + p),
                startRadius: 20,
                endRadius: 360
            )
        }
    }
    
    private func dynamicCountdownView(t: Double) -> some View {
        let totalCycle = 300 // 5 minute service cycle
        let currentSec = totalCycle - (Int(t) % totalCycle)
        let minutes = currentSec / 60
        let seconds = currentSec % 60
        let progress = Double(totalCycle - currentSec) / Double(totalCycle)
        
        return GeometryReader { geo in
            let diameter = min(geo.size.width, geo.size.height) * 0.65
            let lineWidth = max(3.0, diameter * 0.045)
            let timeFontSize = max(13.0, diameter * 0.24)
            let labelFontSize = max(7.0, diameter * 0.052)
            let tracking = max(1.0, diameter * 0.015)
            
            ZStack {
                Color(red: 0.06, green: 0.07, blue: 0.09)
                
                // Subtle ambient glow behind the timer
                RadialGradient(
                    gradient: Gradient(colors: [
                        BroadcastColors.neutralAccent.opacity(0.15),
                        Color.clear
                    ]),
                    center: .center,
                    startRadius: diameter * 0.2,
                    endRadius: diameter * 0.8
                )
                
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: lineWidth)
                    .frame(width: diameter, height: diameter)
                
                Circle()
                    .trim(from: 0, to: CGFloat(progress))
                    .stroke(
                        BroadcastColors.neutralAccent,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: diameter, height: diameter)
                    .shadow(color: BroadcastColors.neutralAccent.opacity(0.5), radius: diameter * 0.04)
                
                VStack(spacing: diameter * 0.02) {
                    Text(String(format: "%02d:%02d", minutes, seconds))
                        .font(.system(size: timeFontSize, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                    
                    Text("SERVICE BEGINS")
                        .font(.system(size: labelFontSize, weight: .black))
                        .tracking(tracking)
                        .foregroundColor(BroadcastColors.textSecondary)
                        .shadow(color: .black.opacity(0.8), radius: 2, x: 0, y: 1)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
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
