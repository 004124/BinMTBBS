import SwiftUI
import PhotosUI
import UIKit

struct LocalDraft: Codable, Equatable {
    var subject: String = ""
    var message: String = ""
    var tags: String = ""
    var updatedAt: Date = Date()
}

struct ComposeView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let fid: Int
    let forumName: String
    var onPublished: (() -> Void)? = nil

    @State private var subject = ""
    @State private var message = ""
    @State private var tags = ""
    @State private var images: [DraftImage] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var useSignature = true
    @State private var saveAsDraft = false
    @State private var info: ComposeInfo?
    @State private var loadingInfo = false
    @State private var infoError: String?
    @State private var isPublishing = false
    @State private var progressText = ""
    @State private var errorMessage: String?
    @State private var restoredDraft = false

    private var draftKey: String { "mtbbs.localDraft.\(fid)" }

    private var canSubmit: Bool {
        !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !isPublishing
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                forumBanner
                if restoredDraft {
                    draftBanner
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("标题").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mtText)
                        Text("必填").font(.system(size: 11)).foregroundStyle(Color.mtRed)
                        Spacer()
                        Text("\(subject.count)").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(Color.mtTertiary)
                    }
                    TextField("一句话说清楚主题", text: $subject)
                        .font(.system(size: 16, weight: .semibold))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(false)
                        .submitLabel(.next)
                        .padding(.vertical, 2)
                }
                .cardStyle(padding: 13)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("正文").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mtText)
                        Text("支持 BBCode，例如 [b]加粗[/b]").font(.system(size: 11)).foregroundStyle(Color.mtSecondary).lineLimit(1)
                        Spacer()
                    }
                    ZStack(alignment: .topLeading) {
                        if message.isEmpty {
                            Text("详细描述你的内容、步骤或资源…")
                                .font(.system(size: 14.5))
                                .foregroundStyle(Color.mtTertiary)
                                .padding(.top, 9).padding(.leading, 5)
                        }
                        TextEditor(text: $message)
                            .font(.system(size: 15))
                            .lineSpacing(4)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 260)
                    }
                }
                .cardStyle(padding: 13)

                if !images.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            ForEach(images) { draft in
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: draft.preview)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 88, height: 88)
                                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                    Button {
                                        images.removeAll { $0.id == draft.id }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 20))
                                            .foregroundStyle(.white, Color.black.opacity(0.62))
                                    }
                                    .buttonStyle(.plain)
                                    .offset(x: 4, y: -4)
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $pickerItems, maxSelectionCount: 6, matching: .images) {
                            Label("添加图片", systemImage: "photo.on.rectangle.angled")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.mtAccent)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Color.mtAccent.opacity(0.11), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .onChange(of: pickerItems) { items in loadPickerItems(items) }
                        Spacer()
                        if !images.isEmpty {
                            Text("\(images.count) 张待上传").font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary)
                        }
                    }
                    DividerLine()
                    TextField("标签，用英文逗号分隔（可选）", text: $tags)
                        .font(.system(size: 14))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    DividerLine()
                    Toggle(isOn: $useSignature) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("使用个人签名").font(.system(size: 13.5, weight: .medium)).foregroundStyle(Color.mtText)
                            Text("在帖子末尾附加你的签名").font(.system(size: 11)).foregroundStyle(Color.mtSecondary)
                        }
                    }
                    .toggleStyle(SwitchToggleStyle(tint: .mtAccent))
                    DividerLine()
                    Toggle(isOn: $saveAsDraft) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("仅保存为草稿").font(.system(size: 13.5, weight: .medium)).foregroundStyle(Color.mtText)
                            Text("保存到论坛草稿箱，不公开发布").font(.system(size: 11)).foregroundStyle(Color.mtSecondary)
                        }
                    }
                    .toggleStyle(SwitchToggleStyle(tint: .mtAccent))
                }
                .cardStyle(padding: 13)

                if let errorMessage = errorMessage {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12.5)).foregroundStyle(Color.mtRed)
                        Text(errorMessage).font(.system(size: 12.5)).foregroundStyle(Color.mtRed).lineSpacing(2)
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.mtRed.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                Button {
                    Task { await publish() }
                } label: {
                    HStack(spacing: 8) {
                        if isPublishing {
                            ProgressView().tint(.white)
                            Text(progressText.isEmpty ? "处理中…" : progressText)
                        } else {
                            Image(systemName: saveAsDraft ? "tray.and.arrow.down.fill" : "paperplane.fill")
                            Text(saveAsDraft ? "保存草稿" : "发布主题")
                        }
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canSubmit)
                .opacity(canSubmit ? 1 : 0.55)

                Text("发布即表示同意论坛版规。图片会先上传到论坛图床，再以 BBCode 插入正文。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.mtTertiary)
                    .lineSpacing(2)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle(saveAsDraft ? "保存草稿" : "发布新帖")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }.disabled(isPublishing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                if isPublishing {
                    ProgressView().controlSize(.small).tint(.mtAccent)
                } else {
                    Button(saveAsDraft ? "存草稿" : "发布") { Task { await publish() } }
                        .font(.system(size: 14.5, weight: .semibold))
                        .disabled(!canSubmit)
                }
            }
        }
        .interactiveDismissDisabled(isPublishing)
        .task { await prepare() }
        .onChange(of: subject) { _ in saveLocalDraft() }
        .onChange(of: message) { _ in saveLocalDraft() }
        .onChange(of: tags) { _ in saveLocalDraft() }
    }

    // MARK: Sections

    private var forumBanner: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.mtAccentGradient)
                    .frame(width: 44, height: 44)
                Image(systemName: "square.and.pencil").font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(info?.forumName.isEmpty == false ? info!.forumName : forumName)
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(Color.mtText)
                if loadingInfo {
                    Text("正在读取发帖权限…").font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary)
                } else if let infoError = infoError {
                    Text(infoError).font(.system(size: 11.5)).foregroundStyle(Color.mtRed).lineLimit(2)
                } else if let info = info, info.requiresCaptcha {
                    Text("该版块需要验证码").font(.system(size: 11.5)).foregroundStyle(Color.mtOrange)
                } else {
                    Text("请遵守版块规则，勿发布违规内容").font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary)
                }
            }
            Spacer(minLength: 4)
            Button {
                Task { await prepare(force: true) }
            } label: {
                Image(systemName: "arrow.clockwise").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mtSecondary)
                    .frame(width: 32, height: 32).background(Color.mtCardAlt, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(loadingInfo)
        }
        .cardStyle(padding: 12)
    }

    private var draftBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.text.fill").font(.system(size: 12.5)).foregroundStyle(Color.mtOrange)
            Text("已恢复上次未发布的本地草稿").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color.mtSecondary)
            Spacer()
            Button("清空") {
                subject = ""
                message = ""
                tags = ""
                restoredDraft = false
                clearLocalDraft()
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.mtRed)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Color.mtOrange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: Data

    @MainActor
    private func prepare(force: Bool = false) async {
        if loadingInfo { return }
        if info != nil && !force { return }
        loadingInfo = true
        infoError = nil
        if subject.isEmpty && message.isEmpty {
            restoreLocalDraft()
        }
        do {
            let value = try await app.api.fetchComposeInfo(fid: fid, forumName: forumName)
            info = value
        } catch {
            infoError = error.localizedDescription
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                app.openLogin(reason: "登录状态已失效，请重新登录发帖")
            }
        }
        loadingInfo = false
    }

    private func restoreLocalDraft() {
        guard let data = UserDefaults.standard.data(forKey: draftKey),
              let draft = try? JSONDecoder().decode(LocalDraft.self, from: data) else { return }
        guard !(draft.subject.isEmpty && draft.message.isEmpty && draft.tags.isEmpty) else { return }
        subject = draft.subject
        message = draft.message
        tags = draft.tags
        restoredDraft = true
    }

    private func saveLocalDraft() {
        guard !isPublishing else { return }
        let draft = LocalDraft(subject: subject, message: message, tags: tags, updatedAt: Date())
        if draft.subject.isEmpty && draft.message.isEmpty && draft.tags.isEmpty {
            clearLocalDraft()
        } else if let data = try? JSONEncoder().encode(draft) {
            UserDefaults.standard.set(data, forKey: draftKey)
        }
    }

    private func clearLocalDraft() {
        UserDefaults.standard.removeObject(forKey: draftKey)
    }

    private func loadPickerItems(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        pickerItems = []
        Task {
            var loaded: [DraftImage] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    loaded.append(DraftImage(data: data, preview: image))
                }
            }
            await MainActor.run {
                let capacity = max(0, 9 - images.count)
                images.append(contentsOf: loaded.prefix(capacity))
            }
        }
    }

    @MainActor
    private func publish() async {
        guard !isPublishing else { return }
        let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanSubject.isEmpty else { errorMessage = "请填写标题"; return }
        guard !cleanMessage.isEmpty else { errorMessage = "请填写正文"; return }
        guard app.isLoggedIn else {
            errorMessage = "登录状态已失效，请重新登录后再发布"
            return
        }
        isPublishing = true
        errorMessage = nil
        var fullMessage = cleanMessage
        do {
            for (index, draft) in images.enumerated() {
                progressText = "上传图片 \(index + 1)/\(images.count)"
                let uploaded = try await ImageHostClient.shared.upload(imageData: draft.data)
                if !fullMessage.isEmpty { fullMessage += "\n" }
                fullMessage += uploaded.bbcode
            }
            progressText = saveAsDraft ? "保存草稿中…" : "发布中…"
            let result = try await app.api.createThread(
                fid: fid,
                subject: cleanSubject,
                message: fullMessage,
                tags: tags,
                useSignature: useSignature,
                formhash: "",
                saveDraft: saveAsDraft,
                forumName: info?.forumName.isEmpty == false ? info!.forumName : forumName
            )
            clearLocalDraft()
            Haptics.success()
            app.showToast(result.message)
            onPublished?()
            dismiss()
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                errorMessage = "登录状态已失效，请重新登录后再发布（编辑内容已保留）"
                app.openLogin(reason: "登录状态已失效，请重新登录")
            } else {
                errorMessage = error.localizedDescription
                Haptics.warning()
            }
        }
        isPublishing = false
    }
}
