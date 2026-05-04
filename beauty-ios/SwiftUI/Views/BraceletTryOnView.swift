import SwiftUI
import BNBSdkApi
import BNBSdkCore

// MARK: - Bracelet Item Model

struct BraceletItem: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let jsName: String          // Maps to config.js _accessoryColors key
    let icon: String
    let accent: Color
    let uiColor: UIColor
    let style: BraceletItem.Style

    enum Style { case watch, thickRing, thinRing, beaded }

    static let catalogue: [BraceletItem] = [
        BraceletItem(
            name: "Watch",      jsName: "watch",      icon: "applewatch",
            accent: Color(red: 0.83, green: 0.68, blue: 0.21),
            uiColor: UIColor(red: 0.83, green: 0.68, blue: 0.21, alpha: 1),
            style: .watch),
        BraceletItem(
            name: "Bracelet 1", jsName: "bracelet1",  icon: "link.circle.fill",
            accent: Color(red: 0.75, green: 0.75, blue: 0.75),
            uiColor: UIColor(red: 0.75, green: 0.75, blue: 0.75, alpha: 1),
            style: .thickRing),
        BraceletItem(
            name: "Bracelet 2", jsName: "bracelet2",  icon: "circle.hexagonpath.fill",
            accent: Color(red: 0.94, green: 0.50, blue: 0.35),
            uiColor: UIColor(red: 0.94, green: 0.50, blue: 0.35, alpha: 1),
            style: .thinRing),
        BraceletItem(
            name: "Bracelet 3", jsName: "bracelet3",  icon: "sparkles",
            accent: Color(red: 0.36, green: 0.07, blue: 0.97),
            uiColor: UIColor(red: 0.36, green: 0.07, blue: 0.97, alpha: 1),
            style: .beaded),
    ]
}

// MARK: - View-Model

final class BraceletTryOnViewModel: ObservableObject {
    @Published var activeItem: BraceletItem? = nil
    @Published var hintText: String = "Show your hand to try on accessories"
    @Published var handDetected: Bool = false

    /// Set by Coordinator after the effect is loaded.
    var callJsMethod: ((String, String) -> Void)?

    func select(_ item: BraceletItem) {
        activeItem = item
        hintText = "Wearing: \(item.name)"
        callJsMethod?("applyAccessory", item.jsName)
    }

    func clearSelection() {
        activeItem = nil
        hintText = "Show your hand to try on accessories"
        callJsMethod?("clear", "")
    }
}

// MARK: - 2D Wrist Overlay (UIView)

/// Transparent UIView that draws the selected bracelet/watch accessory
/// at a position in the camera frame. When exact coordinates are not
/// available the overlay centres itself in the view.
final class WristOverlayView: UIView {

    var activeItem: BraceletItem? { didSet { setNeedsDisplay() } }
    var handDetected: Bool = false { didSet { setNeedsDisplay() } }
    /// If > 0, draw at this absolute centre; otherwise default to view centre.
    var overrideCenter: CGPoint = .zero { didSet { setNeedsDisplay() } }
    var overrideWidth: CGFloat = 0      { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard handDetected, let item = activeItem else { return }
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        let W = bounds.width
        let H = bounds.height

        // Use override position if available, otherwise centre
        let cx = overrideCenter.x > 0 ? overrideCenter.x : W * 0.5
        let cy = overrideCenter.y > 0 ? overrideCenter.y : H * 0.45

        let bandW = overrideWidth > 0 ? overrideWidth : min(W, H) * 0.38
        let bandH: CGFloat

        switch item.style {
        case .watch:     bandH = bandW * 0.30
        case .thickRing: bandH = bandW * 0.22
        case .thinRing:  bandH = bandW * 0.12
        case .beaded:    bandH = bandW * 0.18
        }

        let bandRect = CGRect(x: cx - bandW / 2, y: cy - bandH / 2,
                              width: bandW, height: bandH)
        let corner = bandH / 2

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 6,
                      color: UIColor.black.withAlphaComponent(0.45).cgColor)

