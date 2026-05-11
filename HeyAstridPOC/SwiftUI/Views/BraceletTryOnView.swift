//  BraceletTryOnView.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import SwiftUI
import BNBSdkApi
import BNBSdkCore

// MARK: - Category Tab

enum TryOnCategory: String, CaseIterable {
    case nails     = "Nails"
    case bracelets = "Bracelets"

    var icon: String {
        switch self {
        case .nails:     return "hand.raised.fingers.spread.fill"
        case .bracelets: return "personalhotspot.circle.fill"
        }
    }
}

// MARK: - Nail Color Model

struct NailColor: Identifiable, Hashable {
    let id = UUID()
    let name: String
    /// "R G B A" string sent directly to config.js `applyNailColor`
    let colorString: String
    let gloss: Int
    let swatchColor: Color

    static let catalogue: [NailColor] = [
        NailColor(name: "Classic Red",    colorString: "0.85 0.10 0.10 0.90", gloss: 35,
                  swatchColor: Color(red: 0.85, green: 0.10, blue: 0.10)),
        NailColor(name: "Nude Pink",      colorString: "0.90 0.70 0.65 0.80", gloss: 25,
                  swatchColor: Color(red: 0.90, green: 0.70, blue: 0.65)),
        NailColor(name: "Berry",          colorString: "0.55 0.05 0.30 0.90", gloss: 40,
                  swatchColor: Color(red: 0.55, green: 0.05, blue: 0.30)),
        NailColor(name: "Coral",          colorString: "0.95 0.45 0.35 0.85", gloss: 30,
                  swatchColor: Color(red: 0.95, green: 0.45, blue: 0.35)),
        NailColor(name: "Lavender",       colorString: "0.65 0.55 0.85 0.85", gloss: 30,
                  swatchColor: Color(red: 0.65, green: 0.55, blue: 0.85)),
        NailColor(name: "French White",   colorString: "0.95 0.92 0.90 0.75", gloss: 20,
                  swatchColor: Color(red: 0.95, green: 0.92, blue: 0.90)),
        NailColor(name: "Midnight Blue",  colorString: "0.08 0.10 0.35 0.90", gloss: 45,
                  swatchColor: Color(red: 0.08, green: 0.10, blue: 0.35)),
        NailColor(name: "Emerald",        colorString: "0.10 0.50 0.30 0.85", gloss: 40,
                  swatchColor: Color(red: 0.10, green: 0.50, blue: 0.30)),
        NailColor(name: "Gold Glitter",   colorString: "0.85 0.72 0.25 0.90", gloss: 55,
                  swatchColor: Color(red: 0.85, green: 0.72, blue: 0.25)),
        NailColor(name: "Matte Black",    colorString: "0.08 0.08 0.08 0.92", gloss: 5,
                  swatchColor: Color(red: 0.08, green: 0.08, blue: 0.08)),
    ]
}

// MARK: - Bracelet Item Model

struct BraceletItem: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let jsName: String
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
    @Published var selectedCategory: TryOnCategory = .nails
    @Published var activeNail: NailColor? = nil
    @Published var activeBracelet: BraceletItem? = nil
    @Published var hintText: String = "Show your hand to try on"
    @Published var handDetected: Bool = false

    var callJsMethod: ((String, String) -> Void)?

    // ── Nails ──

    func selectNail(_ nail: NailColor) {
        activeNail = nail
        hintText = "Nails: \(nail.name)"
        callJsMethod?("applyNailColor", nail.colorString)
        callJsMethod?("setNailGloss", "\(nail.gloss)")
    }

    func clearNails() {
        activeNail = nil
        hintText = "Show your hand to try on"
        callJsMethod?("clearNails", "")
    }

    // ── Bracelets ──

    func selectBracelet(_ item: BraceletItem) {
        activeBracelet = item
        hintText = "Wearing: \(item.name)"
        callJsMethod?("applyBracelet", item.jsName)
    }

    func clearBracelet() {
        activeBracelet = nil
        hintText = "Show your hand to try on"
        callJsMethod?("clearBracelet", "")
    }

    // ── All ──

    func clearAll() {
        activeNail = nil
        activeBracelet = nil
        hintText = "Show your hand to try on"
        callJsMethod?("clear", "")
    }
}

// MARK: - 2D Wrist Overlay (UIView)

/// Draws the selected bracelet/watch at the wrist position via CoreGraphics.
final class WristOverlayView: UIView {

