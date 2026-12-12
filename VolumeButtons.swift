import SwiftUI
import AVFoundation
import MediaPlayer

/// Turns the iPhone's side volume buttons into TV volume buttons while the app is open.
///
/// iOS has no public "volume button pressed" event, so this watches the phone's output
/// volume. Each change is reported as one press, and the phone volume is nudged back to
/// the middle whenever it nears either end so presses keep registering. A hidden
/// MPVolumeView in the window suppresses the system volume overlay.
final class VolumeButtons: NSObject, ObservableObject {
    var onPress: ((_ up: Bool) -> Void)?
    let volumeView: MPVolumeView = {
        let view = MPVolumeView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        view.alpha = 0.01   // fully transparent views don't suppress the system overlay
        view.isUserInteractionEnabled = false
        return view
    }()
    private let session = AVAudioSession.sharedInstance()
    private var observation: NSKeyValueObservation?
    private var last: Float = 0.5
    private var resetting = false

    func start() {
        guard observation == nil else { return }
        // Ambient + mix: doesn't stop music or other audio playing on the phone.
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)
        last = session.outputVolume
        observation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let value = change.newValue else { return }
            DispatchQueue.main.async { self?.changed(to: value) }
        }
        // The slider inside MPVolumeView is only ready once it's in a window.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.recenterIfNeeded() }
    }

    func stop() {
        observation?.invalidate(); observation = nil
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func changed(to value: Float) {
        defer { last = value }
        if resetting {
            if abs(value - 0.5) < 0.02 { resetting = false }
            return
        }
        guard abs(value - last) > 0.001 else { return }
        onPress?(value > last)
        last = value
        recenterIfNeeded()
    }

    private func recenterIfNeeded() {
        let value = session.outputVolume
        guard value < 0.25 || value > 0.75,
              let slider = volumeView.subviews.compactMap({ $0 as? UISlider }).first else { return }
        resetting = true
        slider.value = 0.5
        // Don't let a missed notification leave presses ignored.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            self.resetting = false
            self.last = self.session.outputVolume
        }
    }
}

/// Places the hidden MPVolumeView in the view hierarchy.
struct VolumeViewHost: UIViewRepresentable {
    let view: MPVolumeView
    func makeUIView(context: Context) -> MPVolumeView { view }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}
