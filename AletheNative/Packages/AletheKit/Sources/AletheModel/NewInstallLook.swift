import AletheFoundation
import Foundation

public enum NewInstallLook {
    public static let themeID = "elite-pure-black"
    public static let visualStyle = "clean"
    public static let uiScale = 0.9
    public static var testDataRoot: String? { UserDefaults.standard.string(forKey: "AletheDataRoot") }

    public static func applies(to outcome: DocumentLoadOutcome?, dataRootOverride: String?) -> Bool {
        outcome == .fresh && dataRootOverride == nil
    }
}

extension PreferencesDocument {
    public static var newInstall: PreferencesDocument {
        var document = PreferencesDocument.initial
        document.adoptNewInstallLook()
        return document
    }

    public mutating func adoptNewInstallLook() {
        themeID = NewInstallLook.themeID
        visualStyle = NewInstallLook.visualStyle
        reducedMotion = true
        uiScale = NewInstallLook.uiScale
    }
}

extension DocumentModel where Document == PreferencesDocument {
    public static func loadStartingNew(from url: URL, dataRootOverride: String? = NewInstallLook.testDataRoot)
        async -> PreferencesModel {
        let model = await load(from: url)
        if NewInstallLook.applies(to: model.loadOutcome, dataRootOverride: dataRootOverride) {
            model.update { $0.adoptNewInstallLook() }
        }
        return model
    }
}
