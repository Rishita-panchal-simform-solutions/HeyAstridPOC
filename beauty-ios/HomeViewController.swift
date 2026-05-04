import UIKit

class HomeViewController: UIViewController {
    
    // MARK: - Properties
    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    
    // Feature list - easy to extend
    private let features: [(title: String, viewController: UIViewController.Type)] = [
        ("Beauty", CameraViewController.self),
        ("Skin Tone Detection", SkinToneViewController.self),
        ("Hand Tracking", CameraViewController.self),
        ("Face Tracking", CameraViewController.self), // Placeholder for future
    ]
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupNavigationBar()
        setupButtons()
    }
    
    // MARK: - UI Setup
    private func setupUI() {
        view.backgroundColor = .white
        
        // Configure scroll view
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        
        // Configure stack view
        stackView.axis = .vertical
        stackView.spacing = 16
        stackView.alignment = .fill
        stackView.distribution = .fillEqually
        stackView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stackView)
        
        // Constraints
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            
            stackView.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 20),
            stackView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 20),
            stackView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -20),
            stackView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -20),
            stackView.widthAnchor.constraint(equalTo: scrollView.widthAnchor, constant: -40)
        ])
    }
    
    private func setupNavigationBar() {
        title = "Features"
        navigationController?.navigationBar.prefersLargeTitles = true
    }
    
    private func setupButtons() {
        for (index, feature) in features.enumerated() {
            let button = createFeatureButton(title: feature.title, tag: index)
            stackView.addArrangedSubview(button)
        }
    }
    
    private func createFeatureButton(title: String, tag: Int) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        button.backgroundColor = UIColor.systemBlue
        button.setTitleColor(.white, for: .normal)
        button.layer.cornerRadius = 12
        button.tag = tag
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 60).isActive = true
        button.addTarget(self, action: #selector(featureButtonTapped(_:)), for: .touchUpInside)
        
        // Add shadow for better UI
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.layer.shadowOpacity = 0.1
        button.layer.shadowRadius = 4
        button.layer.masksToBounds = false
        
        return button
    }
    
    // MARK: - Actions
    @objc private func featureButtonTapped(_ sender: UIButton) {
        let feature = features[sender.tag]
        
        switch feature.title {
        case "Beauty":
            navigateToCameraViewController()
        case "Skin Tone Detection":
            navigateToSkinToneViewController()
        case "Hand Tracking":
            navigateToHandTrackingViewController()
        default:
            showPlaceholderAlert(for: feature.title)
        }
    }
    
    private func navigateToCameraViewController() {
        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        if let cameraVC = storyboard.instantiateViewController(withIdentifier: "CameraViewController") as? CameraViewController {
            navigationController?.pushViewController(cameraVC, animated: true)
        }
    }
    
    private func navigateToSkinToneViewController() {
        let skinToneVC = SkinToneViewController()
        navigationController?.pushViewController(skinToneVC, animated: true)
    }
    
    private func navigateToHandTrackingViewController() {
//        let handTrackingVC = HandTrackingViewController()
//        navigationController?.pushViewController(handTrackingVC, animated: true)
    }
    
    private func showPlaceholderAlert(for featureName: String) {
        let alert = UIAlertController(
            title: "Coming Soon",
            message: "\(featureName) feature is not yet implemented.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    // MARK: - Memory Management
    deinit {
        // Clean up if needed
        print("HomeViewController deallocated")
    }
}
