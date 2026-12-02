import AppKit
import SceneKit
import SwiftUI

struct ForestSheet: View {
    let completedCount: Int
    @Environment(\.dismiss) private var dismiss
    private var progress: ForestProgress { ForestProgress(completedCount: completedCount) }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("我的小树林")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Text("\(progress.plantedTrees) 棵长成 · 下一棵 \(progress.nextTreeProgress)/100")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("完成") { dismiss() }
            }
            ForestSceneView(completedCount: completedCount)
                .frame(minHeight: 390)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            Text("拖动旋转视角 · 双指缩放 · 每完成 100 次种成一棵树")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 570, height: 510)
        .background(StickyPalette.canvas)
    }
}

private struct ForestSceneView: NSViewRepresentable {
    let completedCount: Int

    final class Coordinator {
        var renderedCount: Int
        init(_ count: Int) { renderedCount = count }
    }

    func makeCoordinator() -> Coordinator { Coordinator(completedCount) }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = makeScene()
        view.allowsCameraControl = true
        view.backgroundColor = NSColor(red: 0.91, green: 0.96, blue: 0.96, alpha: 1)
        view.antialiasingMode = .multisampling4X
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {
        if context.coordinator.renderedCount != completedCount {
            view.scene = makeScene()
            context.coordinator.renderedCount = completedCount
        }
    }

    private func material(_ color: NSColor) -> SCNMaterial {
        let result = SCNMaterial()
        result.diffuse.contents = color
        return result
    }

    private func makeScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = NSColor(red: 0.91, green: 0.96, blue: 0.96, alpha: 1)
        let progress = ForestProgress(completedCount: completedCount)
        let total = progress.plantedTrees + 1
        let side = Int(ceil(sqrt(Double(total))))
        let ground = SCNCylinder(radius: CGFloat(max(3, side)) * 1.35, height: 0.16)
        ground.materials = [material(NSColor(red: 0.70, green: 0.85, blue: 0.67, alpha: 1))]
        let groundNode = SCNNode(geometry: ground)
        groundNode.position.y = -0.16
        scene.rootNode.addChildNode(groundNode)

        for index in 0..<total {
            let growth = index < progress.plantedTrees ? 1.0 : progress.growth
            let row = index / side
            let column = index % side
            let tree = makeTree(growth: growth, variant: index)
            tree.position = SCNVector3(CGFloat(column) * 2.4 - CGFloat(side - 1) * 1.2,
                                       0,
                                       CGFloat(row) * 2.4 - CGFloat(side - 1) * 1.2)
            scene.rootNode.addChildNode(tree)
        }

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 48
        let distance = CGFloat(max(7, side * 3))
        camera.position = SCNVector3(distance, distance * 0.8, distance)
        camera.look(at: SCNVector3(0, 0.6, 0))
        scene.rootNode.addChildNode(camera)

        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .omni
        light.light?.intensity = 1250
        light.position = SCNVector3(5, 10, 7)
        scene.rootNode.addChildNode(light)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 420
        scene.rootNode.addChildNode(ambient)
        return scene
    }

    private func makeTree(growth: Double, variant: Int) -> SCNNode {
        let root = SCNNode()
        if growth < 0.05 {
            let seed = SCNSphere(radius: 0.14)
            seed.materials = [material(NSColor(red: 0.67, green: 0.43, blue: 0.29, alpha: 1))]
            let node = SCNNode(geometry: seed)
            node.position.y = 0.09
            root.addChildNode(node)
            return root
        }
        let height = CGFloat(0.3 + growth * 1.05)
        let trunk = SCNCylinder(radius: CGFloat(0.09 + growth * 0.06), height: height)
        trunk.materials = [material(NSColor(red: 0.58, green: 0.37, blue: 0.27, alpha: 1))]
        let trunkNode = SCNNode(geometry: trunk)
        trunkNode.position.y = height / 2
        root.addChildNode(trunkNode)
        let colors: [NSColor] = [
            NSColor(red: 0.37, green: 0.68, blue: 0.45, alpha: 1),
            NSColor(red: 0.45, green: 0.73, blue: 0.54, alpha: 1),
            NSColor(red: 0.32, green: 0.61, blue: 0.55, alpha: 1)
        ]
        for n in 0..<5 {
            let crown = SCNSphere(radius: CGFloat(0.18 + growth * 0.32))
            crown.segmentCount = 18
            crown.materials = [material(colors[(variant + n) % colors.count])]
            let node = SCNNode(geometry: crown)
            let angle = Double(n) * .pi * 2 / 5
            node.position = SCNVector3(CGFloat(cos(angle) * 0.27 * growth),
                                       height + CGFloat(n % 2) * 0.18,
                                       CGFloat(sin(angle) * 0.27 * growth))
            root.addChildNode(node)
        }
        if growth > 0.8 {
            let fruit = SCNSphere(radius: 0.09)
            fruit.materials = [material(NSColor(red: 0.96, green: 0.60, blue: 0.47, alpha: 1))]
            let node = SCNNode(geometry: fruit)
            node.position = SCNVector3(0.30, height, 0.38)
            root.addChildNode(node)
        }
        return root
    }
}
