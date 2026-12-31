public enum HomeActivity {
    public static func streak(newestFirst days: [Bool]) -> Int {
        let completed = days.first == false ? days.dropFirst() : days[...]
        return completed.prefix(while: \.self).count
    }
}
