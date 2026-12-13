import SwiftUI

// MARK: - Earbud Fit Test Sheet
struct FitTestSheet: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Label(tr("Earbud fit test"), systemImage: "ear.and.waveform")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.textHi)
                Spacer()
                Button(tr("Close")) {
                    m.stopFitTest()
                    dismiss()
                }
            }

            Text(tr("Plays a brief test sound to check the acoustic seal of both ear tips. Wear both earbuds before starting."))
                .font(.system(size: 12))
                .foregroundColor(.textLo)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 14) {
                earTile(side: tr("Left"), symbol: "earbud.left", rating: m.fitTestResult?.left)
                earTile(side: tr("Right"), symbol: "earbud.right", rating: m.fitTestResult?.right)
            }

            if m.fitTestRunning {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(tr("Testing ear tip seal… keep still (~8s)"))
                        .font(.system(size: 12))
                        .foregroundColor(.accent)
                }
                .padding(.vertical, 4)
            }

            if let err = m.fitTestError {
                Text(err)
                    .font(.system(size: 11.5))
                    .foregroundColor(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                if m.fitTestRunning {
                    Button(tr("Stop")) { m.stopFitTest() }
                } else {
                    Button(tr("Start fit test")) { m.startFitTest() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!m.ready)
                }
                Spacer()
            }
        }
        .padding(20)
        .frame(width: 420)
        .background(Color.bg)
        .preferredColorScheme(.dark)
        .onDisappear { m.stopFitTest() }
    }

    private func earTile(side: String, symbol: String, rating: Proto.FitRating?) -> some View {
        let color: Color = {
            switch rating {
            case .good: return .green
            case .average: return .orange
            case .poor: return .red
            default: return .textLo
            }
        }()
        return VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(color.opacity(rating == nil ? 0.08 : 0.18))
                    .frame(width: 56, height: 56)
                Image(systemName: symbol)
                    .font(.system(size: 26))
                    .foregroundColor(rating == nil ? .textHi : color)
            }
            Text(side)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.textHi)
            Text(rating.map { tr($0.labelKey) } ?? (m.fitTestRunning ? tr("Measuring…") : tr("Not tested")))
                .font(.system(size: 11.5))
                .foregroundColor(rating == nil ? .textLo : color)
                .multilineTextAlignment(.center)
                .frame(minHeight: 28)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(color.opacity(rating == nil ? 0.12 : 0.45), lineWidth: 1))
    }
}

