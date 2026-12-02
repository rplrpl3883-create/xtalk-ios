import SwiftUI
import AVKit

// MARK: - Gift effect

/// Full-screen gift animation overlay, shown when a gift is sent or
/// received in a room. Three layers, in order of preference:
/// 1. `effectUrl` ending in `.mp4` → real video via AVPlayer (no fake video).
/// 2. `effectUrl` ending in `.webp` (or the gift image) → animated image
///    with SwiftUI scale/rotate/particle animation.
/// 3. No media at all → the gift emoji with the same particle animation.
/// Mirrors Android GiftEffect / GiftFxVideo / GiftFxWebp.
struct GiftEffectView: View {
    var gift: GiftItem

    @State private var scale: CGFloat = 0.4
    @State private var rotation: Double = -12
    @State private var opacity: Double = 0
    @State private var particlePhase = 0.0
    @State private var player: AVPlayer?

    private var fxUrl: String? {
        gift.effectUrl ?? gift.imageUrl
    }

    private var isVideo: Bool {
        fxUrl?.lowercased().hasSuffix(".mp4") == true
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                ZStack {
                    // Particle burst behind the gift.
                    ForEach(0..<18, id: \.self) { index in
                        ParticleView(index: index, phase: particlePhase)
                    }

                    if isVideo, let urlString = fxUrl, let url = URL(string: urlString) {
                        VideoPlayer(player: player ?? AVPlayer(url: url))
                            .frame(width: 260, height: 260)
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                            .onAppear {
                                let p = AVPlayer(url: url)
                                player = p
                                p.play()
                            }
                            .onDisappear { player?.pause() }
                    } else if let urlString = fxUrl, let url = URL(string: urlString) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFit()
                            default:
                                Text(gift.emoji ?? "🎁")
                                    .font(.system(size: 120))
                            }
                        }
                        .frame(width: 220, height: 220)
                    } else {
                        Text(gift.emoji ?? "🎁")
                            .font(.system(size: 120))
                    }
                }
                .scaleEffect(scale)
                .rotationEffect(.degrees(rotation))
                .opacity(opacity)

                Text(gift.name ?? L("Gift"))
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.white)
                HStack(spacing: 4) {
                    Image(systemName: "bitcoinsign.circle.fill")
                        .foregroundColor(Color(red: 0.96, green: 0.72, blue: 0.18))
                    Text("\(gift.price ?? 0)")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                }
                Text(L("Tap anywhere to close"))
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.7))
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
                scale = 1
                rotation = 0
                opacity = 1
            }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                particlePhase = 1
            }
            // The parent dismisses the overlay on tap; there is no timer
            // here so the effect never vanishes while a gift is still showing.
        }
    }
}

/// One particle of the burst around the gift. Deterministic per index so
/// the layout is stable across redraws.
private struct ParticleView: View {
    var index: Int
    var phase: Double

    private var angle: Double { Double(index) * (360.0 / 18.0) * .pi / 180 }
    private var distance: CGFloat { 90 + CGFloat(index % 4) * 22 }
    private var size: CGFloat { 5 + CGFloat(index % 3) * 3 }
    private var color: Color {
        [Color(red: 1.0, green: 0.82, blue: 0.36),
         Color(red: 1.0, green: 0.36, blue: 0.48),
         Color(red: 0.13, green: 0.83, blue: 0.71),
         Color(red: 0.48, green: 0.36, blue: 1.0)][index % 4]
    }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .offset(
                x: cos(angle) * distance * (0.4 + 0.6 * phase),
                y: sin(angle) * distance * (0.4 + 0.6 * phase)
            )
            .opacity(1 - 0.5 * phase)
    }
}
