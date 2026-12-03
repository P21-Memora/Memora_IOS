//
//  Enums+Display.swift
//  Memora — user-facing labels (client only; not part of the backend contract).
//

import Foundation

nonisolated extension Emotion {
    var displayName: String {
        switch self {
        case .joyful: "Joyful"
        case .proud: "Proud"
        case .hopeful: "Hopeful"
        case .calm: "Calm"
        case .grateful: "Grateful"
        case .relieved: "Relieved"
        case .anxious: "Anxious"
        case .stressed: "Stressed"
        case .sad: "Sad"
        case .frustrated: "Frustrated"
        case .uncertain: "Uncertain"
        }
    }
}

nonisolated extension Goal {
    var displayName: String {
        switch self {
        case .rememberMoments: "Remember everyday moments"
        case .understandMyself: "Understand myself"
        case .reflectEmotions: "Reflect on my emotions"
        case .reflectGoals: "Reflect on my goals"
        case .exploreIdeas: "Explore ideas"
        }
    }
}

nonisolated extension ResponseStyle {
    var displayName: String {
        switch self {
        case .gentleSupportive: "Gentle and supportive"
        case .thoughtfulCurious: "Thoughtful and curious"
        case .briefDirect: "Brief and direct"
        }
    }
}

