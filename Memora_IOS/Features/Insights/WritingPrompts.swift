//
//  WritingPrompts.swift
//  Built-in prompts for the Insights greeting card. Edit freely — no backend involved.
//

import Foundation

enum WritingPrompts {
    static let all: [String] = [
        "Write about a small thing that made you feel grounded.",
        "What was the best part of today, even if it was tiny?",
        "Describe a conversation that stayed with you.",
        "What's something you're looking forward to?",
        "Write about a moment you felt proud of yourself recently.",
        "What made you laugh this week?",
        "Describe a place where you felt calm lately.",
        "What's been on your mind more than usual?",
        "Write about someone who made your day a little better.",
        "What did you learn about yourself recently?",
        "Describe a challenge you're working through right now.",
        "What's a decision you made recently, and how do you feel about it?",
        "Write about a meal you enjoyed and who you shared it with.",
        "What surprised you today?",
        "Describe a moment you wish you could replay.",
        "What's something you're grateful for that you usually overlook?",
        "Write about a time you felt out of your comfort zone recently.",
        "What's a habit you're trying to build or break?",
        "Describe how your body felt today — tired, energized, restless?",
        "What's a song, book or show that's been part of your days lately?",
        "Write about a worry you'd like to put into words.",
        "What did you do today just for yourself?",
        "Describe a small kindness you gave or received.",
        "What's something you finished, even if it was small?",
        "Write about a memory this season reminds you of.",
        "What felt different about today compared with yesterday?",
        "Describe a goal you're quietly working toward.",
        "Who have you been thinking about, and why?",
        "Write about a moment when you felt really present.",
        "What's something you'd tell yourself from a year ago?",
        "Describe a walk, commute or trip you took recently.",
        "What drained your energy this week, and what restored it?",
        "Write about something new you tried.",
        "What's a question you've been carrying around?",
        "Describe a moment of quiet you noticed today.",
        "What made you feel connected to someone recently?",
        "Write about a mistake and what it taught you.",
        "What's something you're excited to tell someone about?",
        "Describe your day in three moments: morning, afternoon and evening.",
        "What's one thing you want to remember about this week?",
    ]

    static func random(excluding current: String? = nil) -> String {
        let pool = all.filter { $0 != current }
        return pool.randomElement() ?? all[0]
    }
}
