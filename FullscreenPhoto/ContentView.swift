import SwiftUI
import PhotosUI

struct ContentView: View {
    @State private var selectedItem: PhotosPickerItem?
    @State private var fullScreenImage: UIImage?
    @State private var showPicker = false

    // 长按 0.6 秒状态
    @State private var isPressing = false
    @State private var pressProgress: CGFloat = 0
    @State private var pressLocation: CGPoint = .zero
    @State private var pressTask: Task<Void, Never>?

    private let longPressDuration: TimeInterval = 0.6
    private let imageFileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return dir.appendingPathComponent("fullscreen_photo.jpg")
    }()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image = fullScreenImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
            } else {
                VStack(spacing: 16) {
                    Text("请选择一张图片铺满全屏")
                        .foregroundColor(.white.opacity(0.75))
                        .font(.subheadline)
                    Button("选择图片") {
                        showPicker = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.white)
                    .foregroundColor(.black)
                }
            }

            // 长按进度圆环
            if isPressing {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.25), lineWidth: 4)
                    Circle()
                        .trim(from: 0, to: pressProgress)
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 64, height: 64)
                .position(pressLocation)
                .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !isPressing {
                        startLongPress(at: value.location)
                    } else {
                        // 手指移动超过 18pt 取消长按
                        let dx = value.location.x - pressLocation.x
                        let dy = value.location.y - pressLocation.y
                        if hypot(dx, dy) > 18 {
                            cancelLongPress()
                        }
                    }
                }
                .onEnded { _ in
                    cancelLongPress()
                }
        )
        .photosPicker(isPresented: $showPicker, selection: $selectedItem, matching: .images)
        .onChange(of: selectedItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let uiImage = UIImage(data: data) {
                    saveImage(uiImage)
                    await MainActor.run {
                        self.fullScreenImage = uiImage
                    }
                }
            }
        }
        .onAppear {
            loadSavedImage()
            if fullScreenImage == nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    showPicker = true
                }
            }
        }
    }

    private func startLongPress(at location: CGPoint) {
        cancelLongPress()
        isPressing = true
        pressLocation = location
        pressProgress = 0

        let start = Date()
        pressTask = Task { @MainActor in
            while !Task.isCancelled {
                let elapsed = Date().timeIntervalSince(start)
                let progress = min(CGFloat(elapsed / longPressDuration), 1.0)
                pressProgress = progress

                if progress >= 1.0 {
                    let generator = UIImpactFeedbackGenerator(style: .medium)
                    generator.impactOccurred()
                    cancelLongPress()
                    showPicker = true
                    break
                }
                try? await Task.sleep(nanoseconds: 16_000_000) // ~60fps
            }
        }
    }

    private func cancelLongPress() {
        pressTask?.cancel()
        pressTask = nil
        isPressing = false
        pressProgress = 0
    }

    private func saveImage(_ image: UIImage) {
        if let data = image.jpegData(compressionQuality: 0.92) {
            try? data.write(to: imageFileURL, options: .atomic)
        }
    }

    private func loadSavedImage() {
        if let data = try? Data(contentsOf: imageFileURL),
           let image = UIImage(data: data) {
            fullScreenImage = image
        }
    }
}