// MARK: - Golden Sound Calibration & Radar Chart Sheet
struct GoldenSoundSheet: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var newProfileName = ""

    private static let stepFreqLabels = ["250 Hz", "500 Hz", "1 kHz", "2 kHz", "4 kHz", "8 kHz"]

    private var activeRadar: (left: [Double], right: [Double])? {
        if let h = m.goldenHearingFilter {
            return Proto.goldenRadarRadii(hearing: h, scan: m.goldenScanFilter)
        }
        if let rec = m.goldenRecords.first(where: { $0.uid == m.goldenActiveUid }) ?? m.goldenRecords.first {
            return Proto.goldenRadarFallback(values: rec.values)
        }
        return nil
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label(tr("Golden Sound calibration"), systemImage: "waveform.path.ecg")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.textHi)
                Spacer()
                Button(tr("Close")) {
                    m.abortGoldenCalibration()
                    dismiss()
                }
            }

            // Radar Chart Card
            if let radar = activeRadar {
                VStack(spacing: 8) {
                    GoldenRadarCanvas(left: radar.left, right: radar.right)
                        .frame(height: 185)
                    HStack(spacing: 16) {
                        legendDot(color: .cyan, label: tr("Left"))
                        legendDot(color: .green, label: tr("Right"))
                        Spacer()
                        Text(m.goldenHearingFilter != nil ? tr("Exact DSP biquad curve") : tr("Estimated curve"))
                            .font(.system(size: 10.5))
                            .foregroundColor(.textLo)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
            }

            // Calibration State Area
            Group {
                switch m.goldenStage {
                case .idle, .done:
                    idleControls
                case .scanning:
                    scanningView
                case .testing(let step):
                    testingView(step: step)
                case .finishing:
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(tr("Saving and applying Golden Sound profile…"))
                            .font(.system(size: 12)).foregroundColor(.accent)
                    }
                    .padding(.vertical, 12)
                case .error(let msg):
                    VStack(alignment: .leading, spacing: 8) {
                        Text(msg).font(.system(size: 12)).foregroundColor(.orange)
                        HStack {
                            Button(tr("Try again")) { m.startGoldenCalibration(profileName: newProfileName) }
                                .buttonStyle(.borderedProminent)
                            Button(tr("Cancel")) { m.abortGoldenCalibration() }
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.04)))

            // Saved Profiles List
            if !m.goldenRecords.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Saved hearing profiles"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.textLo)
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(m.goldenRecords) { rec in
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 5) {
                                            Text(rec.name)
                                                .font(.system(size: 12.5, weight: .medium))
                                                .foregroundColor(.textHi)
                                            if rec.uid == m.goldenActiveUid {
                                                Text(tr("active"))
                                                    .font(.system(size: 9.5, weight: .semibold))
                                                    .foregroundColor(.green)
                                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                                    .background(Capsule().fill(Color.green.opacity(0.18)))
                                            }
                                        }
                                        Text(rec.scan.isEmpty ? tr("Hearing test") : tr("Ear scan + hearing test"))
                                            .font(.system(size: 10.5)).foregroundColor(.textLo)
                                    }
                                    Spacer()
                                    Button(tr("Apply")) { m.applyGoldenRecord(rec) }
                                        .font(.system(size: 11))
                                        .disabled(!m.ready)
                                    Button {
                                        m.deleteGoldenRecord(rec)
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.borderless)
                                    .foregroundColor(.textLo)
                                }
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04)))
                            }
                        }
                    }
                    .frame(maxHeight: 130)
                }
            }
        }
        .padding(20)
        .frame(width: 480)
        .background(Color.bg)
        .preferredColorScheme(.dark)
        .onDisappear { m.abortGoldenCalibration() }
    }

    private var idleControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if case .done = m.goldenStage {
                Label(tr("Calibration complete and applied to earbuds"), systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.green)
            }
            Text(tr("Wear both earbuds in a quiet room. You will adjust 6 test tones per ear until each tone is barely audible."))
                .font(.system(size: 11.5))
                .foregroundColor(.textLo)
            HStack(spacing: 8) {
                TextField(tr("Profile name"), text: $newProfileName)
                    .textFieldStyle(.roundedBorder)
                Button(tr("Start calibration")) {
                    m.startGoldenCalibration(profileName: newProfileName)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!m.ready)
            }
        }
    }

    private var scanningView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(tr("Step 1: Ear canal acoustic scan (~8s)…"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.accent)
            }
            Text(tr("Stay still and keep both earbuds seated in your ears."))
                .font(.system(size: 11.5)).foregroundColor(.textLo)
            Button(tr("Cancel")) { m.abortGoldenCalibration() }
        }
    }

    private func testingView(step: Int) -> some View {
        let isLeft = step < 6
        let freqIdx = step % 6
        let db = Proto.goldenSliderStops[max(0, min(Proto.goldenSliderStops.count - 1, m.goldenSliderIndex))]
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(trf("Step %d of 12", step + 1))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.accent)
                Text("· \(isLeft ? tr("Left") : tr("Right")) · \(Self.stepFreqLabels[freqIdx])")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.textHi)
                Spacer()
                Text("\(db > 0 ? "+" : "")\(db) dB")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundColor(m.goldenSliderIndex >= Proto.goldenLoudIndex ? .orange : .textHi)
            }

            ProgressView(value: Double(step + 1), total: 12.0)

            Text(tr("Drag the slider until you can just barely hear the pulsing tone in this ear:"))
                .font(.system(size: 11.5)).foregroundColor(.textLo)

            Slider(
                value: Binding(
                    get: { Double(m.goldenSliderIndex) },
                    set: { m.goldenUpdateSlider(Int($0.rounded())) }
                ),
                in: 0...Double(Proto.goldenSliderStops.count - 1),
                step: 1
            )

            if m.goldenLoudWarned || m.goldenSliderIndex >= Proto.goldenLoudIndex {
                Label(tr("High test volume — lower the slider if uncomfortable"), systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundColor(.orange)
            }

            HStack {
                Button(tr("Cancel")) { m.abortGoldenCalibration() }
                Spacer()
                Button(step == 11 ? tr("Finish & apply") : tr("I can barely hear it →")) {
                    m.goldenNextStep()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).font(.system(size: 11)).foregroundColor(.textHi)
        }
    }
}

