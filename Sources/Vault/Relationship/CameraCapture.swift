import AVFoundation
import SwiftUI
import UIKit

private typealias Room = WatchlinkStyle.Room

/// Several shots in a row, then one "Gönder": the camera stays open between shots,
/// the strip at the bottom collects them, a tap on a thumbnail's ✕ drops one.
struct CameraCapture: View {
    let send: ([UIImage]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var camera = CameraModel()
    @State private var confirmDiscard = false

    static let maxShots = 10

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch camera.status {
            case .ready, .starting:
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()
                    .overlay { if camera.flash { Color.white.opacity(0.6).ignoresSafeArea().allowsHitTesting(false) } }
            case .denied:
                notice("Kamera izni kapalı", "Fotoğraf çekmek için Ayarlar'dan Watchlink'e kamera izni ver.", settings: true)
            case .unavailable:
                notice("Kamera yok", "Bu cihazda kullanılabilir bir kamera bulunamadı.", settings: false)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .task { await camera.start() }
        .onDisappear { camera.stop() }
        .sensoryFeedback(.impact(weight: .light), trigger: camera.shots.count)
        .confirmationDialog("Çektiğin fotoğraflar silinsin mi?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Sil ve kapat", role: .destructive) { dismiss() }
            Button("Vazgeç", role: .cancel) { }
        }
        .statusBarHidden()
    }

    private var topBar: some View {
        HStack {
            Button {
                if camera.shots.isEmpty { dismiss() } else { confirmDiscard = true }
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.35), in: Circle())
            }
            .accessibilityLabel("Kapat")
            Spacer()
            if camera.status == .ready {
                Button { camera.flip() } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.35), in: Circle())
                }
                .accessibilityLabel("Kamerayı çevir")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var bottomBar: some View {
        VStack(spacing: 14) {
            if !camera.shots.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(camera.shots) { shot in
                                Image(uiImage: shot.image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 56, height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(alignment: .topTrailing) {
                                        Button { camera.remove(shot.id) } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.body)
                                                .symbolRenderingMode(.palette)
                                                .foregroundStyle(.white, .black.opacity(0.6))
                                        }
                                        .offset(x: 6, y: -6)
                                        .accessibilityLabel("Bu fotoğrafı çıkar")
                                    }
                                    .id(shot.id)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    }
                    .onChange(of: camera.shots.last?.id) { _, id in
                        if let id { withAnimation { proxy.scrollTo(id, anchor: .trailing) } }
                    }
                }
            }
            ZStack {
                if camera.status == .ready || camera.status == .starting {
                    Button { camera.capture() } label: {
                        ZStack {
                            Circle().stroke(.white, lineWidth: 4).frame(width: 74, height: 74)
                            Circle().fill(.white).frame(width: 60, height: 60)
                                .scaleEffect(camera.capturing ? 0.85 : 1)
                        }
                    }
                    .disabled(camera.status != .ready || camera.capturing || camera.shots.count >= Self.maxShots)
                    .opacity(camera.shots.count >= Self.maxShots ? 0.4 : 1)
                    .accessibilityLabel("Fotoğraf çek")
                }

                HStack {
                    Spacer()
                    if !camera.shots.isEmpty {
                        Button {
                            send(camera.shots.map(\.image))
                            dismiss()
                        } label: {
                            HStack(spacing: 6) {
                                Text("Gönder")
                                Text("\(camera.shots.count)")
                                    .font(.footnote.weight(.bold).monospacedDigit())
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Room.cream.opacity(0.25), in: Capsule())
                                Image(systemName: "arrow.up")
                            }
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Room.cream)
                            .padding(.horizontal, 14)
                            .frame(height: 44)
                            .background(Room.sageDeep, in: Capsule())
                        }
                        .accessibilityLabel("\(camera.shots.count) fotoğrafı gönder")
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.trailing, 16)
            }
            .animation(.snappy, value: camera.shots.isEmpty)
        }
        .padding(.bottom, 12)
        .animation(.snappy, value: camera.shots.map(\.id))
    }

    private func notice(_ title: String, _ detail: String, settings: Bool) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "camera").font(.largeTitle).foregroundStyle(.white.opacity(0.7))
            Text(title).font(.headline).foregroundStyle(.white)
            Text(detail).font(.subheadline).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
            if settings, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Ayarlar'ı aç") { UIApplication.shared.open(url) }
                    .buttonStyle(.borderedProminent)
                    .tint(Room.sageDeep)
            }
        }
        .padding(32)
    }
}

/// The capture session and the shots taken so far. Session work runs on its own queue.
@MainActor @Observable
final class CameraModel: NSObject {
    enum Status { case starting, ready, denied, unavailable }

    struct Shot: Identifiable {
        let id = UUID()
        let image: UIImage
    }

    private(set) var status: Status = .starting
    private(set) var shots: [Shot] = []
    private(set) var capturing = false
    private(set) var flash = false

    @ObservationIgnored nonisolated(unsafe) let session = AVCaptureSession()
    @ObservationIgnored nonisolated(unsafe) private let output = AVCapturePhotoOutput()
    @ObservationIgnored private let queue = DispatchQueue(label: "watchlink.camera")
    @ObservationIgnored nonisolated(unsafe) private var input: AVCaptureDeviceInput?
    @ObservationIgnored private var position: AVCaptureDevice.Position = .back

    func start() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { status = .denied; return }
        default:
            status = .denied
            return
        }
        guard let device = Self.device(.back) ?? Self.device(.front) else { status = .unavailable; return }
        position = device.position
        let ok = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            queue.async { [session, output] in
                session.beginConfiguration()
                session.sessionPreset = .photo
                guard let input = try? AVCaptureDeviceInput(device: device),
                      session.canAddInput(input), session.canAddOutput(output) else {
                    session.commitConfiguration()
                    done.resume(returning: false)
                    return
                }
                session.addInput(input)
                session.addOutput(output)
                self.input = input
                session.commitConfiguration()
                session.startRunning()
                done.resume(returning: true)
            }
        }
        status = ok ? .ready : .unavailable
    }

    func stop() {
        queue.async { [session] in if session.isRunning { session.stopRunning() } }
    }

    func flip() {
        let next: AVCaptureDevice.Position = position == .back ? .front : .back
        guard let device = Self.device(next) else { return }
        position = next
        queue.async { [session] in
            guard let newInput = try? AVCaptureDeviceInput(device: device) else { return }
            session.beginConfiguration()
            if let old = self.input { session.removeInput(old) }
            if session.canAddInput(newInput) {
                session.addInput(newInput)
                self.input = newInput
            } else if let old = self.input {
                session.addInput(old)
            }
            session.commitConfiguration()
        }
    }

    func capture() {
        guard status == .ready, !capturing else { return }
        capturing = true
        flash = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            withAnimation(.easeOut(duration: 0.2)) { flash = false }
        }
        queue.async { [output] in
            // The app is portrait only: upright photos, whatever the sensor's own orientation.
            if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    func remove(_ id: UUID) {
        shots.removeAll { $0.id == id }
    }

    private static func device(_ position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }
}

extension CameraModel: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let image = photo.fileDataRepresentation().flatMap(UIImage.init(data:))
        Task { @MainActor in
            self.capturing = false
            if let image, self.shots.count < CameraCapture.maxShots { self.shots.append(Shot(image: image)) }
        }
    }
}

/// The live camera picture.
private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}