    var activeBracelet: BraceletItem? { didSet { setNeedsDisplay() } }
    var handDetected: Bool = false     { didSet { setNeedsDisplay() } }
    var overrideCenter: CGPoint = .zero { didSet { setNeedsDisplay() } }
    var overrideWidth: CGFloat = 0      { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard handDetected, let item = activeBracelet else { return }
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        let W = bounds.width, H = bounds.height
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
            bandPath.lineWidth = 1.5; bandPath.stroke()
            ctx.restoreGState(); ctx.saveGState()
            let fs = bandH * 2.2
            let fr = CGRect(x: cx - fs / 2, y: cy - fs / 2, width: fs, height: fs * 0.85)
            let fp = UIBezierPath(roundedRect: fr, cornerRadius: 6)
            item.uiColor.withAlphaComponent(0.88).setFill(); fp.fill()
            item.uiColor.darker(by: 0.3).setStroke(); fp.lineWidth = 2; fp.stroke()
            UIColor.white.withAlphaComponent(0.7).setStroke(); ctx.setLineWidth(1.2)
            ctx.move(to: CGPoint(x: cx, y: fr.minY + 4))
            ctx.addLine(to: CGPoint(x: cx, y: cy - bandH * 0.3))
            ctx.move(to: CGPoint(x: cx, y: cy + bandH * 0.1))
            ctx.addLine(to: CGPoint(x: cx + fs * 0.25, y: fr.midY))
            ctx.strokePath()

        case .thickRing:
            let p = UIBezierPath(roundedRect: bandRect, cornerRadius: corner)
            item.uiColor.withAlphaComponent(0.90).setFill(); p.fill()
            item.uiColor.darker(by: 0.2).setStroke(); p.lineWidth = 1.5; p.stroke()

        case .thinRing:
            let p = UIBezierPath(roundedRect: bandRect, cornerRadius: corner)
            item.uiColor.withAlphaComponent(0.85).setFill(); p.fill()
            item.uiColor.darker(by: 0.2).setStroke(); p.lineWidth = 1; p.stroke()

        case .beaded:
            let bd = bandH
            let bc = max(1, Int(bandW / (bd * 1.25)))
            let sp = bandW / CGFloat(bc)
            let sx = cx - bandW / 2 + sp / 2
            for i in 0..<bc {
                let bx = sx + CGFloat(i) * sp
                let br = CGRect(x: bx - bd / 2, y: cy - bd / 2, width: bd, height: bd)
                item.uiColor.withAlphaComponent(0.9).setFill()
                UIBezierPath(ovalIn: br).fill()
                item.uiColor.darker(by: 0.25).setStroke()
                let bp = UIBezierPath(ovalIn: br); bp.lineWidth = 1; bp.stroke()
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
        context.coordinator.overlayView?.activeBracelet = viewModel.activeBracelet
    }

    func makeCoordinator() -> Coordinator { Coordinator(viewModel: viewModel) }

    static func dismantleUIViewController(
        _ vc: BanubaPlayerViewController, coordinator: Coordinator) {
        coordinator.tearDown()
    }

    // MARK: Coordinator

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
            viewModel.callJsMethod = { [weak self] method, params in
                self?.currentEffect?.callJsMethod(method, params: params)
            }
        }

        func setupPlayer(in effectView: EffectPlayerView,
                         overlay: WristOverlayView) {
            guard !isSetUp else { return }
            isSetUp = true
            overlayView = overlay

            cameraDevice = CameraDevice(
                cameraMode: .BackCameraSession,
                captureSessionPreset: .hd1280x720)
            player      = Player()
            cameraInput = Camera(cameraDevice: cameraDevice!)
            player?.use(input: cameraInput!, outputs: [effectView])
            player?.play()
            player?.effectPlayer.add(self as BNBFrameDataListener)
            cameraDevice?.start()
            currentEffect = player?.load(effect: "WristTryOn")
            print("[BraceletTryOn] Effect loaded: \(String(describing: currentEffect?.name()))")
        }

        func tearDown() {
            player?.effectPlayer.remove(self as BNBFrameDataListener)
            cameraDevice?.stop()
            player?.stop()
            player = nil; cameraInput = nil; cameraDevice = nil; currentEffect = nil
        }

        func onFrameDataProcessed(_ frameData: BNBFrameData?) {
            guard !pendingEval else { return }
            pendingEval = true
            currentEffect?.evalJs("getHandState()", resultCallback: self)
        }

        func onResult(_ result: String) {
            pendingEval = false
            guard let d = result.data(using: .utf8),
                  let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any]
            else { return }

            let detected       = j["detected"]       as? Bool ?? false
            let braceletActive = j["braceletActive"]  as? Bool ?? false

            DispatchQueue.main.async { [weak self] in
                guard let self, let ov = self.overlayView else { return }
                ov.activeBracelet = self.viewModel.activeBracelet
                ov.handDetected   = detected && braceletActive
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

            // Camera + overlay
            BanubaPlayerRepresentable(viewModel: viewModel)
                .ignoresSafeArea()

            // Top bar
            topBar

            // Hand detection badge
            if viewModel.handDetected {
                handDetectedBadge
            }

            // Bottom panel
            bottomPanel
        }
        .ignoresSafeArea()
        .statusBarHidden(true)
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack {
            Button {
                viewModel.clearAll()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { dismiss() }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(.white, Color.black.opacity(0.5))
                    .symbolRenderingMode(.palette)
            }
            .accessibilityLabel("Close")

            Spacer()

            Text("Hand Try-On")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)
                .shadow(radius: 2)

