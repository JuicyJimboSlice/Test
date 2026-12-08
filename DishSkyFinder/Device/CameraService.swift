import AVFoundation
import Combine
import SwiftUI
import UIKit

final class CameraService: ObservableObject {
    enum State: Equatable { case idle, running, failed(String) }
    @Published private(set) var state = State.idle
    /// Field of view along the picture's long side in degrees, and the picture's long and short sides in pixels.
    @Published private(set) var lens = (fov: 65.0, long: 1920.0, short: 1080.0)
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "camera")
    private var configured = false
    private var wanted = false

    func start() {
        wanted = true
        AVCaptureDevice.requestAccess(for: .video) { ok in
            DispatchQueue.main.async {
                guard self.wanted else { return }
                if ok { self.run() } else { self.state = .failed("Camera access is off. Allow it in Settings to see satellites over the live picture.") }
            }
        }
    }

    func stop() {
        wanted = false
        state = .idle
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    private func run() {
        queue.async {
            if !self.configured {
                guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                      let input = try? AVCaptureDeviceInput(device: cam), self.session.canAddInput(input) else {
                    DispatchQueue.main.async { self.state = .failed("The camera isn't available.") }
                    return
                }
                self.session.beginConfiguration()
                if self.session.canSetSessionPreset(.hd1920x1080) { self.session.sessionPreset = .hd1920x1080 }
                self.session.addInput(input)
                self.session.commitConfiguration()
                self.configured = true
                let f = cam.activeFormat, d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
                let w = Double(d.width), h = Double(d.height), fov = Double(f.videoFieldOfView)
                if w > 0, h > 0, fov > 0 { DispatchQueue.main.async { self.lens = (fov, max(w, h), min(w, h)) } }
            }
            self.session.startRunning()
            DispatchQueue.main.async {
                if self.wanted { self.state = .running } else { self.stop() }
            }
        }
    }

    /// Focal length in points for a portrait view that the picture fills.
    func focal(in size: CGSize) -> Double {
        let scale = max(Double(size.width) / lens.short, Double(size.height) / lens.long)
        return lens.long * scale / 2 / tan(lens.fov / 2 * Geo.rad)
    }
}

struct CameraPreview: UIViewRepresentable {
    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.preview.session = session
        v.preview.videoGravity = .resizeAspectFill
        return v
    }
    func updateUIView(_ v: PreviewView, context: Context) {}
}
