import SwiftUI
import UIKit

@main
struct DishSkyFinderApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var motion = MotionService()
    @StateObject private var location = LocationService()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(motion)
                .environmentObject(location)
                .tint(Theme.action)
                .onChange(of: phase) { _, new in
                    if new == .active { Task { await model.update(force: false) } }
                }
        }
    }
}

enum AppTab: Hashable { case aim, camera, satellites, map, passes }

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var motion: MotionService
    @EnvironmentObject var location: LocationService
    @Environment(\.scenePhase) private var phase

    /// The compass runs, and the screen stays awake, only while a pointing screen is showing.
    private func sensors() {
        let on = phase != .background && (model.tab == .aim || model.tab == .camera)
        motion.setActive(on)
        location.setHeading(on)
        UIApplication.shared.isIdleTimerDisabled = on
    }

    var body: some View {
        TabView(selection: $model.tab) {
            AimView().tabItem { Label("Aim", systemImage: "scope") }.tag(AppTab.aim)
            CameraView().tabItem { Label("Camera", systemImage: "camera.viewfinder") }.tag(AppTab.camera)
            SatelliteListView().tabItem { Label("Satellites", systemImage: "list.bullet") }.tag(AppTab.satellites)
            WorldMapView().tabItem { Label("Map", systemImage: "map") }.tag(AppTab.map)
            PassesView().tabItem { Label("Passes", systemImage: "clock") }.tag(AppTab.passes)
        }
        .onAppear { sensors() }
        .onChange(of: model.tab) { _, _ in sensors() }
        .onChange(of: phase) { _, _ in sensors() }
        .alert("Couldn't save", isPresented: $model.saveFailed) {
            Button("OK") {}
        } message: {
            Text("Your last change isn't stored on this iPhone. Check that it has free space, and share a backup so you don't lose anything.")
        }
    }
}
