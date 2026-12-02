import SwiftUI

struct ForestProgress {
    let completedCount: Int
    var plantedTrees: Int { max(0, completedCount) / 100 }
    var nextTreeProgress: Int { max(0, completedCount) % 100 }
    var remaining: Int { 100 - nextTreeProgress }
    var growth: Double { Double(nextTreeProgress) / 100 }
}

private struct CartoonTree: View {
    let progress: Double

    var body: some View {
        let size = CGFloat(progress)
        ZStack(alignment: .bottom) {
            Ellipse().fill(StickyPalette.mint.opacity(0.65))
                .frame(width: 73, height: 11)
            if progress < 0.08 {
                Ellipse().fill(StickyPalette.coral)
                    .frame(width: 16, height: 10).offset(y: -4)
            } else {
                RoundedRectangle(cornerRadius: 5)
                    .fill(StickyPalette.bark)
                    .frame(width: 10, height: 22 + 13 * size).offset(y: -7)
                Ellipse().fill(StickyPalette.leafDark)
                    .frame(width: 20 + 33 * size, height: 18 + 27 * size)
                    .offset(x: -7, y: -22 - 11 * size)
                Ellipse().fill(StickyPalette.leaf)
                    .frame(width: 23 + 33 * size, height: 21 + 27 * size)
                    .offset(x: 9, y: -25 - 11 * size)
                Circle().fill(StickyPalette.amber)
                    .frame(width: 6, height: 6).offset(x: 15, y: -41)
                    .opacity(progress > 0.65 ? 1 : 0)
            }
        }
        .frame(width: 78, height: 70)
        .accessibilityHidden(true)
    }
}

struct GrowthTreeView: View {
    let completedCount: Int
    @State private var showingForest = false
    private var progress: ForestProgress { ForestProgress(completedCount: completedCount) }

    var body: some View {
        Button { showingForest = true } label: {
            HStack(spacing: 12) {
                CartoonTree(progress: progress.plantedTrees > 0 && progress.nextTreeProgress == 0
                            ? 1 : progress.growth)
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("我的小树林")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(StickyPalette.ink)
                        Spacer()
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(StickyPalette.ink.opacity(0.55))
                    }
                    Text("已种成 \(progress.plantedTrees) 棵 · 第 \(progress.plantedTrees + 1) 棵 \(progress.nextTreeProgress)/100")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(StickyPalette.ink.opacity(0.72))
                    ProgressView(value: progress.growth).tint(StickyPalette.leafDark)
                    Text("再完成 \(progress.remaining) 次，长成新树 · 点击查看 3D 树林")
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(StickyPalette.ink.opacity(0.64))
                }
            }
            .padding(12)
            .background(StickyPalette.mint.opacity(0.39),
                        in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16)
                .strokeBorder(StickyPalette.leaf.opacity(0.35)))
        }
        .buttonStyle(.plain)
        .help("点击查看可旋转的 3D 树林。普通任务完成算一次；重复任务每个日期算一次。")
        .sheet(isPresented: $showingForest) { ForestSheet(completedCount: completedCount) }
        .animation(.easeInOut(duration: 0.25), value: completedCount)
    }
}
