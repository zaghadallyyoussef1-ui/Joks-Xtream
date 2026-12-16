import SwiftUI
import AVKit

@main
struct JoksXtreamApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
// MARK: - Joks Xtream Models
struct JoksCategory: Identifiable, Decodable, Hashable {
    var id: String { category_id }
    let category_id: String
    let category_name: String
}

struct JoksChannel: Identifiable, Decodable, Hashable {
    var id: Int { stream_id }
    let stream_id: Int
    let name: String
    let stream_icon: String?
    let category_id: String?
    var directUrl: String? = nil
    enum CodingKeys: String, CodingKey { case stream_id, name, stream_icon, category_id }
}

struct EPGItem: Decodable {
    let title: String
    let start: String
    let end: String
    let description: String?
}
struct EPGResponse: Decodable { let epg_listings: [EPGItem]? }

// MARK: - API
class JoksAPI: ObservableObject {
    @Published var categories: [JoksCategory] = []
    @Published var channels: [JoksChannel] = []
    @Published var favorites: [Int] = []
    var server = ""; var username = ""; var password = ""; var isM3U = false
    func baseUrl() -> String { "\(server)/player_api.php?username=\(username)&password=\(password)" }
    func loginXtream(server: String, user: String, pass: String, completion: @escaping (Bool) -> Void) {
        self.server = server.hasPrefix("http") ? server : "http://\(server)"
        self.username = user; self.password = pass; self.isM3U = false
        guard let url = URL(string: "\(baseUrl())&action=get_live_categories") else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data else { DispatchQueue.main.async { completion(false) }; return }
            if let cats = try? JSONDecoder().decode([JoksCategory].self, from: data) {
                DispatchQueue.main.async { self.categories = cats; completion(true) }
                self.loadChannels()
            } else { DispatchQueue.main.async { completion(false) } }
        }.resume()
    }
    func loadChannels() {
        guard let url = URL(string: "\(baseUrl())&action=get_live_streams") else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data, let list = try? JSONDecoder().decode([JoksChannel].self, from: data) else { return }
            DispatchQueue.main.async { self.channels = list }
        }.resume()
    }
    func loadM3U(text: String) {
        isM3U = true; channels = []; categories = []
        var catMap: [String: String] = [:]
        let lines = text.components(separatedBy: .newlines)
        var curName = ""; var curLogo = ""; var curGroup = "قنوات عامة"; var curId = 100000
        for line in lines {
            let l = line.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("#EXTINF") {
                curName = l.components(separatedBy: ",").last ?? "قناة"
                if let r = l.range(of: "tvg-logo=\"") { let s = l[r.upperBound...]; curLogo = String(s.prefix(upTo: s.firstIndex(of: "\"") ?? s.endIndex)) }
                if let r = l.range(of: "group-title=\"") { let s = l[r.upperBound...]; curGroup = String(s.prefix(upTo: s.firstIndex(of: "\"") ?? s.endIndex)) }
                if catMap[curGroup] == nil { catMap[curGroup] = curGroup; categories.append(JoksCategory(category_id: curGroup, category_name: curGroup)) }
            } else if l.hasPrefix("http") {
                curId += 1
                channels.append(JoksChannel(stream_id: curId, name: curName, stream_icon: curLogo, category_id: curGroup, directUrl: l))
            }
        }
    }
    func streamUrl(for ch: JoksChannel) -> String {
        if let u = ch.directUrl { return u }
        return "\(server)/live/\(username)/\(password)/\(ch.stream_id).m3u8"
    }
    func getEPG(for ch: JoksChannel, completion: @escaping ([EPGItem]) -> Void) {
        if isM3U { completion([]); return }
        guard let url = URL(string: "\(baseUrl())&action=get_short_epg&stream_id=\(ch.stream_id)") else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data, let res = try? JSONDecoder().decode(EPGResponse.self, from: data) else { completion([]); return }
            DispatchQueue.main.async { completion(res.epg_listings ?? []) }
        }.resume()
    }
}

// MARK: - Main View
struct ContentView: View {
    @StateObject var api = JoksAPI()
    @AppStorage("j_server") var savedServer = ""
    @AppStorage("j_user") var savedUser = ""
    @AppStorage("j_pass") var savedPass = ""
    @State var isLogged = false
    @State var mode = 0 // 0 = Xtream, 1 = M3U
    @State var m3uUrl = ""
    @State var selectedCategory: String? = nil
    @State var searchText = ""
    @State var showFavsOnly = false
    @State var selectedChannel: JoksChannel? = nil

    var filtered: [JoksChannel] {
        var list = api.channels
        if showFavsOnly { list = list.filter { api.favorites.contains($0.stream_id) } }
        if let cat = selectedCategory { list = list.filter { $0.category_id == cat } }
        if !searchText.isEmpty { list = list.filter { $0.name.localizedCaseInsensitiveContains(searchText) } }
        return list
    }

