//
//  AppDependencies.swift
//  The app's services, created once and injected through the SwiftUI environment:
//      .environment(dependencies)            // MyApp
//      @Environment(AppDependencies.self) private var deps   // any view
//
//  Views and view models talk ONLY to these protocols — never to Firebase directly.
//  Tests and previews build AppDependencies with fake implementations.
//

import Foundation
import Observation
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage

@Observable
final class AppDependencies {
    let auth: any AuthService
    let profiles: any ProfileRepository
    let conversations: any ConversationRepository
    let memories: any MemoryRepository
    let insights: any InsightsRepository
    let photos: any PhotoRepository

    init(
        auth: any AuthService,
        profiles: any ProfileRepository,
        conversations: any ConversationRepository,
        memories: any MemoryRepository,
        insights: any InsightsRepository,
        photos: any PhotoRepository
    ) {
        self.auth = auth
        self.profiles = profiles
        self.conversations = conversations
        self.memories = memories
        self.insights = insights
        self.photos = photos
    }

    /// Real Firebase-backed services. Call after FirebaseBootstrap.configure().
    static func live() -> AppDependencies {
        let db = Firestore.firestore()
        let callables = FirebaseCallableClient(functions: FirebaseBootstrap.functions)
        return AppDependencies(
            auth: FirebaseAuthService(auth: Auth.auth()),
            profiles: FirebaseProfileRepository(db: db, callables: callables),
            conversations: FirebaseConversationRepository(db: db, callables: callables),
            memories: FirebaseMemoryRepository(db: db, callables: callables),
            insights: FirebaseInsightsRepository(db: db, callables: callables),
            photos: FirebasePhotoRepository(storage: Storage.storage())
        )
    }
}
