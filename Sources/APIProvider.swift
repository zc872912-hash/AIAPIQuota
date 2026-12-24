import Foundation

enum APIProvider: String, CaseIterable, Identifiable, Hashable {
    case deepSeek
    case openRouter
    case siliconFlow
    case moonshot
    case xAI
    case openAI

    var id: String { rawValue }

    var title: String {
        switch self {
        case .deepSeek: return "DeepSeek"
        case .openRouter: return "OpenRouter"
        case .siliconFlow: return "硅基流动"
        case .moonshot: return "Moonshot / Kimi"
        case .xAI: return "xAI / Grok"
        case .openAI: return "OpenAI"
        }
    }

    var endpointHint: String {
        switch self {
        case .deepSeek: return "GET https://api.deepseek.com/user/balance"
        case .openRouter: return "GET https://openrouter.ai/api/v1/auth/key（兼容旧路径，404/405 时改用 /api/v1/key）"
        case .siliconFlow: return "GET https://api.siliconflow.cn/v1/user/info"
        case .moonshot: return "GET https://api.moonshot.cn/v1/users/me/balance"
        case .xAI: return "GET https://api.x.ai/v1/models（仅验证 Key）"
        case .openAI: return "GET https://api.openai.com/v1/models（仅验证 Key）"
        }
    }

    var keychainAccount: String { rawValue }
}

struct DisplayRow: Identifiable {
    let id = UUID()
    let title: String
    let value: String
}

struct ProviderResult {
    let headline: String
    let subtitle: String
    let rows: [DisplayRow]
    let note: String?
}
