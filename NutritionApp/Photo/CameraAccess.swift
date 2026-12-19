import AVFoundation
import UIKit

enum CameraAuthorization: Hashable {
    case notDetermined
    case authorized
    case denied
}

/// Camera availability and permission, behind a protocol so the flow can be tested without a
/// camera and so tests can prove permission is requested only after Take photo.
protocol CameraAccess {
    var isCameraAvailable: Bool { get }
    func authorizationStatus() -> CameraAuthorization
    func requestAccess() async -> Bool
}

struct SystemCameraAccess: CameraAccess {
    var isCameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    func authorizationStatus() -> CameraAuthorization {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .authorized
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func requestAccess() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }
}
