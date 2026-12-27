import SwiftUI
import NukeUI

/// 评论目标：歌单（/comment/playlist）或歌曲（/comment/music）
enum CommentTarget {
    case playlist(String)
    case music(String)

    var key: String {
        switch self {
        case .playlist(let id): return "pl-" + id
        case .music(let id): return "mu-" + id
        }
    }
}

/// 评论页：顶部「评论 + 数量」、全部/有图筛选、推荐/最热/最新、图片评论、地区、表情
struct CommentsView: View {
    let target: CommentTarget
    var onClose: (() -> Void)? = nil
    /// nil = 跟随 App 主题（T.* 动态色）；true/false = 显式浅 / 深（播放页里被强制深色时用）
    var light: Bool? = nil
    /// 贴到屏幕底部时，额外留出安全区高度，避免被 home 条压住
    var bottomInset: CGFloat = 0

    @State private var items: [CommentItem] = []
    @State private var count = 0
    @State private var page = 1
    @State private var loading = false
    @State private var end = false
    @State private var loaded = false
    @State private var replies: [String: [CommentItem]] = [:]
    @State private var repliesFailed: Set<String> = []
    @State private var openTid = ""
    @State private var loadingTid = ""
    /// 0 推荐（接口顺序） 1 最热 2 最新
    @State private var sort = 0
    @State private var onlyImage = false

    // MARK: 配色

    private var bg: Color {
        if let l = light { return l ? Color(hex: 0xF7F8FA) : Color(hex: 0x0E1013) }
        return T.bg
    }
    private var txt: Color {
        if let l = light { return l ? Color(hex: 0x121620) : Color(hex: 0xF2F4F8) }
        return T.text
    }
    private var dim: Color {
        if let l = light { return l ? Color(hex: 0x4B5566) : Color(hex: 0xB4BDCC) }
        return T.dim
    }
    private var sub: Color {
        if let l = light { return l ? Color(hex: 0x8A93A6) : Color(hex: 0x7C8798) }
        return T.sub
    }
    private var fill: Color {
        if let l = light { return l ? Color(hex: 0xEFF2F6) : Color(hex: 0x232932) }
        return T.fill
    }
    private var line: Color {
        if let l = light { return l ? Color(hex: 0xEDF0F4) : Color(hex: 0x222833) }
        return T.line
    }

    private var shown: [CommentItem] {
        var list = items
        if onlyImage { list = list.filter { !$0.images.isEmpty } }
        if sort == 1 { list.sort { likeValue($0.likes) > likeValue($1.likes) } }
        if sort == 2 { list.sort { $0.time > $1.time } }
        return list
    }

