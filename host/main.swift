// 最小宿主 App：启动后自动聚焦一个输入框，弹出当前键盘（系统键盘或测试键盘）。只用于模拟器截图对照。
import UIKit

final class VC: UIViewController {
    let tf = UITextField()
    /// 键盘 frame（键盘通知里的，屏幕坐标），给 UI 测试找第三方键盘的按键位置用
    let kbLabel = UILabel()
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        tf.borderStyle = .roundedRect
        tf.placeholder = "Type here"
        view.addSubview(tf)
        kbLabel.accessibilityIdentifier = "kbframe"
        kbLabel.font = .systemFont(ofSize: 9); kbLabel.textColor = .clear
        view.addSubview(kbLabel)
        for name in [UIResponder.keyboardDidShowNotification, UIResponder.keyboardDidChangeFrameNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] n in
                guard let f = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
                self?.kbLabel.text = "\(f.minX),\(f.minY),\(f.width),\(f.height)"
            }
        }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        tf.frame = CGRect(x: 20, y: view.safeAreaInsets.top + 40, width: view.bounds.width - 40, height: 44)
        kbLabel.frame = CGRect(x: 20, y: view.safeAreaInsets.top + 90, width: view.bounds.width - 40, height: 12)
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        tf.becomeFirstResponder()
    }
}

final class AD: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = VC()
        w.makeKeyAndVisible()
        window = w
        return true
    }
}

UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(AD.self))
