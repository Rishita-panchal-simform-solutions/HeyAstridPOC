import UIKit
import BNBSdkApi
import BNBSdkCore

class SkinToneViewController: UIViewController {
    
    // MARK: - UI Properties
    private let effectView = EffectPlayerView()
    private let resultContainer = UIView()
    private let skinToneLabel = UILabel()
    private let skinToneColorView = UIView()
    private let hexCodeLabel = UILabel()
    private let skinTypeLabel = UILabel()
    private let detectButton = UIButton(type: .system)
    private let toneHistoryStack = UIStackView()
    
    // MARK: - Banuba Properties
    private var cameraDevice: CameraDevice!
    private var player: Player?
    private var currentEffect: BNBEffect?
    
    // MARK: - Skin Tone Data
    private var detectedSkinTones: [SkinToneResult] = []
    
    private let skinToneCategories: [(name: String, range: ClosedRange<Int>, description: String)] = [
        ("Very Fair", 0...15, "Type I - Very light, always burns"),
        ("Fair", 16...30, "Type II - Light, burns easily"),
        ("Light", 31...45, "Type III - Light-medium, sometimes burns"),
        ("Medium", 46...60, "Type IV - Medium, rarely burns"),
        ("Tan", 61...75, "Type V - Medium-dark, very rarely burns"),
        ("Dark", 76...90, "Type VI - Dark, never burns"),
        ("Very Dark", 91...100, "Type VI+ - Very dark skin")
    ]
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        
        cameraDevice = CameraDevice(cameraMode: .FrontCameraSession, captureSessionPreset: .hd1280x720)
        
