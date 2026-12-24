import Foundation

private struct HTTPPayload {
    let data: Data
    let response: HTTPURLResponse
}

enum APIClient {
    private static let timeout: TimeInterval = 20

    static func check(provider: APIProvider, key: String) async throws -> ProviderResult {
        switch provider {
        case .deepSeek:
            let payload = try await request(
                url: URL(string: "https://api.deepseek.com/user/balance")!,
                key: key
            )
            try validate(payload)
            return parseDeepSeek(payload.data)

        case .openRouter:
            // Try the requested legacy route first; use the current documented
            // route on 404/405.
            let legacy = try await request(
                url: URL(string: "https://openrouter.ai/api/v1/auth/key")!,
                key: key
            )
            let payload: HTTPPayload
            if legacy.response.statusCode == 404 || legacy.response.statusCode == 405 {
                payload = try await request(
                    url: URL(string: "https://openrouter.ai/api/v1/key")!,
                    key: key
                )
            } else {
                payload = legacy
            }
            try validate(payload)
            return parseOpenRouter(payload.data)

        case .siliconFlow:
            let payload = try await request(
                url: URL(string: "https://api.siliconflow.cn/v1/user/info")!,
                key: key
            )
            try validate(payload)
            return parseSiliconFlow(payload.data)

        case .moonshot:
            let payload = try await request(
                url: URL(string: "https://api.moonshot.cn/v1/users/me/balance")!,
                key: key
            )
            try validate(payload)
            return parseMoonshot(payload.data)

        case .xAI:
            let payload = try await request(
                url: URL(string: "https://api.x.ai/v1/models")!,
                key: key
            )
            try validate(payload)
            return parseModelValidation(payload.data, providerName: "Grok / xAI")

        case .openAI:
            let payload = try await request(
                url: URL(string: "https://api.openai.com/v1/models")!,
                key: key
            )
            try validate(payload)
            return parseModelValidation(payload.data, providerName: "OpenAI")
        }
    }

