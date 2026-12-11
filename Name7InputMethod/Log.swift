import os

enum Log {
    static let capsLock = Logger(subsystem: "io.github.sleepycroc.name7", category: "capslock")
    static let settings = Logger(subsystem: "io.github.sleepycroc.name7", category: "settings")
}