        switch item.style {
        case .watch:
            let bandPath = UIBezierPath(roundedRect: bandRect, cornerRadius: 5)
            item.uiColor.withAlphaComponent(0.92).setFill()
            bandPath.fill()
            item.uiColor.darker(by: 0.25).setStroke()
            bandPath.lineWidth = 1.5
            bandPath.stroke()

            ctx.restoreGState(); ctx.saveGState()
            let faceSize = bandH * 2.2
            let faceRect = CGRect(x: cx - faceSize / 2, y: cy - faceSize / 2,
                                  width: faceSize, height: faceSize * 0.85)
            let facePath = UIBezierPath(roundedRect: faceRect, cornerRadius: 6)
            item.uiColor.withAlphaComponent(0.88).setFill()
            facePath.fill()
            item.uiColor.darker(by: 0.3).setStroke()
            facePath.lineWidth = 2
            facePath.stroke()
            UIColor.white.withAlphaComponent(0.7).setStroke()
            ctx.setLineWidth(1.2)
            ctx.move(to: CGPoint(x: cx, y: faceRect.minY + 4))
            ctx.addLine(to: CGPoint(x: cx, y: cy - bandH * 0.3))
            ctx.move(to: CGPoint(x: cx, y: cy + bandH * 0.1))
            ctx.addLine(to: CGPoint(x: cx + faceSize * 0.25, y: faceRect.midY))
            ctx.strokePath()

        case .thickRing:
            let path = UIBezierPath(roundedRect: bandRect, cornerRadius: corner)
            item.uiColor.withAlphaComponent(0.90).setFill()
            path.fill()
            item.uiColor.darker(by: 0.2).setStroke()
            path.lineWidth = 1.5
            path.stroke()

        case .thinRing:
            let path = UIBezierPath(roundedRect: bandRect, cornerRadius: corner)
            item.uiColor.withAlphaComponent(0.85).setFill()
            path.fill()
            item.uiColor.darker(by: 0.2).setStroke()
            path.lineWidth = 1
            path.stroke()

        case .beaded:
            let beadDiam  = bandH
            let beadCount = max(1, Int(bandW / (beadDiam * 1.25)))
            let spacing   = bandW / CGFloat(beadCount)
            let startX    = cx - bandW / 2 + spacing / 2
            for i in 0..<beadCount {
                let bx = startX + CGFloat(i) * spacing
                let bead = CGRect(x: bx - beadDiam / 2, y: cy - beadDiam / 2,
                                  width: beadDiam, height: beadDiam)
                item.uiColor.withAlphaComponent(0.9).setFill()
                UIBezierPath(ovalIn: bead).fill()
                item.uiColor.darker(by: 0.25).setStroke()
                let p = UIBezierPath(ovalIn: bead)
                p.lineWidth = 1
                p.stroke()
            }
        }
        ctx.restoreGState()
    }
}

private extension UIColor {
    func darker(by ratio: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: max(r - ratio, 0), green: max(g - ratio, 0),
                       blue: max(b - ratio, 0), alpha: a)
    }
}

// MARK: - Banuba Player ViewController

/// Hosts the Banuba EffectPlayerView for the camera feed and
/// a transparent WristOverlayView on top for the 2D accessory drawing.
final class BanubaPlayerViewController: UIViewController {

    weak var coordinator: BanubaPlayerRepresentable.Coordinator?

    let effectView  = EffectPlayerView()
    let overlayView = WristOverlayView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        for v in [effectView, overlayView] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
            NSLayoutConstraint.activate([
                v.leadingAnchor .constraint(equalTo: view.leadingAnchor),
                v.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                v.topAnchor     .constraint(equalTo: view.topAnchor),
                v.bottomAnchor  .constraint(equalTo: view.bottomAnchor),
            ])
        }
        effectView.contentMode  = .scaleAspectFill
        overlayView.contentMode = .redraw
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.coordinator?.setupPlayer(in: self.effectView,
                                          overlay: self.overlayView)
        }
    }
}

// MARK: - UIViewControllerRepresentable

struct BanubaPlayerRepresentable: UIViewControllerRepresentable {

    @ObservedObject var viewModel: BraceletTryOnViewModel

    func makeUIViewController(context: Context) -> BanubaPlayerViewController {
        let vc = BanubaPlayerViewController()
        vc.coordinator = context.coordinator
        context.coordinator.hostVC = vc
        return vc
    }

    func updateUIViewController(_ vc: BanubaPlayerViewController,
                                context: Context) {
        context.coordinator.overlayView?.activeItem = viewModel.activeItem
    }

    func makeCoordinator() -> Coordinator { Coordinator(viewModel: viewModel) }

    static func dismantleUIViewController(
        _ vc: BanubaPlayerViewController, coordinator: Coordinator) {
        coordinator.tearDown()
    }

    // MARK: Coordinator

    /// Manages the Banuba Player pipeline, loads the WristTryOn effect,
    /// polls hand-detection state each frame, and drives the overlay.
    final class Coordinator: NSObject, BNBFrameDataListener, BNBJsCallback {

        let viewModel: BraceletTryOnViewModel
        weak var hostVC: BanubaPlayerViewController?
        weak var overlayView: WristOverlayView?

        private var player: Player?
        private var cameraDevice: CameraDevice?
        private var cameraInput: Camera?
        private var currentEffect: BNBEffect?
        private var isSetUp = false
        private var pendingEval = false

        init(viewModel: BraceletTryOnViewModel) {
            self.viewModel = viewModel
            super.init()
            // Wire the view-model's fire-and-forget JS caller
            viewModel.callJsMethod = { [weak self] method, params in
                self?.currentEffect?.callJsMethod(method, params: params)
            }
        }

        // ── Setup / Teardown ──────────────────────────────────────────────