            Spacer()

            // Reset button
            Button {
                withAnimation { viewModel.clearAll() }
            } label: {
                Image(systemName: "arrow.counterclockwise.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.white, Color.black.opacity(0.5))
                    .symbolRenderingMode(.palette)
            }
            .accessibilityLabel("Reset")
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    // MARK: - Hand detected badge

    private var handDetectedBadge: some View {
        VStack {
            Spacer().frame(height: 60)
            HStack(spacing: 6) {
                Circle().fill(Color.green).frame(width: 8, height: 8)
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

    // MARK: - Bottom panel

    private var bottomPanel: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 8) {

                // Hint
                Text(viewModel.hintText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .shadow(radius: 2)

                // Category tabs
                categoryTabs

                // Content depending on selected tab
                switch viewModel.selectedCategory {
                case .nails:
                    nailsRow
                case .bracelets:
                    braceletsRow
                }
            }
            .padding(.bottom, 30)
            .background(
                LinearGradient(
                    colors: [Color.black.opacity(0),
                             Color.black.opacity(0.80)],
                    startPoint: .top, endPoint: .bottom)
            )
        }
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: - Category tabs

    private var categoryTabs: some View {
        HStack(spacing: 0) {
            ForEach(TryOnCategory.allCases, id: \.self) { cat in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.selectedCategory = cat
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: cat.icon)
                            .font(.system(size: 14))
                        Text(cat.rawValue)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(viewModel.selectedCategory == cat ? .white : .white.opacity(0.5))
                    .padding(.vertical, 8)
                    .padding(.horizontal, 16)
                    .background(
                        viewModel.selectedCategory == cat
                        ? Color.white.opacity(0.2)
                        : Color.clear
                    )
                    .cornerRadius(16)
                }
            }
        }
        .padding(.horizontal, 20)
    }

    // MARK: - Nails row

    private var nailsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                // Clear button
                NailSwatchCell(color: .clear, name: "None",
                               isSelected: viewModel.activeNail == nil,
                               isClear: true)
                    .onTapGesture {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                            viewModel.clearNails()
                        }
                    }

                ForEach(NailColor.catalogue) { nail in
                    NailSwatchCell(color: nail.swatchColor, name: nail.name,
                                   isSelected: viewModel.activeNail?.id == nail.id)
                        .onTapGesture {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                                viewModel.selectNail(nail)
                            }
                        }
                        .scaleEffect(viewModel.activeNail?.id == nail.id ? 1.08 : 1.0)
                        .animation(.spring(response: 0.3, dampingFraction: 0.6),
                                   value: viewModel.activeNail?.id)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .frame(height: 90)
    }

    // MARK: - Bracelets row

    private var braceletsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                // Clear button
                BraceletThumbnailCell(
                    item: nil, isSelected: viewModel.activeBracelet == nil, isClear: true)
                    .onTapGesture {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                            viewModel.clearBracelet()
                        }
                    }

                ForEach(BraceletItem.catalogue) { item in
                    BraceletThumbnailCell(item: item,
                                          isSelected: viewModel.activeBracelet?.id == item.id)
                        .onTapGesture {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                                viewModel.selectBracelet(item)
                            }
                        }
                        .scaleEffect(viewModel.activeBracelet?.id == item.id ? 1.08 : 1.0)
                        .animation(.spring(response: 0.3, dampingFraction: 0.6),
                                   value: viewModel.activeBracelet?.id)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .frame(height: 100)
    }
}

// MARK: - Nail Swatch Cell

struct NailSwatchCell: View {
    let color: Color
    let name: String
    let isSelected: Bool
    var isClear: Bool = false

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(isClear ? Color.white.opacity(0.15) : color)
                    .frame(width: 48, height: 48)
                if isClear {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white.opacity(0.7))
                }
            }
            .overlay(
                Circle()
                    .stroke(isSelected ? Color.white : Color.clear, lineWidth: 2.5)
                    .frame(width: 54, height: 54)
            )
            Text(name)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .frame(width: 62)
        .contentShape(Rectangle())
    }
}

// MARK: - Bracelet Thumbnail Cell

struct BraceletThumbnailCell: View {
    let item: BraceletItem?
    let isSelected: Bool
    var isClear: Bool = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(isClear
                          ? (isSelected ? Color.white.opacity(0.25) : Color.white.opacity(0.15))
                          : (isSelected ? (item?.accent.opacity(0.3) ?? Color.clear) : Color.white.opacity(0.15)))
                    .frame(width: 56, height: 56)

                if isClear {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white.opacity(0.7))
                } else if let item {
                    Image(systemName: item.icon)
                        .font(.system(size: 22))
                        .foregroundColor(isSelected ? item.accent : .white)
                }
            }
            .overlay(
                Circle().stroke(
                    isSelected ? (item?.accent ?? .white) : Color.clear,
                    lineWidth: 2.5)
            )
            Text(isClear ? "None" : (item?.name ?? ""))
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