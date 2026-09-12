//
//  FirebaseBootstrap.swift
//  Starts Firebase once and, in DEBUG, optionally points every SDK at the local Emulator Suite.
//
//  To use the emulators: Xcode → Product → Scheme → Edit Scheme → Run → Arguments →
//  add the launch argument  -useEmulator   (and run `npm run emulators` in functions/).
//  A real device needs your Mac's LAN IP:  add environment variable EMULATOR_HOST=192.168.x.x
//

import Foundation
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions
import FirebaseStorage

enum FirebaseBootstrap {
    private(set) static var isUsingEmulator = false

    /// Call once, before any other Firebase API (MyApp.init).
    static func configure() {
        guard FirebaseApp.app() == nil else { return }
        FirebaseApp.configure()

        #if DEBUG
        let process = ProcessInfo.processInfo
        if process.arguments.contains("-useEmulator") {
            connectToEmulators(host: process.environment["EMULATOR_HOST"] ?? "127.0.0.1")
        }
        #endif
    }

    /// The one Functions instance the app uses (region from the shared contract).
    /// Created lazily on first use, which must be after configure().
    static let functions = Functions.functions(region: SharedConstants.functionsRegion)

    #if DEBUG
    /// Ports match firebase.json.
    private static func connectToEmulators(host: String) {
        Auth.auth().useEmulator(withHost: host, port: 9099)

        let settings = Firestore.firestore().settings
        settings.host = "\(host):8080"
        settings.isSSLEnabled = false
        settings.cacheSettings = MemoryCacheSettings()
        Firestore.firestore().settings = settings

        functions.useEmulator(withHost: host, port: 5001)
        Storage.storage().useEmulator(withHost: host, port: 9199)
        isUsingEmulator = true
    }
    #endif
}
