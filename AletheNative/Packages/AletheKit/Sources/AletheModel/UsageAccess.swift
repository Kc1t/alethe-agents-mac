import Foundation

extension PreferencesDocument {
    public func allowsUsageReading(of provider: String) -> Bool { usageAccess?[provider] == true }

    public mutating func allowUsageReading(of provider: String) { recordUsageAccess(provider, true) }

    public mutating func stopUsageReading(of provider: String) { recordUsageAccess(provider, false) }

    public mutating func keepUsageReadingFromBeforeConsent() {
        guard usageAccess == nil else { return }
        let shown = usagePillProviders
        for provider in ToolbarItemKind.usageProviders { recordUsageAccess(provider, shown.contains(provider)) }
    }

    private mutating func recordUsageAccess(_ provider: String, _ allowed: Bool) {
        usageAccess = (usageAccess ?? [:]).merging([provider: allowed]) { $1 }
    }
}
