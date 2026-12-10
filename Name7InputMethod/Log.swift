import os

enum Log {
    static let capsLock = Logger(subsystem: "io.github.sleepycroc.name7", category: "capslock")
    /// Debug level only (key codes, never characters): shows whether an app delivers a key twice.
    static let key = Logger(subsystem: "io.github.sleepycroc.name7", category: "key")
}
