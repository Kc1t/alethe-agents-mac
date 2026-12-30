import AletheFoundation
import Foundation

enum ChatTurnInput {
    static let fileLimit = 15 * 1_024 * 1_024

    static func claudeContent(_ prompt: String, attachments: [ChatAttachment], limit: Int) -> [JSONValue] {
        var images: [JSONValue] = []
        var listed = attachments.filter { !$0.image }
        for attachment in attachments where attachment.image {
            if let image = encodedImage(attachment.path, limit: limit) {
                images.append(image)
            } else {
                listed.append(attachment)
            }
        }
        return [textBlock(withPaths(prompt, listed))] + images
    }

    static func codexInput(_ prompt: String, attachments: [ChatAttachment], skills: [ChatSkill] = []) -> [JSONValue] {
        let images = attachments.filter(\.image).map { attachment in
            JSONValue.object(["type": .string("localImage"), "path": .string(attachment.path)])
        }
        let mentioned = ChatSkills.mentioned(in: prompt, skills).map { skill in
            JSONValue.object(["type": .string("skill"), "name": .string(skill.name), "path": .string(skill.path)])
        }
        return [textBlock(withPaths(prompt, attachments.filter { !$0.image }))] + images + mentioned
    }

    static func withPaths(_ prompt: String, _ files: [ChatAttachment]) -> String {
        guard !files.isEmpty else { return prompt }
        let list = files.map { "- \($0.path)" }.joined(separator: "\n")
        return "\(prompt)\n\nAttached files (read them from disk):\n\(list)"
    }

    static func encodedImage(_ path: String, limit: Int) -> JSONValue? {
        let url = URL(filePath: path)
        guard let mime = ChatAttachments.imageMime(path) else { return nil }
        let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int ?? 0
        guard size > 0, size <= fileLimit, let data = try? Data(contentsOf: url) else { return nil }
        let encoded = data.base64EncodedString()
        guard encoded.utf8.count <= limit else { return nil }
        let source: JSONObject = ["type": .string("base64"), "media_type": .string(mime), "data": .string(encoded)]
        return .object(["type": .string("image"), "source": .object(source)])
    }

    private static func textBlock(_ text: String) -> JSONValue {
        .object(["type": .string("text"), "text": .string(text)])
    }
}
