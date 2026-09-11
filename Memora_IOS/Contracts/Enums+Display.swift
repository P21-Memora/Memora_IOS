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

nonisolated extension LifeArea {
    var displayName: String {
        switch self {
        case .schoolCareer: "School and Career"
        case .relationships: "Relationships"
        case .family: "Family"
        case .personalGrowth: "Personal Growth"
        case .healthWellbeing: "Health and Wellbeing"
        case .experiences: "Experiences"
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

nonisolated extension AgeRange {
    var displayName: String {
        switch self {
        case .age18to24: "18–24"
        case .age25to34: "25–34"
        case .age35to44: "35–44"
        case .age45to54: "45–54"
        case .age55to64: "55–64"
        case .age65plus: "65+"
        case .preferNotToSay: "Prefer not to say"
        }
    }
}

nonisolated extension Gender {
    var displayName: String {
        switch self {
        case .woman: "Woman"
        case .man: "Man"
        case .nonBinary: "Non-binary"
        case .selfDescribe: "Self-describe"
        case .preferNotToSay: "Prefer not to say"
        }
    }
}

nonisolated extension Situation {
    var displayName: String {
        switch self {
        case .studying: "Studying"
        case .working: "Working"
        case .selfEmployed: "Self-employed"
        case .lookingForWork: "Looking for work"
        case .caregiving: "Caregiving"
        case .retired: "Retired"
        case .other: "Other"
        }
    }
}

nonisolated extension RelationshipStatus {
    var displayName: String {
        switch self {
        case .single: "Single"
        case .inRelationship: "In a relationship"
        case .marriedOrPartnered: "Married or partnered"
        case .other: "Other"
        case .preferNotToSay: "Prefer not to say"
        }
    }
}
