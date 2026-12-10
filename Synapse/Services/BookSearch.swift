import Foundation

struct BookResult: Identifiable {
    var id: String
    var title: String
    var author: String
    var url: URL
    var publiclyReadable: Bool
}
enum BookSearch {
    static func find(_ query: String) async throws -> [BookResult] {
        var u = URLComponents(string: "https://openlibrary.org/search.json")!
        u.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "lang", value: "ru"), URLQueryItem(name: "limit", value: "12"), URLQueryItem(name: "fields", value: "key,title,author_name,ebook_access")]
        var request = URLRequest(url: u.url!); request.timeoutInterval = 30
        request.setValue("SYNAPSE/0.1 (personal reading catalog)", forHTTPHeaderField: "User-Agent")
        let (bytes, response) = try await URLSession.shared.data(for: request)
        guard let h = response as? HTTPURLResponse, h.statusCode == 200,
              let data = try JSONSerialization.jsonObject(with: bytes) as? [String: Any], let docs = data["docs"] as? [[String: Any]] else { throw SynapseError.message("Каталог книг временно недоступен") }
        return docs.compactMap { d in
            guard let key = d["key"] as? String, let title = d["title"] as? String,
                  let url = URL(string: "https://openlibrary.org" + (key.hasPrefix("/") ? key : "/works/" + key)) else { return nil }
            return BookResult(id: key, title: title, author: (d["author_name"] as? [String] ?? []).joined(separator: ", "), url: url, publiclyReadable: (d["ebook_access"] as? String) == "public")
        }
    }
}