        func setupPlayer(in effectView: EffectPlayerView,
                         overlay: WristOverlayView) {
            guard !isSetUp else { return }
            isSetUp = true
            overlayView = overlay

            // Use back camera so the user films their own hand/wrist
            cameraDevice = CameraDevice(
                cameraMode: .BackCameraSession,
                captureSessionPreset: .hd1280x720)

            player      = Player()
            cameraInput = Camera(cameraDevice: cameraDevice!)

            player?.use(input: cameraInput!, outputs: [effectView])
            player?.play()

            // Listen for per-frame callbacks (render thread)
            player?.effectPlayer.add(self as BNBFrameDataListener)

            cameraDevice?.start()

            // Load the WristTryOn effect (config.json + config.js)
            currentEffect = player?.load(effect: "WristTryOn")
            print("[BraceletTryOn] Effect loaded: \(String(describing: currentEffect?.name()))")
        }

        func tearDown() {
            player?.effectPlayer.remove(self as BNBFrameDataListener)
            cameraDevice?.stop()
            player?.stop()
            player       = nil
            cameraInput  = nil
            cameraDevice = nil
            currentEffect = nil
        }

        // ── BNBFrameDataListener ──────────────────────────────────────────

        func onFrameDataProcessed(_ frameData: BNBFrameData?) {
            guard !pendingEval else { return }
            pendingEval = true
            currentEffect?.evalJs("getHandState()", resultCallback: self)
        }

        // ── BNBJsCallback ─────────────────────────────────────────────────

        func onResult(_ result: String) {
            pendingEval = false

            guard let data = result.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data)
                      as? [String: Any]
            else { return }

            let detected    = json["detected"] as? Bool ?? false
            let nailsActive = json["nailsActive"] as? Bool ?? false

            DispatchQueue.main.async { [weak self] in
                guard let self, let ov = self.overlayView else { return }

                ov.activeItem   = self.viewModel.activeItem
                ov.handDetected = detected && nailsActive

                // Update published hand-detected state
                if self.viewModel.handDetected != detected {
                    self.viewModel.handDetected = detected
                }
            }
        }
    }
}

// MARK: - BraceletTryOnView

struct BraceletTryOnView: View {

    @StateObject private var viewModel = BraceletTryOnViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .top) {

            // Full-screen Banuba camera + overlay
            BanubaPlayerRepresentable(viewModel: viewModel)
                .ignoresSafeArea()

            // Top bar
            HStack {
                Button {
                    viewModel.clearSelection()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        dismiss()
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.white, Color.black.opacity(0.5))
                        .symbolRenderingMode(.palette)
                }
                .accessibilityLabel("Close")

                Spacer()

                Text("Try On")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .shadow(radius: 2)

                Spacer()
                Color.clear.frame(width: 32, height: 32)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            // Hand detection indicator
            if viewModel.handDetected && viewModel.activeItem != nil {
                VStack {
                    Spacer()
                        .frame(height: 60)

                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)
                        Text("Hand Detected")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.5))
                    .cornerRadius(12)

                    Spacer()
                }
                .transition(.opacity)
            }

            // Bottom panel
            VStack(spacing: 0) {
                Spacer()

                VStack(spacing: 12) {
                    Text(viewModel.hintText)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .shadow(radius: 2)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(BraceletItem.catalogue) { item in
                                BraceletThumbnailCell(
                                    item: item,
                                    isSelected: viewModel.activeItem?.id == item.id
                                )
                                .onTapGesture {
                                    withAnimation(.spring(response: 0.3,
                                                          dampingFraction: 0.6)) {
                                        viewModel.select(item)
                                    }
                                }
                                .scaleEffect(viewModel.activeItem?.id == item.id
                                             ? 1.08 : 1.0)
                                .animation(.spring(response: 0.3,
                                                   dampingFraction: 0.6),
                                           value: viewModel.activeItem?.id)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                    }
                    .frame(height: 100)
                }
                .padding(.bottom, 30)
                .background(
                    LinearGradient(
                        colors: [Color.black.opacity(0),
                                 Color.black.opacity(0.75)],
                        startPoint: .top, endPoint: .bottom)
                )
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .ignoresSafeArea()
        .statusBarHidden(true)
    }
}

// MARK: - Thumbnail Cell

struct BraceletThumbnailCell: View {
    let item: BraceletItem
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(isSelected ? item.accent.opacity(0.3)
                                     : Color.white.opacity(0.15))
                    .frame(width: 56, height: 56)
                Image(systemName: item.icon)
                    .font(.system(size: 22))
                    .foregroundColor(isSelected ? item.accent : .white)
            }
            .overlay(Circle().stroke(isSelected ? item.accent : Color.clear,
                                     lineWidth: 2.5))
            Text(item.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .frame(width: 72)
        .contentShape(Rectangle())
    }
}

// MARK: - Preview

#Preview { BraceletTryOnView() }

