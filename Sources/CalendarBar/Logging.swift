import OSLog

extension Logger {
    /// One subsystem for every category keeps Console filtering consistent.
    static func app(_ category: String) -> Logger {
        Logger(subsystem: "com.benjamin.CalendarBar", category: category)
    }
}
