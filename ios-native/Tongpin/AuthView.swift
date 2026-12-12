import SwiftUI

struct AuthView: View {
    @EnvironmentObject var model: AppModel
    @State private var register = false
    @State private var name = ""
    @State private var password = ""
    @State private var server = ""
    @State private var showServer = false
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("同").foregroundColor(.coral)
                    Text("频").foregroundColor(.ink)
                }
                .font(.system(size: 34, weight: .heavy))
                .padding(.top, 70)

                Text("不用一直问“你在哪”\n两个人的位置，自己会说话")
                    .font(.system(size: 14))
                    .foregroundColor(.muted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(6)
                    .padding(.top, 12)

                VStack(spacing: 16) {
                    Picker("", selection: $register) {
                        Text("登录").tag(false)
                        Text("新账号").tag(true)
                    }
                    .pickerStyle(.segmented)

                    VStack(spacing: 12) {
                        TextField("昵称", text: $name)
                            .textFieldStyle(.plain)
                            .padding(13)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.988, green: 0.980, blue: 0.969)))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.lineC, lineWidth: 1))

                        SecureField("密码（至少 4 位）", text: $password)
                            .textFieldStyle(.plain)
                            .padding(13)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.988, green: 0.980, blue: 0.969)))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.lineC, lineWidth: 1))
                    }

                    Button {
                        model.saveServer(server)
                        Task { await model.auth(name: name, password: password, register: register) }
                    } label: {
                        Text(register ? "创建账号" : "进入同频")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.busy)

                    Text(register
                         ? "注册后会得到一个配对码，把它给对方，就能互相看见。"
                         : "用你注册过的昵称和密码登录。")
                        .font(.system(size: 12))
                        .foregroundColor(.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Divider()

                    Button {
                        withAnimation { showServer.toggle() }
                    } label: {
                        HStack {
                            Text("服务器：\(server.isEmpty ? "未设置" : server)")
                                .font(.system(size: 12))
                                .foregroundColor(.muted)
                            Spacer()
                            Image(systemName: showServer ? "chevron.up" : "chevron.down")
                                .font(.system(size: 11))
                                .foregroundColor(.muted)
                        }
                    }

                    if showServer {
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("http://192.168.1.10:5178", text: $server)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(13)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.988, green: 0.980, blue: 0.969)))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.lineC, lineWidth: 1))
                            Text("填你后端服务器地址；手机和电脑同一 Wi-Fi 时用电脑的局域网 IP。")
                                .font(.system(size: 11))
                                .foregroundColor(Color(red: 0.66, green: 0.63, blue: 0.58))
                        }
                    }
                }
                .padding(20)
                .background(
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color.white)
                        .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
                )
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.lineC, lineWidth: 1))
                .padding(.top, 26)
                .padding(.horizontal, 24)

                Text("本应用只在双方各自安装、各自授权后共享位置。\n你的位置不会被任何第三方看到。")
                    .font(.system(size: 11))
                    .foregroundColor(Color(red: 0.66, green: 0.63, blue: 0.58))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.top, 20)
                    .padding(.horizontal, 30)
            }
            .padding(.bottom, 40)
        }
        .onAppear { server = model.server }
        .onChange(of: register) { _ in
            if model.server.isEmpty { server = "" }
        }
        .onSubmit { model.saveServer(server) }
    }
}