    var body: some View {
        ZStack {
            // خلفية عشوائية مش سودة سادة
            LinearGradient(colors: [Color(red: 0.04, green: 0.04, blue: 0.08), Color.black], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            Circle().fill(Color.orange.opacity(0.28)).frame(width: 260, height: 260).blur(radius: 60).offset(x: 140, y: -280)
            Circle().fill(Color.purple.opacity(0.22)).frame(width: 220, height: 220).blur(radius: 60).offset(x: -150, y: 80)
            Circle().fill(Color.blue.opacity(0.18)).frame(width: 180, height: 180).blur(radius: 60).offset(x: 120, y: 300)
            if !isLogged { LoginView(api: api, isLogged: $isLogged, server: $savedServer, user: $savedUser, pass: $savedPass, mode: $mode, m3uUrl: $m3uUrl) }
            else {
                VStack(spacing: 0) {
                    HStack {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("JOKS ").font(.system(size: 24, weight: .black)).foregroundColor(.white) + Text("XTREAM").font(.system(size: 24, weight: .black)).foregroundColor(.orange)
                            Text("PREMIUM PLAYER").font(.system(size: 10, weight: .bold)).foregroundColor(.gray).tracking(3)
                        }
                        Spacer()
                        Text("\(filtered.count) قناة").font(.system(size: 11, weight: .bold)).padding(.horizontal, 10).padding(.vertical, 5).background(LinearGradient(colors: [.orange, .pink], startPoint: .leading, endPoint: .trailing)).cornerRadius(20).foregroundColor(.white)
                        Button(action: { showFavsOnly.toggle() }) { Image(systemName: showFavsOnly ? "heart.fill" : "heart").foregroundColor(.orange).font(.title3) }.padding(.leading, 6)
                    }.padding(.horizontal).padding(.top, 10)
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundColor(.gray)
                        TextField("دور على قناة...", text: $searchText).foregroundColor(.white)
                    }.padding(11).background(Color.white.opacity(0.1)).cornerRadius(14).padding(.horizontal).padding(.top, 12)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            CategoryPill(title: "الكل", isSelected: selectedCategory == nil) { selectedCategory = nil }
                            ForEach(api.categories) { cat in CategoryPill(title: cat.category_name, isSelected: selectedCategory == cat.category_id) { selectedCategory = cat.category_id } }
                        }.padding(.horizontal)
                    }.padding(.vertical, 12)
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(filtered) { ch in
                                ChannelRow(channel: ch, isFav: api.favorites.contains(ch.stream_id), api: api) { selectedChannel = ch } onFav: {
                                    if let i = api.favorites.firstIndex(of: ch.stream_id) { api.favorites.remove(at: i) } else { api.favorites.append(ch.stream_id) }
                                }
                            }
                        }.padding(.horizontal).padding(.bottom, 20)
                    }
                }
                .sheet(item: $selectedChannel) { ch in PlayerView(channel: ch, api: api) }
            }
        }
    }
}

struct CategoryPill: View {
    var title: String; var isSelected: Bool; var action: () -> Void
    var body: some View {
        Button(action: action) { Text(title).font(.system(size: 13, weight: .bold)).foregroundColor(isSelected ? .white : .white.opacity(0.8)).padding(.horizontal, 14).padding(.vertical, 8).background(isSelected ? LinearGradient(colors: [.orange, .pink], startPoint: .leading, endPoint: .trailing) : LinearGradient(colors: [Color.white.opacity(0.12)], startPoint: .leading, endPoint: .trailing)).cornerRadius(20) }
    }
}

struct ChannelRow: View {
    var channel: JoksChannel; var isFav: Bool; var api: JoksAPI; var onTap: () -> Void; var onFav: () -> Void
    @State var epg: [EPGItem] = []
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                AsyncImage(url: URL(string: channel.stream_icon ?? "")) { img in img.resizable().scaledToFit() } placeholder: { Image(systemName: "tv").foregroundColor(.orange) }
                    .frame(width: 50, height: 50).background(Color.white.opacity(0.1)).cornerRadius(12)
                VStack(alignment: .leading, spacing: 3) {
                    Text(channel.name).font(.system(size: 15, weight: .semibold)).foregroundColor(.white).lineLimit(1)
                    if let now = epg.first { Text("الآن: \(now.title)").font(.system(size: 11)).foregroundColor(.orange).lineLimit(1); Text("\(now.start) - \(now.end)").font(.system(size: 10)).foregroundColor(.gray) }
                    else { Text(channel.category_id ?? "اضغط للتشغيل").font(.system(size: 11)).foregroundColor(.gray) }
                }
                Spacer()
                Button(action: onFav) { Image(systemName: isFav ? "heart.fill" : "heart").foregroundColor(.orange) }
            }.padding(12).background(Color.white.opacity(0.07)).cornerRadius(16).overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
        }.onAppear { api.getEPG(for: channel) { epg = $0 } }
    }
}

