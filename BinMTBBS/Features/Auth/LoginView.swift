import SwiftUI
import UIKit

enum AuthMode: String, CaseIterable, Identifiable {
    case login = "登录"
    case register = "注册"

    var id: String { rawValue }
}

struct LoginView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let reason: String?

    @State private var mode: AuthMode = .login
    @State private var username = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var questionId = 0
    @State private var answer = ""
    @State private var cookieMode = false
    @State private var cookieText = ""

    @State private var registerUsername = ""
    @State private var registerPassword = ""
    @State private var registerPassword2 = ""
    @State private var registerEmail = ""
    @State private var inviteCode = ""

    @State private var isWorking = false
    @State private var errorMessage: String?

    private let questions: [(Int, String)] = [
        (0, "无安全提问"),
        (1, "母亲的名字"),
        (2, "爷爷的名字"),
        (3, "父亲出生的城市"),
        (4, "您其中一位老师的名字"),
        (5, "您个人计算机的型号"),
        (6, "您最喜欢的餐馆名称"),
        (7, "驾驶执照最后四位数字")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    PillTabBar(items: [(AuthMode.login, "登录"), (AuthMode.register, "注册")], selection: Binding(get: { mode }, set: { newValue in
                        withAnimation(.easeInOut(duration: 0.2)) {
                            mode = newValue
                            errorMessage = nil
                        }
                    }))
                    if mode == .login {
                        loginForm
                    } else {
                        registerForm
                    }
                    if let errorMessage = errorMessage {
                        errorBanner(errorMessage)
                    }
                    privacyNote
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(Color.mtBackground.ignoresSafeArea())
            .navigationTitle(mode == .login ? "登录 MT论坛" : "注册账号")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }.disabled(isWorking)
                }
            }
            .interactiveDismissDisabled(isWorking)
            .onAppear {
                username = app.user?.username ?? ""
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.mtAccentGradient)
                    .frame(width: 64, height: 64)
                    .shadow(color: Color.mtAccent.opacity(0.3), radius: 12, x: 0, y: 6)
                Text("MT").font(.system(size: 27, weight: .black, design: .rounded)).foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(mode == .login ? "欢迎来到 MT论坛" : "加入 MT论坛")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(Color.mtText)
                Text(reason ?? (mode == .login ? "登录后即可签到、发帖、回复和私信" : "填写信息并使用邀请码完成注册"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.mtSecondary)
                    .lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
    }

    // MARK: Login

    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            fieldCard {
                inputRow(icon: "person.fill", title: "用户名") {
                    TextField("请输入论坛用户名", text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                }
                DividerLine()
                inputRow(icon: "lock.fill", title: "密码") {
                    HStack(spacing: 8) {
                        Group {
                            if showPassword {
                                TextField("请输入密码", text: $password)
                            } else {
                                SecureField("请输入密码", text: $password)
                            }
                        }
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        Button {
                            showPassword.toggle()
                        } label: {
                            Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                                .font(.system(size: 13.5))
                                .foregroundStyle(Color.mtSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                DividerLine()
                HStack(spacing: 10) {
                    Image(systemName: "questionmark.circle.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mtAccent).frame(width: 22)
                    Text("安全提问").font(.system(size: 13.5, weight: .medium)).foregroundStyle(Color.mtSecondary).frame(width: 62, alignment: .leading)
                    Menu {
                        ForEach(questions, id: \.0) { item in
                            Button(item.1) { questionId = item.0 }
                        }
                    } label: {
                        HStack {
                            Text(questions.first(where: { $0.0 == questionId })?.1 ?? "无安全提问")
                                .font(.system(size: 14.5))
                                .foregroundStyle(Color.mtText)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.mtTertiary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                if questionId != 0 {
                    DividerLine()
                    inputRow(icon: "key.fill", title: "答案") {
                        TextField("请输入安全提问答案", text: $answer)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
            }

            Button {
                Task { await submitLogin() }
            } label: {
                HStack(spacing: 8) {
                    if isWorking && !cookieMode { ProgressView().tint(.white); Text("登录中…") }
                    else { Image(systemName: "arrow.right.circle.fill"); Text("登录") }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(isWorking)

            cookieLoginSection

            HStack(spacing: 6) {
                Image(systemName: "info.circle").font(.system(size: 11.5))
                Text("遇到图形验证码时，可从浏览器复制 Cookie 导入登录。")
                    .font(.system(size: 11.5))
            }
            .foregroundStyle(Color.mtTertiary)
        }
    }

    private var cookieLoginSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { cookieMode.toggle() }
                Haptics.tap()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "key.horizontal.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mtAccent)
                    Text("使用 Cookie 登录").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Color.mtText)
                    Spacer()
                    Image(systemName: cookieMode ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.mtSecondary)
                }
                .padding(.horizontal, 13).padding(.vertical, 11)
                .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
            }
            .buttonStyle(.plain)

            if cookieMode {
                VStack(alignment: .leading, spacing: 9) {
                    Text("在浏览器登录 bbs.binmt.cc 后，复制请求头里的整段 Cookie（包含 cQWy_2132_auth 和 saltkey）粘贴到这里：")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.mtSecondary)
                        .lineSpacing(2)
                    ZStack(alignment: .topLeading) {
                        if cookieText.isEmpty {
                            Text("cQWy_2132_saltkey=…; cQWy_2132_auth=…;")
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundStyle(Color.mtTertiary)
                                .padding(.top, 9).padding(.leading, 5)
                        }
                        TextEditor(text: $cookieText)
                            .font(.system(size: 12.5, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 110)
                    }
                    .padding(8)
                    .background(Color.mtCardAlt, in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                    Button {
                        Task { await submitCookie() }
                    } label: {
                        HStack(spacing: 7) {
                            if isWorking && cookieMode { ProgressView().tint(.white); Text("验证 Cookie…") }
                            else { Image(systemName: "checkmark.shield.fill"); Text("导入 Cookie 并登录") }
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true, height: 42, tint: .mtAccent))
                    .disabled(isWorking || cookieText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(13)
                .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
            }
        }
    }

    // MARK: Register

    private var registerForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            fieldCard {
                inputRow(icon: "person.badge.plus", title: "用户名") {
                    TextField("设置论坛用户名", text: $registerUsername)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                DividerLine()
                inputRow(icon: "lock.fill", title: "密码") {
                    SecureField("设置登录密码", text: $registerPassword)
                        .textContentType(.newPassword)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                DividerLine()
                inputRow(icon: "lock.rotation", title: "确认密码") {
                    SecureField("再次输入密码", text: $registerPassword2)
                        .textContentType(.newPassword)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                DividerLine()
                inputRow(icon: "envelope.fill", title: "邮箱") {
                    TextField("用于找回密码的邮箱", text: $registerEmail)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                DividerLine()
                inputRow(icon: "ticket.fill", title: "邀请码") {
                    TextField("请输入邀请码", text: $inviteCode)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "questionmark.circle.fill").font(.system(size: 13)).foregroundStyle(Color.mtOrange)
                Text("MT论坛注册需要邀请码，可在公告帖中了解获取方式。").font(.system(size: 12)).foregroundStyle(Color.mtSecondary).lineSpacing(1.5)
                Spacer(minLength: 4)
                Button("获取邀请码") {
                    if let url = URL(string: "https://bbs.binmt.cc/thread-43220-1-1.html") {
                        UIApplication.shared.open(url)
                    }
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.mtAccent)
                .buttonStyle(.plain)
            }
            .padding(11)
            .background(Color.mtOrange.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Button {
                Task { await submitRegister() }
            } label: {
                HStack(spacing: 8) {
                    if isWorking { ProgressView().tint(.white); Text("注册中…") }
                    else { Image(systemName: "person.crop.circle.badge.plus"); Text("注册账号") }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(isWorking)

            Text("注册后可能需要邮箱验证；若站点开启邀请注册，请确保邀请码有效。")
                .font(.system(size: 11.5))
                .foregroundStyle(Color.mtTertiary)
                .lineSpacing(2)
        }
    }

    // MARK: Helpers

    private func fieldCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 13)
            .padding(.vertical, 4)
            .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
    }

    private func inputRow<Content: View>(icon: String, title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mtAccent).frame(width: 22)
            Text(title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Color.mtSecondary).frame(width: 62, alignment: .leading)
            content().font(.system(size: 14.5)).foregroundStyle(Color.mtText)
        }
        .padding(.vertical, 12)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 13)).foregroundStyle(Color.mtRed)
            Text(message).font(.system(size: 12.5)).foregroundStyle(Color.mtRed).lineSpacing(2)
            Spacer(minLength: 0)
        }
        .padding(11)
        .background(Color.mtRed.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var privacyNote: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "lock.shield.fill").font(.system(size: 12)).foregroundStyle(Color.mtSecondary).padding(.top, 1)
            Text("账号信息仅用于向 bbs.binmt.cc 提交，本应用不会上传到其他服务器，也不会在本地保存你的密码。")
                .font(.system(size: 11.5))
                .foregroundStyle(Color.mtTertiary)
                .lineSpacing(2)
        }
        .padding(.top, 2)
    }

    // MARK: Actions

    @MainActor
    private func submitLogin() async {
        guard !isWorking else { return }
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !password.isEmpty else { errorMessage = "请输入用户名和密码"; return }
        if questionId != 0 && answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "请输入安全提问答案"; return
        }
        isWorking = true
        errorMessage = nil
        do {
            try await app.login(username: name, password: password, questionId: questionId, answer: answer.trimmingCharacters(in: .whitespacesAndNewlines))
            Haptics.success()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            Haptics.warning()
        }
        isWorking = false
    }

    @MainActor
    private func submitCookie() async {
        guard !isWorking else { return }
        let raw = cookieText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { errorMessage = "请粘贴 Cookie"; return }
        isWorking = true
        errorMessage = nil
        do {
            try await app.loginWithCookie(raw)
            Haptics.success()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            Haptics.warning()
        }
        isWorking = false
    }

    @MainActor
    private func submitRegister() async {
        guard !isWorking else { return }
        let name = registerUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let mail = registerEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = inviteCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !registerPassword.isEmpty else { errorMessage = "请填写用户名和密码"; return }
        guard registerPassword == registerPassword2 else { errorMessage = "两次输入的密码不一致"; return }
        guard mail.contains("@"), mail.contains(".") else { errorMessage = "请输入有效的邮箱地址"; return }
        guard !code.isEmpty else { errorMessage = "请输入邀请码"; return }
        isWorking = true
        errorMessage = nil
        do {
            let message = try await app.register(username: name, password: registerPassword, password2: registerPassword2, email: mail, inviteCode: code)
            Haptics.success()
            if app.isLoggedIn {
                dismiss()
            } else {
                username = name
                password = ""
                mode = .login
                errorMessage = nil
                app.showToast(message.isEmpty ? "注册成功，请登录" : message)
            }
        } catch {
            errorMessage = error.localizedDescription
            Haptics.warning()
        }
        isWorking = false
    }
}
