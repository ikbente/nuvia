import Foundation
import NuviaCore
import Testing
@testable import Nuvia

/// Answers requests locally, so these tests never use the network.
final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var respond: (URLRequest) throws -> (Int, Data) = { _ in (500, Data()) }
    nonisolated(unsafe) static var count = 0

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.count += 1
        do {
            let (status, data) = try Self.respond(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
}

@Suite(.serialized) struct ProductServiceTests {
    let cacheURL = URL.temporaryDirectory.appending(path: "\(UUID()).json")
    let ayran = Data("""
        {"product":{"code":"4056489018353","product_name":"Ayran","nutriments":{"energy-kcal_100g":38}}}
        """.utf8)

    func makeService() -> ProductService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return ProductService(cacheURL: cacheURL, configuration: configuration)
    }

    @Test func cachesProductsAcrossLaunches() async throws {
        StubProtocol.count = 0
        StubProtocol.respond = { _ in (200, ayran) }
        #expect(try await makeService().product(barcode: "4056489018353")?.name == "Ayran")
        StubProtocol.respond = { _ in throw URLError(.notConnectedToInternet) }
        #expect(try await makeService().product(barcode: "4056489018353")?.name == "Ayran")
        #expect(StubProtocol.count == 1)
    }

    @Test func answersOfflineFromSearchCacheAndBundle() async throws {
        let hits = Data("""
            {"hits":[{"code":"1","product_name":"Ayran","nutriments":{"energy-kcal_100g":38}}]}
            """.utf8)
        StubProtocol.respond = { _ in (200, hits) }
        #expect(try await makeService().search("ayran").count == 1)
        StubProtocol.respond = { _ in throw URLError(.notConnectedToInternet) }
        #expect(try await makeService().search("Ayran").count == 1)
        #expect(try await makeService().product(barcode: "8000500082379")?.name.contains("Nutella") == true)
    }

    @Test func reportsUnknownAndOffline() async throws {
        StubProtocol.respond = { _ in (404, Data("{\"status\":0}".utf8)) }
        #expect(try await makeService().product(barcode: "96385074") == nil)
        StubProtocol.respond = { _ in throw URLError(.notConnectedToInternet) }
        await #expect(throws: ProductService.Failure.offline) { try await makeService().search("ayran") }
        StubProtocol.respond = { _ in (200, Data("<html>".utf8)) }
        await #expect(throws: ProductService.Failure.unavailable) { try await makeService().search("ayran") }
    }

    @Test func stopsBeforeTheServerLimit() async throws {
        StubProtocol.respond = { _ in (200, Data("{\"hits\":[]}".utf8)) }
        let service = makeService()
        for index in 0..<OpenFoodFacts.searchLimit { _ = try await service.search("query \(index)") }
        _ = try await service.search("query 0")
        await #expect(throws: ProductService.Failure.busy) { try await service.search("one more") }
    }
}