        setupUI()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        view.layoutIfNeeded()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        setupPlayer()
        cameraDevice.start()
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        cameraDevice.stop()
        player?.stop()
        player = nil
        currentEffect = nil
    }
    
    // MARK: - Setup UI
    private func setupUI() {
        title = "Skin Tone Detection"
        view.backgroundColor = .black
        
        // Effect View
        effectView.translatesAutoresizingMaskIntoConstraints = false
        effectView.layer.cornerRadius = 20
        effectView.layer.masksToBounds = true
        effectView.contentMode = .scaleAspectFill
        effectView.backgroundColor = .darkGray
        view.addSubview(effectView)
        
        // Result Container
        resultContainer.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        resultContainer.layer.cornerRadius = 16
        resultContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(resultContainer)
        
        // Skin Tone Color View (shows detected color)
        skinToneColorView.backgroundColor = .gray
        skinToneColorView.layer.cornerRadius = 40
        skinToneColorView.layer.borderWidth = 3
        skinToneColorView.layer.borderColor = UIColor.white.cgColor
        skinToneColorView.translatesAutoresizingMaskIntoConstraints = false
        resultContainer.addSubview(skinToneColorView)
        
        // Skin Tone Label
        skinToneLabel.text = "Tap to detect"
        skinToneLabel.textColor = .white
        skinToneLabel.font = UIFont.systemFont(ofSize: 22, weight: .bold)
        skinToneLabel.textAlignment = .center
        skinToneLabel.translatesAutoresizingMaskIntoConstraints = false
        resultContainer.addSubview(skinToneLabel)
        
        // Hex Code Label
        hexCodeLabel.text = "#------"
        hexCodeLabel.textColor = .lightGray
//        hexCodeLabel.font = UIFont.monospacedSystemFont(ofSize: 16, weight: .medium)
        hexCodeLabel.textAlignment = .center
        hexCodeLabel.translatesAutoresizingMaskIntoConstraints = false
        resultContainer.addSubview(hexCodeLabel)
        
        // Skin Type Label
        skinTypeLabel.text = "Position your face in the frame"
        skinTypeLabel.textColor = .lightGray
        skinTypeLabel.font = UIFont.systemFont(ofSize: 14, weight: .regular)
        skinTypeLabel.textAlignment = .center
        skinTypeLabel.numberOfLines = 2
        skinTypeLabel.translatesAutoresizingMaskIntoConstraints = false
        resultContainer.addSubview(skinTypeLabel)
        
        // Detect Button
        detectButton.setTitle("Detect Skin Tone", for: .normal)
        detectButton.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        detectButton.backgroundColor = .systemBlue
        detectButton.setTitleColor(.white, for: .normal)
        detectButton.layer.cornerRadius = 25
        detectButton.translatesAutoresizingMaskIntoConstraints = false
        detectButton.addTarget(self, action: #selector(detectSkinTone), for: .touchUpInside)
        view.addSubview(detectButton)
        
        // History Stack
        toneHistoryStack.axis = .horizontal
        toneHistoryStack.spacing = 8
        toneHistoryStack.distribution = .fillEqually
        toneHistoryStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(toneHistoryStack)
        
        // Add action buttons
        let rotateButton = createActionButton(title: "🔄", action: #selector(rotateCamera))
        let resetButton = createActionButton(title: "🔄", action: #selector(resetDetection))
        resetButton.setTitle("Reset", for: .normal)
        resetButton.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        
        let buttonStack = UIStackView(arrangedSubviews: [rotateButton])
        buttonStack.axis = .horizontal
        buttonStack.spacing = 20
        buttonStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(buttonStack)
        
        // Constraints
        NSLayoutConstraint.activate([
            effectView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            effectView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            effectView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            effectView.heightAnchor.constraint(equalTo: view.heightAnchor, multiplier: 0.45),
            
            resultContainer.topAnchor.constraint(equalTo: effectView.bottomAnchor, constant: 15),
            resultContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            resultContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            skinToneColorView.topAnchor.constraint(equalTo: resultContainer.topAnchor, constant: 20),
            skinToneColorView.centerXAnchor.constraint(equalTo: resultContainer.centerXAnchor),
            skinToneColorView.widthAnchor.constraint(equalToConstant: 80),
            skinToneColorView.heightAnchor.constraint(equalToConstant: 80),
            
            skinToneLabel.topAnchor.constraint(equalTo: skinToneColorView.bottomAnchor, constant: 12),
            skinToneLabel.leadingAnchor.constraint(equalTo: resultContainer.leadingAnchor, constant: 16),
            skinToneLabel.trailingAnchor.constraint(equalTo: resultContainer.trailingAnchor, constant: -16),
            
            hexCodeLabel.topAnchor.constraint(equalTo: skinToneLabel.bottomAnchor, constant: 4),
            hexCodeLabel.leadingAnchor.constraint(equalTo: resultContainer.leadingAnchor, constant: 16),
            hexCodeLabel.trailingAnchor.constraint(equalTo: resultContainer.trailingAnchor, constant: -16),
            
            skinTypeLabel.topAnchor.constraint(equalTo: hexCodeLabel.bottomAnchor, constant: 8),
            skinTypeLabel.leadingAnchor.constraint(equalTo: resultContainer.leadingAnchor, constant: 16),
            skinTypeLabel.trailingAnchor.constraint(equalTo: resultContainer.trailingAnchor, constant: -16),
            skinTypeLabel.bottomAnchor.constraint(equalTo: resultContainer.bottomAnchor, constant: -20),
            
            detectButton.topAnchor.constraint(equalTo: resultContainer.bottomAnchor, constant: 15),
            detectButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            detectButton.widthAnchor.constraint(equalToConstant: 200),
            detectButton.heightAnchor.constraint(equalToConstant: 50),
            
            toneHistoryStack.topAnchor.constraint(equalTo: detectButton.bottomAnchor, constant: 15),
            toneHistoryStack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toneHistoryStack.heightAnchor.constraint(equalToConstant: 30),
            
            buttonStack.topAnchor.constraint(equalTo: toneHistoryStack.bottomAnchor, constant: 10),
            buttonStack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            buttonStack.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10)
        ])
    }
    
    private func createActionButton(title: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 24)
        button.backgroundColor = UIColor.white.withAlphaComponent(0.2)
        button.layer.cornerRadius = 22
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 44).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }
    
    // MARK: - Player Setup
    private func setupPlayer() {
        player?.stop()
        player = nil
        
        player = Player()
        let cameraInput = Camera(cameraDevice: cameraDevice)
        player?.use(input: cameraInput, outputs: [effectView])
        player?.play()
        
        // Load skin detection effect
        currentEffect = player?.load(effect: "SkinTone")
        
        if currentEffect == nil {
            print("SkinTone effect not found - using camera only")
        }
    }
    
    // MARK: - Skin Tone Detection
    @objc private func detectSkinTone() {
        detectButton.isEnabled = false
        detectButton.setTitle("Detecting...", for: .normal)
        
        // Capture current frame for analysis
        let imageOutput = Frame<UIImage>() { [weak self] image in
            guard let self = self, let image = image else {
                DispatchQueue.main.async {
                    self?.resetDetectButton()
                }
                return
            }
            
            DispatchQueue.main.async {
                self.analyzeSkinTone(from: image)
            }
        }
        
        player?.use(outputs: [effectView, imageOutput])
    }
    
    private func analyzeSkinTone(from image: UIImage) {
        guard let cgImage = image.cgImage else {
            resetDetectButton()
            return
        }
        
        // Get skin tone from face region (center of image, assuming face is centered)
        let skinColor = extractSkinColor(from: cgImage)
        
        if let color = skinColor {
            let result = SkinToneResult(color: color, timestamp: Date())
            detectedSkinTones.append(result)
            
            // Update UI
            updateUIWithSkinTone(result)
            addToHistory(color: color)
        } else {
            skinToneLabel.text = "No face detected"
            skinTypeLabel.text = "Please position your face in the frame"
        }
        
        resetDetectButton()
        player?.use(outputs: [effectView])
    }
    
    private func extractSkinColor(from cgImage: CGImage) -> UIColor? {
        let width = cgImage.width
        let height = cgImage.height
        
        // Sample from center region (face area)
        let centerX = width / 2
        let centerY = height / 2
        let sampleSize = min(width, height) / 4
        
        let startX = max(0, centerX - sampleSize / 2)
        let startY = max(0, centerY - sampleSize / 2)
        let endX = min(width, centerX + sampleSize / 2)
        let endY = min(height, centerY + sampleSize / 2)
        
        guard let dataProvider = cgImage.dataProvider,
              let data = dataProvider.data,
              let bytes = CFDataGetBytePtr(data) else {
            return nil
        }
        
        let bytesPerPixel = cgImage.bitsPerPixel / 8
        let bytesPerRow = cgImage.bytesPerRow
        
        var totalR: CGFloat = 0
        var totalG: CGFloat = 0
        var totalB: CGFloat = 0
        var sampleCount: CGFloat = 0
        
        // Sample pixels in the center region
        for y in stride(from: startY, to: endY, by: 4) {
            for x in stride(from: startX, to: endX, by: 4) {
                let offset = y * bytesPerRow + x * bytesPerPixel
                
                let r = CGFloat(bytes[offset]) / 255.0
                let g = CGFloat(bytes[offset + 1]) / 255.0
                let b = CGFloat(bytes[offset + 2]) / 255.0
                
                // Filter for skin-like colors (basic heuristic)
                if isSkinColor(r: r, g: g, b: b) {
                    totalR += r
                    totalG += g
                    totalB += b
                    sampleCount += 1
                }
            }
        }
        
        guard sampleCount > 100 else {
            return nil // Not enough skin pixels found
        }
        
        let avgR = totalR / sampleCount
        let avgG = totalG / sampleCount
        let avgB = totalB / sampleCount
        
        return UIColor(red: avgR, green: avgG, blue: avgB, alpha: 1.0)
    }
    
    private func isSkinColor(r: CGFloat, g: CGFloat, b: CGFloat) -> Bool {
        // Basic skin color detection heuristic
        // Skin tones typically have R > G > B with certain ratios
        
        let isRGBOrdered = r > g && g > b
        let hasMinBrightness = r > 0.2 && g > 0.1 && b > 0.05
        let hasMaxBrightness = r < 0.95 && g < 0.9 && b < 0.85
        let ratioCheck = (r - g) < 0.3 && (g - b) < 0.3
        
        // Additional check: not too saturated (avoid red lips, etc.)
        let max = Swift.max(r, g, b)
        let min = Swift.min(r, g, b)
        let saturation = max > 0 ? (max - min) / max : 0
        let notTooSaturated = saturation < 0.5
        
        return (isRGBOrdered || (r > b && g > b)) && hasMinBrightness && hasMaxBrightness && ratioCheck && notTooSaturated
    }
    
    private func updateUIWithSkinTone(_ result: SkinToneResult) {
        skinToneColorView.backgroundColor = result.color
        
        // Get hex code
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        result.color.getRed(&r, green: &g, blue: &b, alpha: &a)
        
        let hexCode = String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
        hexCodeLabel.text = hexCode
        
        // Calculate skin tone index (0-100 based on luminance)
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        let skinToneIndex = Int((1 - luminance) * 100)
        
        // Find category
        for category in skinToneCategories {
            if category.range.contains(skinToneIndex) {
                skinToneLabel.text = category.name
                skinTypeLabel.text = category.description
                break
            }
        }
    }
    
    private func addToHistory(color: UIColor) {
        // Limit history to 5 items
        if toneHistoryStack.arrangedSubviews.count >= 5 {
            if let first = toneHistoryStack.arrangedSubviews.first {
                toneHistoryStack.removeArrangedSubview(first)
                first.removeFromSuperview()
            }
        }
        
        let historyView = UIView()
        historyView.backgroundColor = color
        historyView.layer.cornerRadius = 15
        historyView.layer.borderWidth = 2
        historyView.layer.borderColor = UIColor.white.cgColor
        historyView.translatesAutoresizingMaskIntoConstraints = false
        historyView.widthAnchor.constraint(equalToConstant: 30).isActive = true
        
        toneHistoryStack.addArrangedSubview(historyView)
    }
    
    private func resetDetectButton() {
        detectButton.isEnabled = true
        detectButton.setTitle("Detect Skin Tone", for: .normal)
    }
    
    // MARK: - Actions
    @objc private func rotateCamera() {
        cameraDevice.switchMode()
    }
    
    @objc private func resetDetection() {
        detectedSkinTones.removeAll()
        
        for view in toneHistoryStack.arrangedSubviews {
            toneHistoryStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        
        skinToneColorView.backgroundColor = .gray
        skinToneLabel.text = "Tap to detect"
        hexCodeLabel.text = "#------"
        skinTypeLabel.text = "Position your face in the frame"
    }
    
    // MARK: - Memory Management
    deinit {
        cameraDevice.stop()
        player?.stop()
        print("SkinToneViewController deallocated")
    }
}

// MARK: - Models
struct SkinToneResult {
    let color: UIColor
    let timestamp: Date
    
    var hexCode: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}
