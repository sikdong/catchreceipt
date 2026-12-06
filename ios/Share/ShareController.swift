import SwiftUI
import UIKit
import UniformTypeIdentifiers

final class ShareController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let provider = (extensionContext?.inputItems as? [NSExtensionItem])?
            .flatMap { $0.attachments ?? [] }
            .first { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        let child = UIHostingController(rootView: ShareForm(provider: provider) { [weak self] saved in
            if saved {
                self?.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            } else {
                self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
            }
        })
        addChild(child)
        child.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(child.view)
        NSLayoutConstraint.activate([
            child.view.topAnchor.constraint(equalTo: view.topAnchor),
            child.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            child.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            child.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        child.didMove(toParent: self)
    }
}

private struct ShareForm: View {
    let provider: NSItemProvider?
    let close: (Bool) -> Void
    @State private var memo = ""
    @State private var jpeg: Data?
    @State private var error: String?
    @State private var saving = false
    @State private var id = UUID()

    var body: some View {
        NavigationStack {
            Form {
                if let jpeg, let preview = UIImage(data: jpeg) {
                    Image(uiImage: preview).resizable().scaledToFit()
                        .frame(maxHeight: 280)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("저장할 이미지")
                } else if error == nil {
                    ProgressView("이미지 불러오는 중")
                }
                Section("메모") {
                    TextField("예: 주말에 만들어 볼 파스타", text: $memo, axis: .vertical)
                        .lineLimit(2...5)
                        .disabled(saving)
                }
                if let error { Text(error).foregroundStyle(.red) }
                if saving { ProgressView("저장 중") }
            }
            .navigationTitle("CatchReceipt에 저장할까요?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { close(false) }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { Task { await save() } }
                        .disabled(jpeg == nil || saving || memo.utf16.count > 1000)
                }
            }
        }
        .task {
            guard jpeg == nil else { return }
            do {
                guard let provider, let type = provider.registeredTypeIdentifiers.first(where: {
                    UTType($0)?.conforms(to: .image) == true
                }) else { throw CaptureError.image }
                let data: Data = try await withCheckedThrowingContinuation { continuation in
                    _ = provider.loadDataRepresentation(forTypeIdentifier: type) { data, error in
                        if let data { continuation.resume(returning: data) }
                        else { continuation.resume(throwing: error ?? CaptureError.image) }
                    }
                }
                jpeg = try CaptureAPI.jpeg(data)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    @MainActor private func save() async {
        guard let jpeg, !saving else { return }
        saving = true
        error = nil
        defer { saving = false }
        do {
            try await CaptureAPI().save(id, memo: memo, jpeg: jpeg)
            close(true)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
