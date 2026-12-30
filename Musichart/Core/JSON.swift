import Foundation

/// Lectura tolerante de JSON: las respuestas de YouTube cambian de forma a menudo,
/// así que una clave ausente devuelve vacío en lugar de fallar.
struct JSON {
    let value: Any?

    init(_ value: Any?) {
        self.value = value
    }

    init(data: Data) throws {
        value = try JSONSerialization.jsonObject(with: data)
    }

    subscript(key: String) -> JSON {
        JSON((value as? [String: Any])?[key])
    }

    subscript(index: Int) -> JSON {
        guard let items = value as? [Any], items.indices.contains(index) else { return JSON(nil) }
        return JSON(items[index])
    }

    var exists: Bool { value != nil }
    var string: String? { value as? String }
    var array: [JSON] { (value as? [Any])?.map { JSON($0) } ?? [] }

    /// Texto de YouTube, que llega como `runs` o como `simpleText`.
    var text: String {
        let runs = self["runs"].array
        if !runs.isEmpty { return runs.compactMap { $0["text"].string }.joined() }
        return self["simpleText"].string ?? self["content"].string ?? ""
    }

    /// Todos los valores guardados bajo `key`, a cualquier profundidad y en orden estable.
    func all(_ key: String) -> [JSON] {
        var found: [JSON] = []
        collect(key, from: value, into: &found)
        return found
    }

    func first(_ key: String) -> JSON {
        all(key).first ?? JSON(nil)
    }

    private func collect(_ key: String, from value: Any?, into found: inout [JSON]) {
        if let items = value as? [Any] {
            for item in items { collect(key, from: item, into: &found) }
        } else if let object = value as? [String: Any] {
            for name in object.keys.sorted() {
                if name == key {
                    found.append(JSON(object[name]))
                } else {
                    collect(key, from: object[name], into: &found)
                }
            }
        }
    }
}
