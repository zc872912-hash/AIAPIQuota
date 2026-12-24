import SwiftUI

@MainActor
final class QuotaViewModel: ObservableObject {
    @Published var keys: [APIProvider: String] = [:]
    @Published var results: [APIProvider: ProviderResult] = [:]
    @Published var errors: [APIProvider: String] = [:]
    @Published var loading: Set<APIProvider> = []

    init() {
        for provider in APIProvider.allCases {
            do {
                keys[provider] = try KeychainManager.load(for: provider) ?? ""
            } catch {
                keys[provider] = ""
                errors[provider] = error.localizedDescription
            }
        }
    }

    func query(_ provider: APIProvider) async {
        let key = (keys[provider] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            errors[provider] = "请先粘贴 API Key。"
            results[provider] = nil
            return
        }

        loading.insert(provider)
        errors[provider] = nil
        results[provider] = nil
        defer { loading.remove(provider) }

        do {
            try KeychainManager.save(key, for: provider)
            let result = try await APIClient.check(provider: provider, key: key)
            results[provider] = result
        } catch {
            errors[provider] = error.localizedDescription
        }
    }

    func removeKey(_ provider: APIProvider) {
        do {
            try KeychainManager.delete(for: provider)
            keys[provider] = ""
            results[provider] = nil
            errors[provider] = nil
        } catch {
            errors[provider] = error.localizedDescription
        }
    }
}

struct ContentView: View {
    @StateObject private var model = QuotaViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    intro
                    ForEach(APIProvider.allCases) { provider in
                        providerCard(provider)
                    }
                    Text("安全说明：API Key 仅保存在本机 Keychain。查询时由本机直接向对应服务商发送 HTTPS 请求；本应用不设中转服务器，也不会把 Key 写入日志或 UserDefaults。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 8)
                }
                .padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("AI API Quota")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("API 额度查询")
                .font(.title2.bold())
            Text("分别保存各家的 API Key，按需查询余额或验证密钥。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("注意：余额、Key 限额和实际可调用额度不是同一个概念；各服务商的计费与权限规则可能不同。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func providerCard(_ provider: APIProvider) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(provider.title)
                    .font(.headline)
                Spacer()
                if model.loading.contains(provider) {
                    ProgressView()
                }
            }

            Text(provider.endpointHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            SecureField("粘贴 API Key", text: Binding(
                get: { model.keys[provider] ?? "" },
                set: { model.keys[provider] = $0 }
            ))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .textContentType(.password)
            .padding(12)
            .background(Color(uiColor: .tertiarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack(spacing: 10) {
                Button {
                    Task { await model.query(provider) }
                } label: {
                    Label(model.loading.contains(provider) ? "查询中" : "保存并查询", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.loading.contains(provider))

                Button(role: .destructive) {
                    model.removeKey(provider)
                } label: {
                    Image(systemName: "trash")
                        .frame(minWidth: 42)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("删除已保存的 Key")
            }

            if let result = model.results[provider] {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text(result.headline)
                        .font(.title3.bold())
                    Text(result.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ForEach(result.rows) { row in
                        HStack(alignment: .top) {
                            Text(row.title)
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 12)
                            Text(row.value)
                                .multilineTextAlignment(.trailing)
                                .textSelection(.enabled)
                        }
                        .font(.subheadline)
                    }
                    if let note = result.note {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let error = model.errors[provider] {
                Divider()
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
