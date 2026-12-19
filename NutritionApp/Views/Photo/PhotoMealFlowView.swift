import PhotosUI
import SwiftUI

/// Every screen of Take photo, driven by `PhotoMealFlow`. Each dead end offers manual entry.
struct PhotoMealFlowView: View {
    @Environment(AppState.self) private var state
    @Environment(\.openURL) private var openURL

    let flow: PhotoMealFlow
    /// Back to the Take photo / Enter manually choice.
    let onExit: () -> Void
    /// Close Log meal entirely (after saving, or cancelling the review).
    let onDone: () -> Void

    @State private var libraryItem: PhotosPickerItem?

    var body: some View {
        content
            .task { await flow.start() }
            .fullScreenCover(isPresented: capturing) {
                CameraPicker { data in
                    if let data {
                        flow.captured(data)
                    } else {
                        flow.cameraCancelled()
                        onExit()
                    }
                }
                .ignoresSafeArea()
            }
            .onChange(of: libraryItem) { _, item in
                guard let item else { return }
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    libraryItem = nil
                    if let data, let jpeg = PhotoEncoding.jpegData(fromImageData: data) {
                        flow.captured(jpeg)
                    }
                }
            }
    }

    private var capturing: Binding<Bool> {
        Binding(
            get: { flow.state == .capturing },
            set: { _ in }
        )
    }

    @ViewBuilder
    private var content: some View {
        switch flow.state {
        case .checking, .capturing, .finished:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle("Take photo")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { backButton }

        case .analysisUnavailable(let reason):
            ContentUnavailableView {
                Label("Photo analysis isn't available", systemImage: "camera")
            } description: {
                Text(reason)
            } actions: {
                manualButton
            }
            .navigationTitle("Take photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { backButton }

        case .permissionDenied:
            ContentUnavailableView {
                Label("Camera access is off", systemImage: "camera.badge.ellipsis")
            } description: {
                Text("To take meal photos, allow camera access in Settings. You can still enter the meal manually.")
            } actions: {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(SecondaryButtonStyle())
                manualButton
            }
            .navigationTitle("Take photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { backButton }

        case .cameraUnavailable:
            ContentUnavailableView {
                Label("No camera available", systemImage: "camera")
            } description: {
                Text("This device can't take a photo here. Choose a photo of your meal instead, or enter it manually.")
            } actions: {
                PhotosPicker(selection: $libraryItem, matching: .images) {
                    Text("Choose a photo")
                }
                .buttonStyle(SecondaryButtonStyle())
                manualButton
            }
            .navigationTitle("Take photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { backButton }

        case .preview(let photo):
            PhotoStage(photo: photo) {
                Button("Analyze meal") {
                    Task { await flow.analyze() }
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("Retake") { flow.retake() }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .navigationTitle("Your photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { cancelButton }

        case .analyzing(let photo):
            PhotoStage(photo: photo) {
                ProgressView("Finding foods…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                manualButton
            }
            .navigationTitle("Analyzing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { cancelButton }

        case .failed(let photo, let failure):
            PhotoStage(photo: photo) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(failure.title)
                        .font(.headline)
                    Text(failure.message)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                if failure.canRetry {
                    Button("Try again") {
                        Task { await flow.analyze() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                Button("Retake") { flow.retake() }
                    .buttonStyle(SecondaryButtonStyle())
                manualButton
            }
            .navigationTitle("Take photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { cancelButton }

        case .confirming(let photo, let review):
            PhotoConfirmView(
                photo: photo,
                review: review,
                onConfirm: { flow.confirm($0) },
                onRetake: { flow.retake() },
                onManual: { flow.enterManually() },
                onCancel: { flow.cancel(); onDone() }
            )

        case .breakdown(let photo, let draft):
            MealReviewView(
                draft: draft,
                photo: photo,
                onCancel: { flow.cancel(); onDone() },
                onSaved: { flow.finish(); onDone() }
            )

        case .manual(let draft):
            MealReviewView(
                draft: draft,
                onCancel: { flow.cancel(); onDone() },
                onSaved: { flow.finish(); onDone() }
            )
        }
    }

    private var manualButton: some View {
        Button("Enter manually") { flow.enterManually() }
            .buttonStyle(SecondaryButtonStyle())
    }

    @ToolbarContentBuilder
    private var backButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Back") {
                flow.cancel()
                onExit()
            }
        }
    }

    @ToolbarContentBuilder
    private var cancelButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") {
                flow.cancel()
                onDone()
            }
        }
    }
}

/// The photo with actions underneath.
private struct PhotoStage<Actions: View>: View {
    let photo: MealPhoto
    @ViewBuilder let actions: Actions

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                MealPhotoView(photo: photo, maxHeight: 420)
                VStack(spacing: 12) {
                    actions
                }
            }
            .padding(20)
        }
        .background(Theme.screenBackground)
    }
}