private struct GoldenRadarCanvas: View {
    let left: [Double]
    let right: [Double]
    private let labels = ["80 Hz", "10 kHz", "4.8 kHz", "2.4 kHz", "1.2 kHz", "250 Hz"]

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let maxR = min(size.width, size.height) * 0.36
            let axes = 6

            func point(axis: Int, radiusFrac: Double) -> CGPoint {
                let angle = -Double.pi / 2.0 + Double(axis) * (2.0 * Double.pi / Double(axes))
                return CGPoint(
                    x: center.x + CGFloat(cos(angle) * radiusFrac) * maxR,
                    y: center.y + CGFloat(sin(angle) * radiusFrac) * maxR
                )
            }

            // Concentric hex rings
            for ring in [0.25, 0.5, 0.75, 1.0] {
                var p = Path()
                for a in 0..<axes {
                    let pt = point(axis: a, radiusFrac: ring)
                    if a == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                p.closeSubpath()
                ctx.stroke(p, with: .color(Color.white.opacity(0.14)), lineWidth: 0.8)
            }

            // Spokes & axis labels
            for a in 0..<axes {
                var spoke = Path()
                spoke.move(to: center)
                spoke.addLine(to: point(axis: a, radiusFrac: 1.0))
                ctx.stroke(spoke, with: .color(Color.white.opacity(0.12)), lineWidth: 0.8)

                let lblPt = point(axis: a, radiusFrac: 1.24)
                let txt = Text(labels[a]).font(.system(size: 10, weight: .medium)).foregroundColor(.gray)
                ctx.draw(txt, at: lblPt, anchor: .center)
            }

            // Polygons (radii normalized 0..10 -> 0..1)
            func drawPoly(_ vals: [Double], color: Color) {
                guard vals.count == axes else { return }
                var p = Path()
                for a in 0..<axes {
                    let frac = max(0.15, min(1.0, vals[a] / 10.0))
                    let pt = point(axis: a, radiusFrac: frac)
                    if a == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                p.closeSubpath()
                ctx.fill(p, with: .color(color.opacity(0.22)))
                ctx.stroke(p, with: .color(color), lineWidth: 1.8)
            }

            drawPoly(left, color: .cyan)
            drawPoly(right, color: .green)
        }
    }
}

// MARK: - Personalized ANC Test Sheet
struct PersonalAncSheet: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Label(tr("Personalized ANC"), systemImage: "ear.badge.waveform")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.textHi)
                Spacer()
                Button(tr("Close")) {
                    m.cancelPersonalAncTest()
                    dismiss()
                }
            }

            Text(tr("Measures your ear canal acoustics to tailor Active Noise Cancellation depth. Wear both earbuds in a quiet place."))
                .font(.system(size: 12))
                .foregroundColor(.textLo)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack {
                Circle()
                    .fill(m.personalAncStored ? Color.green : Color.gray.opacity(0.4))
                    .frame(width: 8, height: 8)
                Text(m.personalAncStored ? tr("Calibrated profile stored on earbuds") : tr("No calibrated profile stored yet"))
                    .font(.system(size: 12))
                    .foregroundColor(.textHi)
                Spacer()
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))

            if m.personalAncRunning {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(m.personalAncStatus ?? tr("Calibrating Personalized ANC…"))
                        .font(.system(size: 12)).foregroundColor(.accent)
                }
            } else if let st = m.personalAncStatus {
                Text(st)
                    .font(.system(size: 11.5))
                    .foregroundColor(.textLo)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                if m.personalAncRunning {
                    Button(tr("Cancel")) { m.cancelPersonalAncTest() }
                } else {
                    Button(tr("Run calibration")) { m.startPersonalAncTest() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!m.ready)
                    if m.personalAncStored {
                        Button(tr("Apply stored")) { m.applyStoredPersonalAnc() }
                            .disabled(!m.ready)
                    }
                }
                Spacer()
            }
        }
        .padding(20)
        .frame(width: 420)
        .background(Color.bg)
        .preferredColorScheme(.dark)
        .onDisappear { m.cancelPersonalAncTest() }
    }
}
