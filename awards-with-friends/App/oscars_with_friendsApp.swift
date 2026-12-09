//
//  oscars_with_friendsApp.swift
//  oscars-with-friends
//
//  Created by Angus Johnston on 1/1/2026.
//

import SwiftUI
import FirebaseCore
import GoogleSignIn

@main
struct oscars_with_friendsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @State private var authService: AuthService
    @State private var versionGate: AppVersionGate

    init() {
        let firebasePlistName: String = {
            #if FIREBASE_DEV
            return "GoogleService-Info-Dev"
            #else
            return "GoogleService-Info"
            #endif
        }()

        if let filePath = Bundle.main.path(forResource: firebasePlistName, ofType: "plist"),
           let options = FirebaseOptions(contentsOfFile: filePath) {
            FirebaseApp.configure(options: options)
        } else {
            FirebaseApp.configure()
        }

        // Configure Google Sign-In with client ID from Firebase
        if let clientID = FirebaseApp.app()?.options.clientID {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        }

        _authService = State(initialValue: AuthService())

        // Minimum-version gate: listens to config/appVersions for the app's lifetime so a forced
        // update takes effect within seconds, even while the app is in the foreground.
        let gate = AppVersionGate()
        gate.start()
        _versionGate = State(initialValue: gate)
    }
    

    var body: some Scene {
        WindowGroup {
            // The gate sits above navigation and auth so a forced update also covers the login screen.
            AppVersionGateView(gate: versionGate) {
                ContentView()
                    .environment(authService)
                    .environment(versionGate)
                    .task {
                        await EventTypeCache.shared.load()
                    }
            }
        }
    }
}
