import SwiftUI
import AVKit

@main
struct JoksXtreamApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct Channel: Identifiable {
    let id = UUID()
    let name: String
    let url: String
    let logo: String
}

struct ContentView: View {
    @State private var server = ""
    @State private var username = ""
    @State private var password = ""
    @State private var anyURL = ""
    @State private var channels: [Channel] = []
    @State private var error = ""
    @State private var isLoading = false
    @State private var showPlayer = false
    @State private var selectedURL = ""
    @State private var selectedName = ""

    var body: some View {
        NavigationView {
            VStack(spacing: 14) {
                Text("JOKS UNIVERSAL").font(.largeTitle).bold().foregroundColor(.purple)
                
                // Xtream
                TextField("Server - http://host:port", text: $server).textFieldStyle(RoundedBorderTextFieldStyle()).autocapitalization(.none)
                TextField("Username", text: $username).textFieldStyle(RoundedBorderTextFieldStyle()).autocapitalization(.none)
                TextField("Password", text: $password).textFieldStyle(RoundedBorderTextFieldStyle()).autocapitalization(.none)
                Button("دخول Xtream - اي سيرفر") { loginXtream() }.buttonStyle(.borderedProminent)

                Divider().padding(.vertical, 4)
                
                // Universal
                Text("او الصق اي لينك هنا - اي صيغة").font(.headline)
                TextField("https://... / .m3u / .m3u8 / .php / .ts / .mp4", text: $anyURL).textFieldStyle(RoundedBorderTextFieldStyle()).autocapitalization(.none)
                Button("شغّل اي لينك") { loadUniversal(urlString: anyURL) }.buttonStyle(.bordered)

                if isLoading { ProgressView("جاري التحميل...") }
                if !error.isEmpty { Text(error).foregroundColor(.red).multilineTextAlignment(.center) }

                List(channels) { ch in
                    Button {
                        selectedURL = ch.url; selectedName = ch.name; showPlayer = true
                    } label: {
                        HStack {
                            Text(ch.name).lineLimit(1)
                            Spacer()
                            Text("▶").foregroundColor(.purple)
                        }
                    }
                }
            }
            .padding()
            .sheet(isPresented: $showPlayer) {
                if let url = URL(string: selectedURL) {
                    VStack {
                        Text(selectedName).bold().padding()
                        VideoPlayer(player: AVPlayer(url: url)).ignoresSafeArea()
                    }
                }
            }
        }
    }

    // MARK: - Xtream
    func loginXtream() {
        var base = server.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.hasSuffix("/") { base.removeLast() }
        if !base.hasPrefix("http") { base = "http://" + base }
        let urlStr = "\(base)/player_api.php?username=\(username)&password=\(password)&action=get_live_streams"
        loadUniversal(urlString: urlStr, isXtream: true, base: base)
    }

    // MARK: - Universal Loader - بيقبل اي صيغة
    func loadUniversal(urlString: String, isXtream: Bool = false, base: String = "") {
        var trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        // لو المستخدم كتب لينك من غير http
        if !trimmed.lowercased().hasPrefix("http") && !trimmed.isEmpty {
            trimmed = "http://" + trimmed
        }
        guard let url = URL(string: trimmed) else { error = "الرابط مش سليم"; return }
        
        // لو ده لينك قناة مباشر - شغله على طول من غير تحميل
        if isDirectStream(urlString: trimmed) {
            channels = [Channel(name: "قناة مباشرة", url: trimmed, logo: "")]
            selectedURL = trimmed; selectedName = "قناة مباشرة"; showPlayer = true
            return
        }

        isLoading = true; error = ""; channels = []
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        req.setValue("*/*", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 30
        
        URLSession.shared.dataTask(with: req) { data, response, err in
            DispatchQueue.main.async {
                isLoading = false
                if let err = err { error = "خطأ: \(err.localizedDescription)"; return }
                guard let data = data else { error = "مفيش بيانات من السيرفر"; return }
                
                // جرب JSON الاول - Xtream
                if let text = String(data: data, encoding: .utf8) {
                    let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if clean.hasPrefix("[") || clean.hasPrefix("{") {
                        parseXtreamJSON(text, base: base)
                        if !channels.isEmpty { return }
                    }
                    // جرب M3U / M3U8 / PHP - كلهم نفس الطريقة
                    parseM3U(text)
                    if !channels.isEmpty { return }
                    // جرب لو النص نفسه لينك واحد
                    if clean.hasPrefix("http") {
                        channels = [Channel(name: "قناة", url: clean, logo: "")]
                        return
                    }
                }
                // لو فشل كل ده، جرب انه ملف فيديو مباشر
                if !channels.isEmpty { return }
                error = "السيرفر رد بس مفيش قنوات - اتأكد ان اللينك بيفتح في المتصفح"
            }
        }.resume()
    }

    func isDirectStream(urlString: String) -> Bool {
        let lower = urlString.lowercased()
        // اي صيغة فيديو مباشرة
        if lower.contains(".m3u8") && !lower.contains("get.php") && !lower.contains("player_api") { return true }
        if lower.hasSuffix(".ts") || lower.hasSuffix(".mp4") || lower.hasSuffix(".mkv") || lower.hasSuffix(".avi") || lower.hasSuffix(".mov") { return true }
        if lower.contains("/live/") || lower.contains("/movie/") || lower.contains("/series/") { return true }
        return false
    }

    func parseM3U(_ text: String) {
        let lines = text.components(separatedBy: .newlines)
        var currentName = "Channel"
        var currentLogo = ""
        var currentGroup = ""
        for line in lines {
            let l = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if l.isEmpty { continue }
            if l.hasPrefix("#EXTINF") {
                if let comma = l.lastIndex(of: ",") {
                    currentName = String(l[l.index(after: comma)...]).trimmingCharacters(in: .whitespaces)
                    if currentName.isEmpty { currentName = "Channel" }
                }
                if let r = l.range(of: "tvg-logo=\"") {
                    let rest = l[r.upperBound...]
                    if let end = rest.firstIndex(of: "\"") { currentLogo = String(rest[..<end]) }
                }
                if let r = l.range(of: "group-title=\"") {
                    let rest = l[r.upperBound...]
                    if let end = rest.firstIndex(of: "\"") { currentGroup = String(rest[..<end]) }
                }
            } else if l.hasPrefix("#") {
                continue // تخطى اي سطر تعليق
            } else if l.lowercased().hasPrefix("http") || l.hasPrefix("/") {
                // اي سطر فيه لينك - مهما كانت صيغته
                let name = currentGroup.isEmpty ? currentName : "\(currentGroup) - \(currentName)"
                channels.append(Channel(name: name, url: l, logo: currentLogo))
                currentName = "Channel"; currentLogo = ""
            }
        }
    }

    func parseXtreamJSON(_ text: String, base: String) {
        guard let data = text.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        for item in arr {
            let name = item["name"] as? String ?? "Channel"
            let id = "\(item["stream_id"] ?? "")"
            if id.isEmpty || id == "<null>" { continue }
            // Xtream بيرجع id بس، احنا بنبني اللينك الكامل
            let url = "\(base)/\(username)/\(password)/\(id)"
            channels.append(Channel(name: name, url: url, logo: item["stream_icon"] as? String ?? ""))
        }
    }
}