    private static func request(url: URL, key: String) async throws -> HTTPPayload {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "GET"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIClientError.invalidResponse
        }
        return HTTPPayload(data: data, response: http)
    }

    private static func validate(_ payload: HTTPPayload) throws {
        guard (200...299).contains(payload.response.statusCode) else {
            let serverMessage = extractErrorMessage(payload.data)
            throw APIClientError.http(
                status: payload.response.statusCode,
                message: serverMessage
            )
        }
    }

    private static func jsonObject(_ data: Data) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private static func nestedData(_ root: [String: Any]) -> [String: Any] {
        root["data"] as? [String: Any] ?? root
    }

    private static func string(_ value: Any?) -> String? {
        guard let value = value, !(value is NSNull) else { return nil }
        if CFGetTypeID(value as CFTypeRef) == CFBooleanGetTypeID() {
            return (value as? Bool) == true ? "是" : "否"
        }
        if let string = value as? String { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private static func appendRow(
        _ rows: inout [DisplayRow],
        title: String,
        value: Any?
    ) {
        guard let text = string(value), !text.isEmpty else { return }
        rows.append(DisplayRow(title: title, value: text))
    }

    private static func extractErrorMessage(_ data: Data) -> String? {
        let root = jsonObject(data)
        if let error = root["error"] as? [String: Any] {
            return string(error["message"]) ?? string(error["detail"])
        }
        return string(root["message"]) ?? string(root["detail"])
    }

    private static func parseDeepSeek(_ data: Data) -> ProviderResult {
        let root = jsonObject(data)
        var rows: [DisplayRow] = []
        appendRow(&rows, title: "账户是否可用", value: root["is_available"])

        let balances = root["balance_infos"] as? [[String: Any]] ?? []
        for (index, balance) in balances.enumerated() {
            let currency = string(balance["currency"]) ?? "余额 \(index + 1)"
            appendRow(&rows, title: "\(currency) 总余额", value: balance["total_balance"])
            appendRow(&rows, title: "\(currency) 赠金余额", value: balance["granted_balance"])
            appendRow(&rows, title: "\(currency) 充值余额", value: balance["topped_up_balance"])
        }

        return ProviderResult(
            headline: balances.first.flatMap { string($0["total_balance"]) }.map { "余额 \($0)" } ?? "查询成功",
            subtitle: "DeepSeek 账户余额",
            rows: rows,
            note: rows.isEmpty ? "接口已响应，但未识别到余额字段。请检查服务商返回格式。" : nil
        )
    }

    private static func parseOpenRouter(_ data: Data) -> ProviderResult {
        let root = jsonObject(data)
        let info = nestedData(root)
        var rows: [DisplayRow] = []
        let fields: [(String, String)] = [
            ("label", "Key 名称"),
            ("usage", "累计用量（USD）"),
            ("usage_daily", "今日用量（USD）"),
            ("usage_weekly", "本周用量（USD）"),
            ("usage_monthly", "本月用量（USD）"),
            ("limit", "Key 限额（USD）"),
            ("limit_remaining", "Key 限额剩余（USD）"),
            ("limit_reset", "限额重置周期"),
            ("is_free_tier", "免费层级"),
            ("disabled", "Key 已禁用")
        ]
        for (field, label) in fields {
            appendRow(&rows, title: label, value: info[field])
        }

        let remaining = string(info["limit_remaining"])
        let usage = string(info["usage"])
        return ProviderResult(
            headline: remaining.map { "Key 限额剩余 $\($0)" } ?? "Key 有效",
            subtitle: usage.map { "累计 Key 用量 $\($0) USD" } ?? "OpenRouter Key 信息",
            rows: rows,
            note: "这里显示的是当前 API Key 的用量与限额，不代表 OpenRouter 账户总余额。"
        )
    }

    private static func parseSiliconFlow(_ data: Data) -> ProviderResult {
        let root = jsonObject(data)
        let info = nestedData(root)
        var rows: [DisplayRow] = []
        let candidates: [(String, String)] = [
            ("balance", "账户余额（balance）"),
            ("chargeBalance", "充值余额（chargeBalance）"),
            ("totalBalance", "总余额（totalBalance）"),
            ("charge_balance", "充值余额（charge_balance）"),
            ("total_balance", "总余额（total_balance）"),
            ("available_balance", "可用余额（available_balance）"),
            ("totalUsage", "总用量（totalUsage）"),
            ("total_usage", "总用量（total_usage）")
        ]
        for (field, label) in candidates {
            appendRow(&rows, title: label, value: info[field])
        }
        appendRow(&rows, title: "用户 ID", value: info["id"] ?? info["userId"])

        let headline = string(info["balance"]) ?? string(info["totalBalance"]) ?? "查询成功"
        return ProviderResult(
            headline: headline == "查询成功" ? headline : "账户余额 \(headline)",
            subtitle: "硅基流动账户信息",
            rows: rows,
            note: rows.isEmpty ? "接口已响应，但当前响应中没有识别到常见余额字段。请以服务商控制台为准。" : nil
        )
    }

    private static func parseMoonshot(_ data: Data) -> ProviderResult {
        let root = jsonObject(data)
        let info = nestedData(root)
        var rows: [DisplayRow] = []
        let candidates: [(String, String)] = [
            ("available_balance", "可用余额"),
            ("cash_balance", "现金余额"),
            ("voucher_balance", "代金券余额"),
            ("bonus_balance", "赠送余额"),
            ("currency", "货币单位")
        ]
        for (field, label) in candidates {
            appendRow(&rows, title: label, value: info[field])
        }
        let available = string(info["available_balance"])
        return ProviderResult(
            headline: available.map { "可用余额 \($0)" } ?? "查询成功",
            subtitle: "Moonshot / Kimi 账户余额",
            rows: rows,
            note: rows.isEmpty ? "接口已响应，但未识别到余额字段。请检查服务商当前 API 响应格式。" : nil
        )
    }

    private static func parseModelValidation(_ data: Data, providerName: String) -> ProviderResult {
        let root = jsonObject(data)
        let models = root["data"] as? [[String: Any]] ?? []
        let names = models.prefix(6).compactMap { string($0["id"]) }
        var rows: [DisplayRow] = [DisplayRow(title: "可见模型数量", value: "\(models.count)")]
        if !names.isEmpty {
            rows.append(DisplayRow(title: "部分模型", value: names.joined(separator: "、")))
        }
        return ProviderResult(
            headline: "API Key 验证通过",
            subtitle: "\(providerName) 接口返回 HTTP 2xx",
            rows: rows,
            note: "该服务商未在此工具中提供公开余额查询。验证通过只说明此接口接受了 Key，不代表账户有可用额度或所有模型均有调用权限。"
        )
    }
}

enum APIClientError: LocalizedError {
    case invalidResponse
    case http(status: Int, message: String?)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "服务器返回了无法识别的响应。"
        case .http(let status, let message):
            if let message = message, !message.isEmpty {
                return "HTTP \(status)：\(message)"
            }
            return "HTTP \(status)：请求失败，请检查 Key、权限或服务商状态。"
        }
    }
}