struct LoginView: View {
    @ObservedObject var api: JoksAPI
    @Binding var isLogged: Bool
    @Binding var server: String; @Binding var user: String; @Binding var pass: String
    @Binding var mode: Int; @Binding var m3uUrl: String
    @State var loading = false; @State var error = ""
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Text("JOKS ").font(.system(size: 36, weight: .black)).foregroundColor(.white) + Text("XTREAM").font(.system(size: 36, weight: .black)).foregroundColor(.orange)
            Text("PREMIUM PLAYER").font(.system(size: 11, weight: .bold)).foregroundColor(.gray).tracking(4)
            Text("اتفرج براحتك .. من غير اعلانات ولا تقطيع").foregroundColor(.gray).font(.system(size: 14))
            HStack(spacing: 0) {
                Button(action: { mode = 0 }) { Text("Xtream Codes").frame(maxWidth: .infinity).padding(.vertical, 11).background(mode == 0 ? LinearGradient(colors: [.orange, .pink], startPoint: .leading, endPoint: .trailing) : LinearGradient(colors: [Color.clear], startPoint: .leading, endPoint: .trailing)).cornerRadius(10).foregroundColor(mode == 0 ? .white : .gray).font(.system(size: 14, weight: .bold)) }
                Button(action: { mode = 1 }) { Text("رابط M3U").frame(maxWidth: .infinity).padding(.vertical, 11).background(mode == 1 ? LinearGradient(colors: [.orange, .pink], startPoint: .leading, endPoint: .trailing) : LinearGradient(colors: [Color.clear], startPoint: .leading, endPoint: .trailing)).cornerRadius(10).foregroundColor(mode == 1 ? .white : .gray).font(.system(size: 14, weight: .bold)) }
            }.padding(5).background(Color.white.opacity(0.1)).cornerRadius(14).padding(.horizontal)
            if mode == 0 {
                VStack(spacing: 12) {
                    LoginField(icon: "server.rack", placeholder: "السيرفر - مثال: http://xx.xx.xx.xx:8080", text: $server)
                    LoginField(icon: "person", placeholder: "Username", text: $user)
                    LoginField(icon: "lock", placeholder: "Password", text: $pass, isSecure: true)
                }.padding(.horizontal)
            } else {
                VStack(spacing: 12) { LoginField(icon: "link", placeholder: "الصق لينك الـ M3U هنا...", text: $m3uUrl) }.padding(.horizontal)
            }
            if !error.isEmpty { Text(error).foregroundColor(.red).font(.caption) }
            Button(action: {
                loading = true
                if mode == 0 {
                    api.loginXtream(server: server, user: user, pass: pass) { ok in loading = false; if ok { isLogged = true } else { error = "البيانات غلط" } }
                } else {
                    guard let url = URL(string: m3uUrl) else { loading = false; error = "اللينك غلط"; return }
                    URLSession.shared.dataTask(with: url) { data, _, _ in
                        DispatchQueue.main.async { loading = false; if let data = data, let txt = String(data: data, encoding: .utf8) { api.loadM3U(text: txt); isLogged = true } else { error = "اللينك مش شغال" } }
                    }.resume()
                }
            }) {
                if loading { ProgressView().tint(.white) } else { Text("دخول 🔥").font(.headline).foregroundColor(.white) }
            }.frame(maxWidth: .infinity).padding().background(LinearGradient(colors: [.orange, .pink], startPoint: .leading, endPoint: .trailing)).cornerRadius(14).padding(.horizontal).shadow(color: .orange.opacity(0.4), radius: 15, x: 0, y: 8)
            Spacer()
            Text("نسخة خفيفة - مفيش اعلانات").font(.caption).foregroundColor(.gray)
        }.padding()
    }
}

struct LoginField: View {
    var icon: String; var placeholder: String; @Binding var text: String; var isSecure = false
    var body: some View {
        HStack { Image(systemName: icon).foregroundColor(.orange); if isSecure { SecureField(placeholder, text: $text).foregroundColor(.white) } else { TextField(placeholder, text: $text).foregroundColor(.white).autocapitalization(.none) } }.padding().background(Color.white.opacity(0.1)).cornerRadius(12)
    }
}

struct PlayerView: View {
    var channel: JoksChannel; var api: JoksAPI
    @State var epg: [EPGItem] = []
    var body: some View {
        ZStack { Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                VideoPlayer(player: AVPlayer(url: URL(string: api.streamUrl(for: channel))!)).frame(height: 280).background(Color.black)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack { Text(channel.name).font(.title3.bold()).foregroundColor(.white); Spacer(); Text("LIVE").font(.caption.bold()).foregroundColor(.white).padding(.horizontal, 8).padding(.vertical, 4).background(Color.red).cornerRadius(8) }
                        Text("دليل البرامج - EPG").font(.headline).foregroundColor(.orange).padding(.top, 8)
                        if epg.isEmpty { Text(api.isM3U ? "الـ M3U مفيهوش EPG" : "مفيش بيانات EPG للقناة دي").foregroundColor(.gray).font(.subheadline) }
                        ForEach(epg, id: \.title) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title).foregroundColor(.white).bold().font(.system(size: 14))
                                Text("\(item.start) - \(item.end)").foregroundColor(.orange).font(.caption)
                                if let d = item.description { Text(d).foregroundColor(.gray).font(.caption).lineLimit(3) }
                            }.padding().background(Color.white.opacity(0.08)).cornerRadius(12)
                        }
                    }.padding()
                }
            }
        }.onAppear { api.getEPG(for: channel) { epg = $0 } }
    }
}
