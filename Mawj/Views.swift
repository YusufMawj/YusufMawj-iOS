import SwiftUI
import AVKit

struct RootView: View {
    @EnvironmentObject var player: PlayerModel
    @State private var showPlayer = false

    var body: some View {
        TabView {
            SearchView()
                .tabItem { Label("بحث", systemImage: "magnifyingglass") }
            LibraryView()
                .tabItem { Label("المكتبة", systemImage: "books.vertical") }
            AboutView()
                .tabItem { Label("حول", systemImage: "info.circle") }
        }
        .safeAreaInset(edge: .bottom, spacing: 50) {
            if let t = player.current {
                MiniPlayer(track: t, onTap: { showPlayer = true })
            }
        }
        .sheet(isPresented: $showPlayer) { PlayerView() }
    }
}

struct MiniPlayer: View {
    @EnvironmentObject var player: PlayerModel
    let track: Track
    let onTap: () -> Void

    var body: some View {
        HStack {
            Button(action: { player.toggle() }) {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2).frame(width: 44, height: 44)
            }
            Text(track.title).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.up").padding(.horizontal)
        }
        .padding(.horizontal, 8)
        .background(.ultraThinMaterial)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

struct TrackRow: View {
    @EnvironmentObject var store: Store
    let track: Track
    var body: some View {
        HStack {
            Image(systemName: track.isVideo ? "film" : "music.note")
                .frame(width: 30)
            VStack(alignment: .leading) {
                Text(track.title).lineLimit(2)
                if !track.subtitle.isEmpty {
                    Text(track.subtitle).font(.caption).foregroundColor(.secondary).lineLimit(1)
                }
            }
            Spacer()
            Button(action: { store.toggleFavorite(track) }) {
                Image(systemName: store.isFavorite(track) ? "heart.fill" : "heart")
            }
            .buttonStyle(.borderless)
        }
    }
}

struct SearchView: View {
    @EnvironmentObject var player: PlayerModel
    @EnvironmentObject var store: Store
    @State private var query = ""
    @State private var docs: [ArchiveDoc] = []
    @State private var direct: Track?
    @State private var loading = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                if let m = message {
                    Text(m).foregroundColor(.secondary)
                }
                if let d = direct {
                    Button(action: { start(d) }) { TrackRow(track: d) }
                }
                ForEach(docs) { doc in
                    Button(action: { open(doc) }) {
                        VStack(alignment: .leading) {
                            Text(doc.titleText).lineLimit(2)
                            Text(doc.creatorText).font(.caption).foregroundColor(.secondary).lineLimit(1)
                        }
                    }
                }
            }
            .overlay { if loading { ProgressView() } }
            .navigationTitle("موج")
            .searchable(text: $query, prompt: "ابحث في الأرشيف أو الصق رابط https")
            .onSubmit(of: .search) { run() }
        }
    }

    private func start(_ t: Track) {
        store.addHistory(t)
        player.play(t)
    }

    private func run() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        message = nil; docs = []; direct = nil
        if q.lowercased().hasPrefix("http") {
            if ArchiveAPI.isYouTube(q) {
                message = "روابط يوتيوب غير مدعومة في نسخة iOS حاليًا. استخدم روابط الأرشيف أو روابط ملفات مباشرة (https)."
            } else if let t = ArchiveAPI.directTrack(q) {
                direct = t
            } else {
                message = "الرابط يجب أن يبدأ بـ https"
            }
            return
        }
        loading = true
        Task {
            do {
                let r = try await ArchiveAPI.search(q)
                await MainActor.run {
                    docs = r
                    if r.isEmpty { message = "لا توجد نتائج" }
                    loading = false
                }
            } catch {
                await MainActor.run {
                    message = "تعذّر الاتصال بالمصدر. تأكد من الإنترنت وحاول مرة أخرى."
                    loading = false
                }
            }
        }
    }

    private func open(_ doc: ArchiveDoc) {
        loading = true; message = nil
        Task {
            do {
                let t = try await ArchiveAPI.resolve(doc)
                await MainActor.run { loading = false; start(t) }
            } catch {
                await MainActor.run {
                    loading = false
                    message = "لا يوجد ملف صوت أو فيديو قابل للتشغيل في هذه المادة."
                }
            }
        }
    }
}

struct LibraryView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var player: PlayerModel
    @State private var tab = 0

    var body: some View {
        NavigationStack {
            VStack {
                Picker("", selection: $tab) {
                    Text("المفضلة").tag(0)
                    Text("شوهد مؤخرًا").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                let list = tab == 0 ? store.favorites : store.history
                if list.isEmpty {
                    Spacer()
                    Text("لا شيء هنا بعد.").foregroundColor(.secondary)
                    Spacer()
                } else {
                    List(list) { t in
                        Button(action: { store.addHistory(t); player.play(t) }) { TrackRow(track: t) }
                    }
                }
            }
            .navigationTitle("المكتبة")
            .toolbar {
                if tab == 1 && !store.history.isEmpty {
                    Button("مسح") { store.clearHistory() }
                }
            }
        }
    }
}

struct PlayerView: View {
    @EnvironmentObject var player: PlayerModel
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 16) {
            if let t = player.current {
                if t.isVideo {
                    VideoPlayer(player: player.player)
                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                } else {
                    Image(systemName: "waveform")
                        .font(.system(size: 90))
                        .foregroundColor(.accentColor)
                        .padding(40)
                }
                Text(t.title).font(.headline).multilineTextAlignment(.center).padding(.horizontal)
                Text(t.subtitle).font(.caption).foregroundColor(.secondary)
            }
            Slider(value: Binding(get: { player.position },
                                  set: { player.seek($0) }),
                   in: 0...max(player.duration, 1))
                .padding(.horizontal)
            HStack(spacing: 36) {
                Button(action: { player.skip(-15) }) { Image(systemName: "gobackward.15").font(.title) }
                Button(action: { player.toggle() }) {
                    Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 64))
                }
                Button(action: { player.skip(15) }) { Image(systemName: "goforward.15").font(.title) }
            }
            if let t = player.current {
                Button(action: { store.toggleFavorite(t) }) {
                    Label(store.isFavorite(t) ? "إزالة من المفضلة" : "إضافة للمفضلة",
                          systemImage: store.isFavorite(t) ? "heart.fill" : "heart")
                }
            }
            Spacer()
        }
        .padding(.top, 24)
    }
}

struct AboutView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("موج: مشغّل مفتوح المصدر للصوت والفيديو من أرشيف الإنترنت وروابط https المباشرة.")
                    Text("الإصدار 0.1.0 (تجريبي). المشغّل يعمل في الخلفية مع أزرار شاشة القفل.")
                }
                Section("قيود هذه النسخة") {
                    Text("لا يدعم يوتيوب (مكتبة NewPipeExtractor لا تعمل على iOS).")
                    Text("لا توجد حسابات ولا مزامنة. المفضلة والسجل محفوظان على الجهاز فقط.")
                }
                Section("المصدر") {
                    Link("github.com/YusufMawj/YusufMawj-iOS", destination: URL(string: "https://github.com/YusufMawj/YusufMawj-iOS")!)
                    Link("نسخة الويب", destination: URL(string: "https://yusufmawj.github.io")!)
                }
            }
            .navigationTitle("حول")
        }
    }
}