    private func likeValue(_ s: String) -> Double {
        if s.isEmpty { return 0 }
        if s.hasSuffix("万") {
            return (Double(s.dropLast()) ?? 0) * 10000
        }
        let digits = s.filter { $0.isNumber || $0 == "." }
        return Double(digits) ?? 0
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            filters
            sortBar
            Divider().background(line)
            if items.isEmpty {
                Hint(text: loading ? "加载中…" : "还没有人评论")
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(shown) { c in
                            VStack(spacing: 0) {
                                row(c)
                                if !c.tid.isEmpty, openTid == c.tid { repliesBlock(c) }
                                Divider().background(line.opacity(0.7)).padding(.leading, 62)
                            }
                        }
                        if !end {
                            Button {
                                page += 1
                                load()
                            } label: {
                                Text(loading ? "加载中…" : "加载更多评论")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(T.accent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 18)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
            inputBar
        }
        .background(bg.ignoresSafeArea())
        .onAppear { if !loaded { load() } }
    }

    // MARK: 顶部

    private var header: some View {
        HStack(spacing: 8) {
            Text("评论").font(.system(size: 19, weight: .heavy)).foregroundColor(txt)
            if count > 0 {
                Text(numText(count))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(sub)
            }
            Spacer()
            if let close = onClose {
                Button { close() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(dim)
                        .frame(width: 30, height: 30)
                        .background(fill, in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("全部", on: !onlyImage) { onlyImage = false }
                chip("有图 \(items.filter { !$0.images.isEmpty }.count)", on: onlyImage) { onlyImage = true }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
    }

    private func chip(_ title: String, on: Bool, tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(title)
                .font(.system(size: 12.5, weight: on ? .semibold : .regular))
                .foregroundColor(on ? T.accent : dim)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(on ? T.accentSoft : fill, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var sortBar: some View {
        HStack(spacing: 22) {
            ForEach(Array(["推荐", "最热", "最新"].enumerated()), id: \.offset) { i, t in
                Button { sort = i } label: {
                    VStack(spacing: 5) {
                        Text(t)
                            .font(.system(size: 13, weight: sort == i ? .bold : .regular))
                            .foregroundColor(sort == i ? txt : sub)
                        Capsule()
                            .fill(sort == i ? T.accent : Color.clear)
                            .frame(width: 16, height: 2.5)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Text("共 \(numText(count)) 条")
                .font(.system(size: 11))
                .foregroundColor(sub)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    // MARK: 单条评论

    private func row(_ c: CommentItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            KCover(url: c.avatar, size: 36, radius: 18)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(c.user.isEmpty ? "酷狗用户" : c.user)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(dim)
                        .lineLimit(1)
                    if !c.level.isEmpty {
                        Text(c.level)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .frame(height: 15)
                            .background(T.accent, in: Capsule())
                    }
                    Spacer(minLength: 0)
                }

                Text(KEmoji.render(c.content))
                    .font(.system(size: 15))
                    .foregroundColor(txt)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                if !c.images.isEmpty { images(c.images) }

                HStack(spacing: 8) {
                    Text(shortTime(c.time))
                        .font(.system(size: 11))
                        .foregroundColor(sub)
                    if !c.region.isEmpty {
                        Text(c.region)
                            .font(.system(size: 10))
                            .foregroundColor(sub)
                            .padding(.horizontal, 6)
                            .frame(height: 17)
                            .background(fill, in: Capsule())
                    }
                    if c.replies > 0 {
                        Button {
                            toggleFloor(c)
                        } label: {
                            Text(openTid == c.tid ? "收起回复" : "查看 \(c.replies) 条回复")
                                .font(.system(size: 11))
                                .foregroundColor(T.accent)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }

            VStack(spacing: 3) {
                Image(systemName: "hand.thumbsup")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(sub)
                Text(c.likes.isEmpty ? "赞" : c.likes)
                    .font(.system(size: 10))
                    .foregroundColor(sub)
            }
            .frame(width: 34)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    /// 图片评论：一张给大图，多张按 3 列小图
    @ViewBuilder
    private func images(_ list: [String]) -> some View {
        if list.count == 1 {
            imageView(list[0], w: 210, h: 150)
        } else {
            let cols = [GridItem(.adaptive(minimum: 84), spacing: 6)]
            LazyVGrid(columns: cols, alignment: .leading, spacing: 6) {
                ForEach(Array(list.prefix(6).enumerated()), id: \.offset) { _, u in
                    imageView(u, w: 84, h: 84)
                }
            }
        }
    }

    private func imageView(_ u: String, w: CGFloat, h: CGFloat) -> some View {
        Group {
            if let url = URL(string: u), u.hasPrefix("http") {
                LazyImage(url: url) { state in
                    if let img = state.image {
                        img.resizable().scaledToFill()
                    } else {
                        Rectangle().fill(fill)
                    }
                }
            } else {
                Rectangle().fill(fill)
            }
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .clipped()
    }

    private func shortTime(_ s: String) -> String {
        // 2026-08-20 14:21:14 → 2026-08-20
        String(s.prefix(10))
    }

    // MARK: 楼层

    private func toggleFloor(_ c: CommentItem) {
        if openTid == c.tid {
            openTid = ""
            return
        }
        openTid = c.tid
        if replies[c.tid] != nil { return }
        loadingTid = c.tid
        Api.shared.floorComments(thread: c.thread, tid: c.tid) { list, ok in
            replies[c.tid] = list
            if !ok { repliesFailed.insert(c.tid) }
            loadingTid = ""
        }
    }

    @ViewBuilder
    private func repliesBlock(_ c: CommentItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if loadingTid == c.tid, (replies[c.tid] ?? []).isEmpty {
                Text("加载回复…").font(.system(size: 11)).foregroundColor(sub)
            } else if repliesFailed.contains(c.tid) {
                Text("回复暂时读不到，稍后再试").font(.system(size: 11)).foregroundColor(sub)
            } else if let list = replies[c.tid], list.isEmpty {
                Text("这条评论还没有回复").font(.system(size: 11)).foregroundColor(sub)
            } else if let list = replies[c.tid] {
                ForEach(list) { r in replyRow(r) }
            }
        }
        .padding(.leading, 46)
        .padding(.trailing, 16)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func replyRow(_ r: CommentItem) -> some View {
        HStack(alignment: .top, spacing: 8) {
            KCover(url: r.avatar, size: 26, radius: 13)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(r.user.isEmpty ? "酷狗用户" : r.user)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(dim)
                        .lineLimit(1)
                    if !r.level.isEmpty {
                        Text(r.level)
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(T.accent)
                            .padding(.horizontal, 4)
                            .frame(height: 13)
                            .background(T.accentSoft, in: Capsule())
                    }
                    Spacer(minLength: 0)
                }
                Text(KEmoji.render(r.content))
                    .font(.system(size: 14))
                    .foregroundColor(txt)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !r.images.isEmpty { images(r.images) }
                HStack(spacing: 8) {
                    Text(shortTime(r.time)).font(.system(size: 10)).foregroundColor(sub)
                    if !r.region.isEmpty { Text(r.region).font(.system(size: 10)).foregroundColor(sub) }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: 底部输入条

    private var inputBar: some View {
        HStack(spacing: 10) {
            KCover(url: "", size: 30, radius: 15)
            HStack(spacing: 8) {
                Text("这首歌让你想到什么…")
                    .font(.system(size: 13))
                    .foregroundColor(sub)
                Spacer(minLength: 0)
                Image(systemName: "face.smiling")
                    .font(.system(size: 15))
                    .foregroundColor(sub)
                Image(systemName: "mic")
                    .font(.system(size: 14))
                    .foregroundColor(sub)
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(fill, in: Capsule())
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8 + bottomInset)
        .background(bg)
        .overlay(Divider().background(line), alignment: .top)
    }

    // MARK: 数据

    private func load() {
        guard !loading else { return }
        loading = true
        loaded = true
        let done: (Int, [CommentItem]) -> Void = { total, list in
            loading = false
            if total > 0 { count = total }
            if list.isEmpty { end = true }
            var seen = Set(items.map { $0.id })
            for c in list {
                _ = seen.insert(c.id)
                items.append(c)
            }
        }
        switch target {
        case .playlist(let id):
            Api.shared.playlistComments(id: id, page: page, size: 20, done)
        case .music(let id):
            Api.shared.musicComments(albumAudioId: id, page: page, done)
        }
    }
}
