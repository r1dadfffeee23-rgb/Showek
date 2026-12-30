import SwiftUI
import SceneKit
import UIKit

struct Voxel: Hashable, Codable {
    let x: Int
    let y: Int
    let z: Int
}

final class VoxelEditorModel: ObservableObject {
    @Published var voxels: Set<Voxel> = []
    @Published var selectedLayer = 0
    @Published var statusMessage = "Торкніться кубика, щоб додати або прибрати воксел."

    private let gridSize = 4
    private var storageURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("showek-model.json")
    }

    func toggleVoxel(at coordinate: Voxel) {
        guard isValid(coordinate) else { return }
        if voxels.contains(coordinate) {
            voxels.remove(coordinate)
        } else {
            voxels.insert(coordinate)
        }
        statusMessage = "Вокселів: \(voxels.count)"
    }

    func clear() {
        voxels.removeAll()
        statusMessage = "Модель очищено"
    }

    func save() {
        guard let url = storageURL else {
            statusMessage = "Не вдалося зберегти модель"
            return
        }
        do {
            let data = try JSONEncoder().encode(sortedVoxels())
            try data.write(to: url, options: .atomic)
            statusMessage = "Збережено: \(voxels.count) вокселів"
        } catch {
            statusMessage = "Не вдалося зберегти модель"
        }
    }

    func load() {
        guard let url = storageURL, FileManager.default.fileExists(atPath: url.path) else {
            statusMessage = "Збереженої моделі немає"
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let loadedVoxels = try JSONDecoder().decode([Voxel].self, from: data)
            voxels = Set(loadedVoxels.filter { isValid($0) })
            statusMessage = "Завантажено: \(voxels.count) вокселів"
        } catch {
            statusMessage = "Не вдалося завантажити модель"
        }
    }

    private func isValid(_ coordinate: Voxel) -> Bool {
        (0..<gridSize).contains(coordinate.x) &&
        (0..<gridSize).contains(coordinate.y) &&
        (0..<gridSize).contains(coordinate.z)
    }

    private func sortedVoxels() -> [Voxel] {
        voxels.sorted { lhs, rhs in
            if lhs.z != rhs.z { return lhs.z < rhs.z }
            if lhs.y != rhs.y { return lhs.y < rhs.y }
            return lhs.x < rhs.x
        }
    }
}

struct VoxelSceneView: UIViewRepresentable {
    let voxels: Set<Voxel>
    let layer: Int
    let onSelect: (Voxel) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelect: onSelect)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = makeScene()
        view.allowsCameraControl = true
        view.showsStatistics = false
        view.backgroundColor = .black
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.onSelect = onSelect
        guard let scene = uiView.scene else { return }
        for node in scene.rootNode.childNodes where node.name?.hasPrefix("voxel:") == true {
            node.removeFromParentNode()
        }
        for x in 0..<4 {
            for y in 0..<4 {
                let coordinate = Voxel(x: x, y: y, z: layer)
                let node = SCNNode()
                node.name = "voxel:\(x):\(y):\(layer)"
                node.geometry = SCNBox(width: 0.8, height: 0.8, length: 0.8, chamferRadius: 0.05)
                node.position = SCNVector3(Float(x) - 1.5, Float(layer) - 1.5, Float(y) - 1.5)
                let material = SCNMaterial()
                let filled = voxels.contains(coordinate)
                material.diffuse.contents = filled ? UIColor.systemOrange : UIColor.systemGray
                node.geometry?.materials = [material]
                node.opacity = filled ? 1.0 : 0.35
                scene.rootNode.addChildNode(node)
            }
        }
    }

    private func makeScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1)
        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = 7
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(6, 6, 8)
        cameraNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(cameraNode)
        let lightNode = SCNNode()
        let light = SCNLight()
        light.type = .omni
        lightNode.light = light
        lightNode.position = SCNVector3(5, 10, 5)
        scene.rootNode.addChildNode(lightNode)
        let ambientNode = SCNNode()
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = UIColor.lightGray
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)
        return scene
    }

    final class Coordinator: NSObject {
        var onSelect: (Voxel) -> Void

        init(onSelect: @escaping (Voxel) -> Void) {
            self.onSelect = onSelect
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .recognized,
                  let view = gesture.view as? SCNView else { return }
            let location = gesture.location(in: view)
            let hits = view.hitTest(location, options: nil)
            for hit in hits {
                guard let coordinate = voxel(from: hit.node) else { continue }
                onSelect(coordinate)
                return
            }
        }

        private func voxel(from node: SCNNode) -> Voxel? {
            guard let name = node.name, name.hasPrefix("voxel:") else { return nil }
            let parts = name.dropFirst(6).split(separator: ":").compactMap { Int(String($0)) }
            guard parts.count == 3 else { return nil }
            return Voxel(x: parts[0], y: parts[1], z: parts[2])
        }
    }
}

struct ShowekContentView: View {
    @StateObject private var model = VoxelEditorModel()

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                VoxelSceneView(voxels: model.voxels, layer: model.selectedLayer) { coordinate in
                    model.toggleVoxel(at: coordinate)
                }
                .frame(maxWidth: .infinity, minHeight: 320)

                Picker("Шар", selection: $model.selectedLayer) {
                    ForEach(0..<4, id: \.self) { layer in
                        Text("Шар \(layer + 1)").tag(layer)
                    }
                }
                .pickerStyle(.segmented)

                HStack {
                    Button("Очистити", role: .destructive) {
                        model.clear()
                    }
                    Button("Зберегти") {
                        model.save()
                    }
                    Button("Завантажити") {
                        model.load()
                    }
                }

                Text(model.statusMessage)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding()
            .navigationTitle("Showek")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

@main
struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            ShowekContentView()
        }
    }
}
