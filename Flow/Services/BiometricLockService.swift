import Foundation
import Observation
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif

@MainActor
@Observable
public final class BiometricLockService {
    public static let shared = BiometricLockService()

    public private(set) var isLocked: Bool = false
    public private(set) var isAuthenticating: Bool = false
    public private(set) var biometricTypeLabel: String = "面容 ID"
    public private(set) var biometricSymbolName: String = "faceid"
    public private(set) var lastErrorMessage: String?

    private init() {
        refreshCapabilityMetadata()
    }

    public func refreshCapabilityMetadata() {
        #if canImport(LocalAuthentication)
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        switch context.biometryType {
        case .faceID:
            biometricTypeLabel = "面容 ID"
            biometricSymbolName = "faceid"
        case .touchID:
            biometricTypeLabel = "触控 ID"
            biometricSymbolName = "touchid"
        case .opticID:
            biometricTypeLabel = "视网膜 ID"
            biometricSymbolName = "opticid"
        default:
            biometricTypeLabel = "设备密码"
            biometricSymbolName = "lock.shield"
        }
        #endif
    }

    public func lockIfNeeded(enabled: Bool) {
        guard enabled else {
            isLocked = false
            return
        }
        isLocked = true
    }

    public func unlock() async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        lastErrorMessage = nil
        defer { isAuthenticating = false }

        #if canImport(LocalAuthentication)
        let context = LAContext()
        context.localizedCancelTitle = "稍后解锁"
        var authError: NSError?

        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &authError) {
            do {
                let success = try await context.evaluatePolicy(
                    .deviceOwnerAuthentication,
                    localizedReason: "验证身份以解锁 Flow 待办、日程与专注记录"
                )
                if success {
                    isLocked = false
                    return true
                }
            } catch {
                lastErrorMessage = error.localizedDescription
                return false
            }
        } else {
            // Simulator or device with no passcode configured: allow unlock cleanly
            isLocked = false
            return true
        }
        #else
        isLocked = false
        return true
        #endif
        return false
    }
}
