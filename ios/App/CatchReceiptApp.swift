import SwiftUI
import UIKit
import PhotosUI

@main
struct CatchReceiptApp: App {
    var body: some Scene {
        WindowGroup { LibraryView() }
    }
}

private struct LibraryView: View {
    @Environment(\.scenePhase) private var phase
    @State private var captures: [Capture] = []
    @State private var error: String?
    @State private var settings = false
    @State private var selected: PhotosPickerItem?
    @State private var draft: Draft?
    @State private var loadingPhoto = false

    var body: some View {
        NavigationStack {
            List {
                if let error { Text(error).foregroundStyle(.red) }
                if captures.isEmpty && error == nil {
                    ContentUnavailableView("저장한 캡처가 없어요", systemImage: "photo.on.rectangle",
                        description: Text("스크린샷 미리보기에서 공유 버튼을 누르고 CatchReceipt를 선택하세요."))
                }
                if loadingPhoto { ProgressView("사진 불러오는 중") }
                ForEach(captures) { capture in
                    NavigationLink {
                        CaptureEditor(id: capture.id, memo: capture.memo, jpeg: nil) { await reload() }
                    } label: {
                        Label(capture.memo.isEmpty ? "메모 없는 캡처" : capture.memo, systemImage: "photo")
                            .lineLimit(2)
                    }
                }
            }
            .navigationTitle("내 캡처")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { settings = true } label: { Label("서버 설정", systemImage: "gearshape") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    PhotosPicker(selection: $selected, matching: .images) {
                        Label("사진 가져오기", systemImage: "plus")
                    }.disabled(loadingPhoto)
                }
            }
            .refreshable { await reload() }
            .task(id: phase) {
                if phase == .active { await reload() }
            }
            .sheet(isPresented: $settings, onDismiss: { Task { await reload() } }) {
                SettingsView()
            }
            .sheet(item: $draft) { draft in
                NavigationStack {
                    CaptureEditor(id: draft.id, memo: "", jpeg: draft.jpeg) { await reload() }
                }
            }
            .onChange(of: selected) { _, selection in
                guard let selection else { return }
                loadingPhoto = true
                Task {
                    defer { selected = nil; loadingPhoto = false }
                    do {
                        guard let data = try await selection.loadTransferable(type: Data.self) else {
                            throw CaptureError.image
                        }
                        draft = Draft(jpeg: try CaptureAPI.jpeg(data))
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
        }
    }

    @MainActor private func reload() async {
        do {
            let result = try await CaptureAPI().list()
            guard !Task.isCancelled else { return }
            captures = result
            error = nil
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }
}

private struct Draft: Identifiable {
    let id = UUID()
    let jpeg: Data
}

private struct CaptureEditor: View {
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State var memo: String
    let jpeg: Data?
    let saved: () async -> Void
    @State private var image: UIImage?
    @State private var error: String?
    @State private var saving = false

    var body: some View {
        Form {
            if let image {
                Image(uiImage: image).resizable().scaledToFit().accessibilityLabel("스크린샷")
            } else if error == nil {
                ProgressView("이미지 불러오는 중")
            }
            Section("메모") {
                TextField("메모를 입력하세요", text: $memo, axis: .vertical)
                    .lineLimit(3...8)
                    .disabled(saving)
                if memo.utf16.count > 1000 { Text("메모는 1,000자까지 저장할 수 있어요.") }
            }
            if let error { Text(error).foregroundStyle(.red) }
            if saving { ProgressView("저장 중") }
        }
        .navigationTitle(jpeg == nil ? "캡처 상세" : "캡처 저장")
        .navigationBarBackButtonHidden(saving)
        .interactiveDismissDisabled(saving)
        .toolbar {
            if jpeg != nil {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }.disabled(saving)
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("저장") { Task { await save() } }
                    .disabled(saving || memo.utf16.count > 1000)
            }
        }
        .task {
            do {
                if let jpeg { image = UIImage(data: jpeg) }
                else { image = try await CaptureAPI().image(id) }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    @MainActor private func save() async {
        guard !saving else { return }
        saving = true
        error = nil
        defer { saving = false }
        do {
            if let jpeg { try await CaptureAPI().save(id, memo: memo, jpeg: jpeg) }
            else { try await CaptureAPI().edit(id, memo: memo) }
            await saved()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var address = ServerSettings.load()?.address ?? ""
    @State private var token = ServerSettings.load()?.token ?? ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("HTTPS 서버 주소", text: $address)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("접속 토큰", text: $token)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("서버 설정")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") {
                        do {
                            try ServerSettings(address: address.trimmingCharacters(in: .whitespacesAndNewlines),
                                token: token.trimmingCharacters(in: .whitespacesAndNewlines)).save()
                            dismiss()
                        } catch {
                            self.error = error.localizedDescription
                        }
                    }
                }
            }
        }
    }
}
