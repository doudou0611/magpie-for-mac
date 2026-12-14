import Foundation

// Test data only. The production view consumes the displayed figures, never
// a second copy of the usage API or its price and aggregation rules.
struct UsageFixture {
    typealias Object = [String: Any]
    let midnight = Calendar.current.startOfDay(for: Date())
    let iso = ISO8601DateFormatter()
    let rows = [
        ("claude", "Claude Code", "claudecode-color", "anthropic", "Anthropic", "Claude Opus 4.6", 52),
        ("codex", "Codex", "codex-color", "openai", "OpenAI", "GPT-5.4", 31),
        ("gemini", "Gemini CLI", "geminicli-color", "google", "Google AI", "Gemini 3 Pro", 17)
    ]

    func report(_ url: URL) -> Object {
        let period = URLComponents(url:url, resolvingAgainstBaseURL:false)?.queryItems?.first { $0.name == "period" }?.value ?? "today"
        let hourly = period == "today" || period == "24h"
        let counts = [8, 5, 2, 3, 1, 0, 5, 7, 15, 21, 24, 12, 9, 19, 29, 32, 22, 15, 12, 18, 27, 21, 8, 5, 12, 14, 9, 24, 16, 8].prefix(hourly ? 24 : (period == "7d" ? 7 : 30))
        func stats(_ n: Int) -> Object {
            ["calls":n,"input":n*3680,"output":n*1270,"cache_read":n*17400,
             "cache_write":n*370,"reasoning":n*220,"unpriced":0,"errors":0,"cost":Double(n)*0.067]
        }
        let calls = counts.reduce(0,+)
        var data = stats(calls)
        data["errors"] = 3
        data["period"] = period
        data["bucket"] = hourly ? "hour" : "day"
        data["series"] = counts.enumerated().map { (i,n) -> Object in
            let time = midnight.addingTimeInterval(TimeInterval(hourly ? i*3600 : (i-counts.count+1)*86400))
            var p = stats(n)
            p["time"] = iso.string(from:time)
            p["label"] = String(i)
            return p
        }
        func group(_ dim: String) -> [Object] {
            var used = 0
            return rows.map { agent, name, icon, provider, vendor, model, weight in
                let id = dim == "agent" ? agent : (dim == "provider" ? provider : model)
                let count = weight == 17 ? calls-used : calls*weight/100
                used += count
                var p = stats(count)
                p["id"] = id
                p["name"] = dim == "agent" ? name : (dim == "provider" ? vendor : model)
                p["icon"] = icon
                p["provider"] = provider
                p["model"] = model
                p["errors"] = weight == 17 ? 3 : 0
                return p
            }
        }
        data["agents"] = group("agent")
        data["models"] = group("model")
        data["providers"] = group("provider")
        data["by"] = ["agent":group("agent"), "provider":group("provider"), "model":group("model")]
        data["path"] = "~/.config/magpie/usage.jsonl"
        data["rows"] = rows.map { agent, name, icon, provider, vendor, model, _ -> Object in
            ["t":iso.string(from:Date()),"agent":agent,"agentName":name,"icon":icon,"provider":provider,
             "providerName":vendor,"model":model,"req":model,"in":3680,"out":1270,"cache_write":370,
             "cache_read":17400,"ms":2800,"status":200,"cost":0.067,"priced":true]
        }
        data["offset"] = 0
        data["total"] = calls
        return data
    }

    func heatmap() -> Object {
        func day(_ i: Int) -> String {
            let date = Calendar.current.date(byAdding:.day, value:-i, to:midnight)!
            return String(iso.string(from:date.addingTimeInterval(43200)).prefix(10))
        }
        let days = (0..<365).reversed().compactMap { i -> Object? in
            let calls = (i*113 + i*i*3 + 5) % 47
            if calls < 8 { return nil }
            return ["date":day(i), "calls":calls, "tokens":calls*38000, "cost":Double(calls)*0.067]
        }
        return ["from":day(364),"to":day(0),"days":days]
    }
}
