import SwiftUI
import NukeUI

private struct RankGroup: Identifiable {
    let id: Int
    let name: String
}

struct RankView: View {
    @State private var cards: [RankCard] = []
    @State private var loading = false

    /// 后端的 classify 1..5，对应下面五组
    private let groups: [RankGroup] = [
        RankGroup(id: 1, name: "官方榜"),
        RankGroup(id: 2, name: "地区榜"),
        RankGroup(id: 3, name: "特色榜"),
        RankGroup(id: 4, name: "国际榜"),
        RankGroup(id: 5, name: "曲风榜")
    ]

    private let cols = [GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationView {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    PageHeader(title: "排行榜")
                        .padding(.top, 2)

                    if cards.isEmpty {
                        Hint(text: loading ? "加载中…" : "榜单没拉到，下拉再试")
                    }

                    ForEach(groups) { g in
                        let list = cards.filter { $0.group == "\(g.id)" }
                        if !list.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                // 第一组（官方榜）在顶部直接铺卡片，和客户端一致不重复写组名
                                if g.id != 1 {
                                    Text(g.name)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(T.text)
                                        .padding(.horizontal, 16)
                                }

                                if g.id == 1 {
                                    // 带前三首的详细卡：单列
                                    VStack(spacing: 12) {
                                        ForEach(list) { c in
                                            NavigationLink(destination: RankDetailView(rankid: c.id, cid: "", title: c.name)) {
                                                rankCard(c)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                } else {
                                    // 只给封面和名次概览：三列方块
                                    LazyVGrid(columns: cols, spacing: 10) {
                                        ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
                                            NavigationLink(destination: RankDetailView(rankid: c.id, cid: "", title: c.name)) {
                                                rankTile(c, index: i)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 156)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarHidden(true)
            .onAppear(perform: load)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func load() {
        guard cards.isEmpty, !loading else { return }
        loading = true
        Api.shared.rankCards { list in
            loading = false
            cards = list
        }
    }

    // MARK: - 带歌曲数据的榜：榜名 + 更新频率 + 封面 + 前三首

    private func rankCard(_ c: RankCard) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(c.name)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(T.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if !c.update.isEmpty {
                    Text(c.update)
                        .font(.system(size: 12))
                        .foregroundColor(T.sub)
                        .lineLimit(1)
                }
            }

            HStack(alignment: .top, spacing: 12) {
                KCover(url: c.cover, size: 88, radius: 8)

                VStack(alignment: .leading, spacing: 12) {
                    if c.songs.isEmpty {
                        Text("暂无试听数据")
                            .font(.system(size: 12))
                            .foregroundColor(T.sub)
                    } else {
                        ForEach(c.songs) { s in
                            HStack(spacing: 8) {
                                Text("\(s.rank)")
                                    .font(.system(size: 15, weight: .heavy))
                                    .foregroundColor(s.rank == 1 ? T.accent : T.sub)
                                    .frame(width: 13, alignment: .leading)
                                Text(s.name)
                                    .font(.system(size: 15, weight: s.rank == 1 ? .semibold : .regular))
                                    .foregroundColor(T.text)
                                    .lineLimit(1)
                                Text(s.singer)
                                    .font(.system(size: 13))
                                    .foregroundColor(T.sub)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .background(T.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - 只有封面数据的榜：三列方块

    private func rankTile(_ c: RankCard, index: Int) -> some View {
        ZStack {
            tileBackdrop(c, index: index)

            LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.18), .black.opacity(0.55)],
                           startPoint: .top,
                           endPoint: .bottom)

            Text(c.name)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                .padding(.horizontal, 8)
                .offset(y: -2)

            VStack {
                Spacer()
                HStack(spacing: 4) {
                    if c.playCount > 0 {
                        Image(systemName: "play.fill").font(.system(size: 9, weight: .bold))
                        Text(numText(c.playCount)).font(.system(size: 11, weight: .medium))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(.white.opacity(0.95))
                }
                .foregroundColor(.white.opacity(0.95))
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func tileBackdrop(_ c: RankCard, index: Int) -> some View {
        if c.cover.hasPrefix("http") {
            LazyImage(url: URL(string: c.cover)) { state in
                if let img = state.image {
                    img.resizable().scaledToFill()
                } else {
                    fallbackGradient(index)
                }
            }
        } else {
            fallbackGradient(index)
        }
    }

    private func fallbackGradient(_ index: Int) -> some View {
        let pairs: [[Color]] = [
            [Color(hex: 0xFF6A88), Color(hex: 0xFF3B5C)],
            [Color(hex: 0x7C6CF5), Color(hex: 0x4A3BD8)],
            [Color(hex: 0x36C6C0), Color(hex: 0x14897F)],
            [Color(hex: 0xFFA63D), Color(hex: 0xF2761B)],
            [Color(hex: 0x5B8DEF), Color(hex: 0x2C55C0)],
            [Color(hex: 0x9B7BFF), Color(hex: 0x6A45D6)]
        ]
        let p = pairs[index % pairs.count]
        return LinearGradient(colors: p, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct RankDetailView: View {
    let rankid: String
    let cid: String
    let title: String

    @EnvironmentObject var player: Player
    @State private var songs: [Song] = []
    @State private var loading = false
    @StateObject private var sel = SelectModel()

    private var pickedSongs: [Song] { songs.filter { sel.picked.contains($0.hash) } }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                hero
                ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                    SongRow(
                        song: s,
                        index: i,
                        songs: songs,
                        large: true,
                        selecting: sel.selecting,
                        selected: sel.picked.contains(s.hash),
                        onToggleSelect: { sel.toggle(s.hash) }
                    )
                    .padding(.leading, 16)
                    .padding(.trailing, 16)
                }
                if songs.isEmpty { Hint(text: loading ? "加载中…" : "这个榜单暂时没有数据") }
            }
            .padding(.bottom, 156)
        }
        .background(T.bg.ignoresSafeArea())
        .kNav(title)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                SelectToolbar(sel: sel, allSongs: songs) {
                    player.play(songs, at: 0, from: title)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if sel.selecting {
                SelectActionBar(pickedSongs: pickedSongs) { sel.close() }
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeOut(duration: 0.22), value: sel.selecting)
        .onChange(of: sel.selecting) { v in Player.shared.miniBarHidden = v }
        .onDisappear { Player.shared.miniBarHidden = false }
        .onAppear {
            guard songs.isEmpty, !loading else { return }
            loading = true
            Api.shared.rankSongs(rankid: rankid, cid: cid) { list in
                loading = false
                songs = list
            }
        }
    }

    private var hero: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.brandGradient)
                    Image(systemName: "chart.bar.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.white)
                }
                .frame(width: 74, height: 74)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundColor(T.text)
                        .lineLimit(2)
                    Text(songs.isEmpty ? "实时榜单" : "\(songs.count) 首 · 实时更新")
                        .font(.system(size: 12))
                        .foregroundColor(T.dim)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(T.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(T.line, lineWidth: 1))
            Button {
                guard !songs.isEmpty else { return }
                player.play(songs, at: 0, from: title)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                    Text("播放全部").font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(T.brandGradient, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(songs.isEmpty)
            .opacity(songs.isEmpty ? 0.45 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }
}
