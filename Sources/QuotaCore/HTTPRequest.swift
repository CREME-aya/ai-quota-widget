import Foundation

public struct LocalHTTPRequest {
    public let method: String
    public let path: String
    public let body: Data
    public static func parse(_ data: Data) throws -> LocalHTTPRequest? {
        guard data.count <= 65536 else { throw QuotaError.invalidResponse }
        guard let boundary = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        guard boundary.lowerBound <= 8192,
              let text = String(data: data[..<boundary.lowerBound], encoding: .utf8) else { throw QuotaError.invalidResponse }
        let lines = text.components(separatedBy: "\r\n")
        let start = (lines.first ?? "").split(separator: " ")
        guard start.count == 3, start[2] == "HTTP/1.1" else { throw QuotaError.invalidResponse }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { throw QuotaError.invalidResponse }
            let key = line[..<colon].lowercased()
            guard headers[key] == nil else { throw QuotaError.invalidResponse }
            headers[key] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let method = String(start[0]), path = String(start[1])
        guard headers["transfer-encoding"] == nil else { throw QuotaError.invalidResponse }
        if method == "GET", path == "/snapshot" {
            return LocalHTTPRequest(method: method, path: path, body: Data())
        }
        guard method == "POST", path == "/claude", headers["origin"] == nil,
              headers["x-aiquota-client"] == "claude-status",
              headers["content-type"]?.lowercased().hasPrefix("application/json") == true,
              let rawLength = headers["content-length"], let length = Int(rawLength), (1...16384).contains(length) else {
            throw QuotaError.invalidResponse
        }
        guard data.count >= boundary.upperBound + length else { return nil }
        guard data.count == boundary.upperBound + length else { throw QuotaError.invalidResponse }
        return LocalHTTPRequest(method: method, path: path, body: Data(data[boundary.upperBound...]))
    }
}
